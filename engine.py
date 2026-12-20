import world, random, functools
from datetime import date
import base64, threading, json, os, subprocess, sys, wave, re
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor

ROOT = Path(__file__).resolve().parent
os.chdir(ROOT)
os.umask(0o077)
CODEX = '/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex'
CLAUDE = Path.home() / 'Library/Application Support/Claude/claude-code-fixed/a/claude.app/Contents/MacOS/claude'
from persona import instructions
from jerry import cat, Performance, MEOW
env = dict(os.environ, PATH='/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin')
for key in ('OPENAI_API_KEY','ANTHROPIC_API_KEY','ANTHROPIC_AUTH_TOKEN','CODEX_API_KEY','CLAUDECODE'):
    env.pop(key,None)

lock=threading.Lock()
def emit(**data):
    with lock:
        print(json.dumps(data),flush=True)

def load_voice():
    from neural import Voices
    return Voices()

audio_pool=ThreadPoolExecutor(max_workers=1)
voices=audio_pool.submit(load_voice)
active_token=None
last_snack=None

@functools.lru_cache(maxsize=18)
def snack_clip(text,voice):
    return voices.result().render(text,voice,True)

def feedback(request):
    global last_snack
    id=1 if request.get('provider')=='Claude' else 0
    if request.get('provider')=='Room' and not cat(request.get('avatars',[1,0])[0]):id=1
    if request.get('snack'):
        options=world.SNACKS.get(request.get('snackName'),world.SNACKS["חטיף"])
        last_snack=random.choice([line for line in options if line!=last_snack])
        text=last_snack
    else:text=str(request['aside'])[:140]
    queue_voice(text,id,request)

def speak(text,speaker,request):
    try:
        if active_token is not None and request['token']!=active_token:return
        voice=request['voices'][speaker]
        raw=snack_clip(text,voice) if request.get('snack') else voices.result().render(text,voice,cat(request.get('avatars',[1,0])[speaker]))
        if active_token is not None and request['token']!=active_token:return
        if raw: emit(audio=base64.b64encode(raw).decode(),speaker=speaker,token=request['token'],phrase=text)
    except Exception as e:
        emit(warning='תקלה בקול: '+str(e)[:100])

def queue_voice(text,speaker,request):
    text=world.clean(text)
    if not request.get('mute'):
        if cat(request.get('avatars',[1,0])[speaker]):
            for bit in re.split('('+MEOW.pattern+')',text,flags=re.I):
                if re.search(r'[א-תa-zA-Zа-яА-ЯёЁ0-9]',bit):audio_pool.submit(speak,bit,speaker,request)
            return
        for part in re.findall(r'.{1,155}(?:[.!?\n]|\s|$)|.{1,155}',text):
            if part.strip(): audio_pool.submit(speak,part,speaker,request)


