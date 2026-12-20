import json, os, pathlib, subprocess, sys, wave, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
os.chdir(ROOT)
os.umask(0o077)
CODEX = '/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex'
CLAUDE = Path.home() / 'Library/Application Support/Claude/claude-code-fixed/a/claude.app/Contents/MacOS/claude'

env = dict(os.environ, PATH='/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin')
for key in ('OPENAI_API_KEY','ANTHROPIC_API_KEY','ANTHROPIC_AUTH_TOKEN','CODEX_API_KEY','CLAUDECODE'):
    env.pop(key,None)

def emit(**data):
    print(json.dumps(data),flush=True)

class Chat:
    def __init__(self):
        self.server = subprocess.Popen([CODEX,'app-server'],cwd=ROOT/'Chat',env=env,
            stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True)
        self.rpc('initialize',{'clientInfo':{'name':'jerry','version':'1.0'},'capabilities':{'experimentalApi':True}})
        self.send({'method':'initialized'})
        self.id = None
        self.history = []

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

