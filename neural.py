import io, re, wave, json
from pathlib import Path
import numpy as np
import onnxruntime as ort
from phonikud_tts import Phonikud, phonemize

folder=Path(__file__).parent/'voices'
lexicon={'codex':'קוֹדֶקְס','claude':'קְלוֹד','jerry':'אוֹרְבִּיט','github':'גִיטְהַאבּ','ai':'אֵיי אַיי','macbook':'מֶקְבּוּק','pro':'פְּרוֹ','max':'מַקְס','m1':'אֶם וָאן','api':'אֵיי פִּי אַיי','openai':'אוֹפֶּן אֵיי אַיי','ram':'רַאם','gb':'גִיגָה בַּיְט'}
# Spoken aliases bypass the diacritizer, which predicts Shofen and Noni.
_ALIASES={'מיאו':'miˈau','ג׳רי':'dʒˈeri','jerry':'dʒˈeri','джерри':'dʒˈeri'}
_RU=dict(zip("абвгдеёжзийклмнопрстуфхцчшщъыьэюя",
             "a b v g d e jo ʒ z i j k l m n o p r s t u f x ts ʧ ʃ ʃ _ i _ e ju ja".split()))
_TOKEN=re.compile(r"[א-ת]+|[а-яА-ЯёЁ]+|[a-zA-Z]+(?:['’][a-zA-Z]+)?")
def cat_sounds(diac,text):
    # Piper here is Hebrew. Approximate Russian consonants for local messages only.
    text=re.sub(r'[\u0591-\u05bd\u05bf-\u05c7]','',text)
    fragments=[]
    cursor=0
    for match in _TOKEN.finditer(text):
        key=match.group().lower().replace('’',"'")
        value=_ALIASES.get(key)
        if not value and key[0] in _RU:
            value=''.join(_RU.get(c,c) for c in key).replace('_','')
        if value:
            part=text[cursor:match.start()]
            if part.strip():fragments.append(phonemize(diac.add_diacritics(part.strip())))
            fragments.append(value)
            cursor=match.end()
    if text[cursor:].strip():fragments.append(phonemize(diac.add_diacritics(text[cursor:].strip())))
    return ' '.join(fragments)

class Voices:
    def __init__(self):
        self.diac=Phonikud(str(folder/'phonikud-1.0.onnx'))
        self.ids=json.loads((folder/'model.config.json').read_text())['phoneme_id_map']
        options=ort.SessionOptions()
        options.intra_op_num_threads=3
        self.models=[ort.InferenceSession(str(folder/f'piper_medium_{name}.onnx'),options,providers=['CPUExecutionProvider']) for name in ('male','female')]

    def render(self,text,voice,feline=False):
        duration=1.08
        cry=False
        if feline:
            from jerry import MEOW
            if MEOW.fullmatch(text.strip()):
                cry=True
                duration=1.72 if len(text)>5 else .80
                text='מיאו!'
            else:
                duration=.93 if '!!' in text else 1.15 if '…' in text else 1.04
                text=re.sub(r'!{2,}','!',text).replace('…',', ')
        text=re.sub(r'https?://\S+|[`*_#~]',' ',text)
        if feline and not cry and not re.search("[א-ת]",text) and re.search("[a-zA-Zа-яА-ЯёЁ]",text):
            from multilingual import spoken
            return spoken(text,duration)
        text=re.sub('[a-zA-Z]+[0-9]*',lambda m:lexicon.get(m[0].lower(),m[0]),text)
        if not text.strip(): return b''
        sounds=cat_sounds(self.diac,text) if feline else phonemize(self.diac.add_diacritics(text))
        ids=[]
        for ch in sounds:
            if ch in self.ids:
                ids.extend(self.ids[ch])
        if len(ids)<5:return b''
        params={'input':np.array([ids],np.int64),'input_lengths':np.array([len(ids)],np.int64),
                'scales':np.array([0.56,duration,0.65],np.float32)}
        audio=self.models[voice].run(None,params)[0].reshape(-1)
        if cry and audio.size:
            # A continuous glide up and down. Keep peak and clip boundaries intact.
            pos=np.arange(audio.size,dtype=np.float64)
            rate=np.interp(pos/audio.size,[0,.25,.53,.89,1],[1.,1.18,1.27,.91,.93])
            idx=np.cumsum(rate)
            audio=np.interp(idx[idx<audio.size],pos,audio)
        out=io.BytesIO()
        with wave.open(out,'wb') as w:
            w.setparams((1,2,22050,0,'NONE','NONE'))
            w.writeframes((np.clip(audio,-1,1)*31500).astype('<i2').tobytes())
        return out.getvalue()