class Chat:
    def __init__(self):
        self.server = subprocess.Popen([CODEX,'app-server'],cwd=ROOT/'Chat',env=env,
            stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True)
        self.rpc('initialize',{'clientInfo':{'name':'jerry','version':'1.0'},'capabilities':{'experimentalApi':True}})
        self.send({'method':'initialized'})
        self.avatar=None
        self.id = None
        self.history = []
        self.acts=[Performance(),Performance()]
        self.threads={}
        self.cat_date=None

    def send(self,msg):
        print(json.dumps(msg),file=self.server.stdin,flush=True)

    def receive(self):
        line=self.server.stdout.readline()
        if not line:
            raise RuntimeError('Codex נסגר. נסה לפתוח את ג׳רי מחדש')
        msg=json.loads(line)
        if 'method' in msg and 'id' in msg:
            self.send({'id':msg['id'],'error':{'code':-32601,'message':'Unavailable in voice mode'}})
        return msg

    def rpc(self,method,params):
        self.send({'method':method,'id':1,'params':params})
        while True:
            reply=self.receive()
            if reply.get('id')==1 and 'method' not in reply:
                if 'error' in reply:
                    raise RuntimeError(reply['error']['message'][:300])
                return reply['result']

    def ask(self,text,provider,request):
        question=text
        avatar=request.get('avatars',[1,0])[0]
        feline=cat(request.get('avatars',[1,0])[int(provider=='Claude')])
        if feline:
            text='['+world.status(request.get("world",0))+'] '+text if request.get('avatars',[1,0])[int(provider=='Claude')]==9 else text
        if provider!='Claude' and self.id and cat(self.avatar)!=cat(avatar):
            self.threads[cat(self.avatar)]=(self.id,self.avatar)
            self.id,self.avatar=self.threads.pop(cat(avatar),(None,None))
        if provider!='Claude' and feline and self.id and self.cat_date!=date.today():
            self.rpc('thread/inject_items',dict(threadId=self.id,items=[dict(type='message',role='developer',content=[dict(type='input_text',text=instructions('Codex',avatar))])]))
            self.cat_date=date.today()
        if provider!='Claude' and self.id and self.avatar!=avatar and not feline:
            self.rpc('thread/inject_items',dict(threadId=self.id,items=[dict(type='message',role='developer',content=[dict(type='input_text',text=instructions('Codex',avatar))])]))
            self.avatar=avatar
        if not self.id and provider!='Claude':
            self.avatar=avatar
            result=self.rpc('thread/start',dict(ephemeral=True,cwd=str(ROOT/'Chat'),approvalPolicy='never',sandbox='read-only',
                developerInstructions=instructions('Codex',request.get('avatars',[1,0])[0]),config={'web_search':'disabled' if feline else 'live','features.apps':False,'features.multi_agent':False}))
            self.id=result['thread']['id']
            if feline:self.cat_date=date.today()
        if provider=='Claude':
            prompt=json.dumps([h for kind,h in self.history if kind==feline][-12:]+[dict(user=text)],ensure_ascii=False)
            result=subprocess.run([CLAUDE,'-p','--tools','','--strict-mcp-config','--setting-sources','','--no-session-persistence',
                '--system-prompt',instructions('Claude',request.get('avatars',[1,0])[1]),'--output-format','json'],input=prompt,text=True,env=env,cwd=ROOT/'Chat',
                capture_output=True,timeout=150)
            answer=json.loads(result.stdout)['result']
            failed=result.returncode or re.search(r'^(?:you.ve hit your limit|rate limit exceeded|out of usage credits)',answer,re.I)
            if failed:
                emit(warning=answer[:250])
            else:
                if feline:answer=self.acts[1].finish(world.clean(answer),question)
                emit(answer=answer,speaker=1)
                queue_voice(answer,1,request)
            if failed: return
        else:
            answer=self.turn(text,None if feline else request,request.get("camera"))
            if feline:
                answer=self.acts[0].finish(world.clean(answer),question)
                queue_voice(answer,0,request)
            emit(answer=answer,speaker=0)
        if not answer:
            raise RuntimeError('לא התקבלה תשובה. נסה שוב')
        del self.history[:-23]
        self.history.append((feline,dict(user=question,assistant=answer,provider=provider)))

    def turn(self,text,request=None,camera=None):
        items=[dict(type='text',text=text)]
        if camera and len(camera)<500000 and camera.startswith('/9j/'):
            items.append(dict(type='image',url='data:image/jpeg;base64,'+camera))
        self.rpc('turn/start',dict(threadId=self.id,input=items,effort='low'))
        answer=partial=pending=''
        while True:
            msg=self.receive()
            params=msg.get('params',{})
            if request and msg.get('method')=='item/agentMessage/delta':
                partial+=params['delta']
                pending+=params['delta']
                emit(answer=partial,speaker=0)
                # Wait for a boundary instead of reading aloud a decimal
                # point or a cut-off URL as soon as the token arrives.
                match=re.search(r'[.!?…]+(?=\s)|\n|(?<=,)(?=\s)' if len(pending)>70 else r'[.!?…]+(?=\s)|\n',pending)
                if match:
                    queue_voice(pending[:match.end()],0,request)
                    pending=pending[match.end():]
            if msg.get('method')=='item/completed' and params['item']['type']=='agentMessage':
                answer=params['item']['text']
            if msg.get('method')=='turn/completed':
                if params['turn'].get('error'):
                    raise RuntimeError(params['turn']['error']['message'][:350])
                if request: queue_voice(pending if partial else answer,0,request)
                return answer

def transcribe(feline=False):
    import numpy as np, mlx_whisper
    with wave.open('voice.wav','rb') as audio:
        samples=np.frombuffer(audio.readframes(audio.getnframes()),dtype='<i2').astype(np.float32)/32768
    if len(samples)<4000 or np.max(np.abs(samples))<0.006:
        raise RuntimeError('לא שמעתי דיבור. נסה שוב')
    if feline:
        return mlx_whisper.transcribe(samples,path_or_hf_repo=str(ROOT/'speech'),language=None,temperature=0.0)['text'].strip()
    return mlx_whisper.transcribe(samples,path_or_hf_repo=str(ROOT/'speech'),language='he',initial_prompt='שלום, ג׳רי, קודקס, קלוד.',temperature=0.0)['text'].strip()

def warm():
    import numpy as np, mlx_whisper
    mlx_whisper.transcribe(np.zeros(16000,np.float32),path_or_hf_repo=str(ROOT/'speech'),language='he',temperature=0.0)

if __name__=='__main__':
    pool=ThreadPoolExecutor(max_workers=1)
    ready=pool.submit(warm)
    chat=Chat()
    for line in sys.stdin:
        done=True
        try:
            data=json.loads(line)
            active_token=data.get('token')
            done=not any(data.get(k) for k in ('snack','aside','preview','new'))
            if data.get('new'):
                chat.id=None
                chat.history.clear()
                chat.threads.clear()
                chat.acts=[Performance(),Performance()]
                continue
            if data.get('snack') or data.get('aside'):
                feedback(data)
                continue
            if data.get('preview'):
                queue_voice("אני ג׳רי! רגע... מי לקח לי את הטונה?!" if cat(data['avatars'][data['preview']-1]) else 'היי, זה הקול שלי. מה בא לך לבנות היום?',data['preview']-1,data)
                continue
            text=data.get('text','').strip()
            if data.get('voice'):
                try:
                    ready.result()
                    styles=data.get('avatars',[1,0])
                    feline=cat(styles[1 if data['provider']=='Claude' else 0])
                    text=pool.submit(transcribe,feline).result()
                finally: Path('voice.wav').unlink(missing_ok=True)
                if not text: raise RuntimeError('לא זיהיתי מילים. נסה שוב')
                emit(transcript=text)
            if text:
                provider=data['provider']
                if provider=='Room':
                    try: chat.ask(text,'Codex',data)
                    except Exception as error: emit(warning=str(error)[:160])
                    chat.ask(text if cat(data['avatars'][1]) else 'בחדר משותף, הוסף נקודת מבט משלך על השאלה: '+text,'Claude',data)
                else: chat.ask(text,provider,data)
        except Exception as error:
            emit(warning=str(error)[:250])
        finally:
            if done:emit(done=True)
