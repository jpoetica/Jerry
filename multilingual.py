"""Local cat voices. Load once on the serialized speech queue."""
import re, sys, io, wave
from pathlib import Path
folder=Path(__file__).parent/'voices'
models={}
def spoken(text,duration):
    key='ru_RU-dmitri-medium' if re.search('[а-яА-ЯёЁ]',text) else 'en_US-ryan-medium'
    if str(folder/'runtime11') not in sys.path:sys.path.append(str(folder/'runtime11'))
    from piper_tts import PiperVoice,SynthesisConfig
    if key not in models:models[key]=PiperVoice.load(folder/(key+'.onnx'))
    settings=SynthesisConfig(length_scale=duration,noise_scale=.52,noise_w_scale=.39,volume=.88,sentence_silence=.065)
    stream=io.BytesIO()
    with wave.open(stream,'wb') as w:
        w.setparams((1,2,22050,0,'NONE','NONE'))
        for clip in models[key].synthesize(text.strip(' !,.'),settings):
            assert clip.sample_rate==22050
            w.writeframes(clip.audio_int16_bytes)
    return stream.getvalue()
