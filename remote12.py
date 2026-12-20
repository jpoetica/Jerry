"""Private phone client for Jerry. No file browser, device controls or general assistant."""
import os,sys,asyncio,json,base64,secrets,time,re,signal,contextlib,fcntl
from pathlib import Path
root=Path(__file__).resolve().parent
os.chdir(root)
os.umask(0o077)
sys.path.insert(0,str(root/'mobilelib'))
from aiohttp import web,WSMsgType
import qrcode
R=root/'Remote'
lock=(R/'lock').open('w')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
key=secrets.token_urlsafe(32)
origin=''
occupied=False
finished=asyncio.Event()
clients=set()
@web.middleware
async def headers(req,handler):
    res=await handler(req)
    if not res.prepared:
        res.headers.update({'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer','Content-Security-Policy':"default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'self'; img-src 'self' blob: data:; connect-src 'self' wss://"+origin[8:]+"; object-src 'none'; base-uri 'none'","Permissions-Policy":"camera=(),geolocation=(),microphone=(self)"})
    return res
async def page(req):
    p=req.path
    if p=='/':return web.FileResponse(R/'index.html')
    if p=='/phone.js':return web.FileResponse(R/'phone.js')
    if not secrets.compare_digest(req.cookies.get('jerry','').encode(),key.encode()):raise web.HTTPForbidden()
    if p=='/cat.jpg':return web.FileResponse(root/'Jerry.png')
    if p in ['/Arcade/'+f for f in ('index.html','play.js','chess.js','style.css','chess-LICENSE.txt')]:
        return web.FileResponse(root/p[1:])
    raise web.HTTPNotFound()
async def pair(req):
    if not origin or req.headers.get('Origin')!=origin or not secrets.compare_digest(req.headers.get('Authorization','').encode(),('Bearer '+key).encode()):raise web.HTTPForbidden()
    out=web.Response(text="ok")
    out.set_cookie('jerry',key,httponly=True,secure=True,samesite='Strict',max_age=43200)
    return out
async def talk(req):
    global occupied
    if not origin or req.headers.get('Origin')!=origin or not secrets.compare_digest(req.cookies.get('jerry','').encode(),key.encode()):raise web.HTTPForbidden()
    if occupied:raise web.HTTPConflict()
    occupied=True
    ws=web.WebSocketResponse(heartbeat=15,max_msg_size=24000)
    proc=reader=None
    try:
        await ws.prepare(req)
        clients.add(ws)
        proc=await asyncio.create_subprocess_exec(sys.executable,'-u','call.py','--standby',stdin=-1,stdout=-1,stderr=asyncio.subprocess.DEVNULL,env=dict(os.environ,JERRY_MOBILE='yes'))
        proc.stdin.write(b'begin:spruce:9\ncontext:W10=\n')
        async def send():
            while raw:=await proc.stdout.readline():
                obj=json.loads(raw)
                if 'pcm' in obj:await ws.send_bytes(base64.b64decode(obj['pcm']))
                elif 'problem' in obj:await ws.send_json(dict(error=True))
                elif 'connected' in obj:await ws.send_json(dict(ready=True))
                elif 'final' in obj:await ws.send_json(dict(role=obj.get('role'),text=obj['final'][:800]))
            await ws.close()
        reader=asyncio.create_task(send())
        then=time.monotonic()
        count=0
        last=0
        async with asyncio.timeout(1800):
            async for msg in ws:
                now=time.monotonic()
                if now-then>1:then=now;count=0
                count+=len(msg.data)
                if count>215000:break
                if msg.type==WSMsgType.BINARY and len(msg.data)%2==0:
                    proc.stdin.write(base64.b64encode(msg.data)+b'\n')
                elif msg.type==WSMsgType.TEXT and now-last>1.5:
                    last=now
                    clean=' '.join(msg.data[:600].split())
                    if clean:proc.stdin.write(('ui:say:'+clean+'\n').encode())
                await proc.stdin.drain()
    finally:
        clients.discard(ws)
        if reader: reader.cancel()
        if proc and proc.returncode is None:
            proc.stdin.close()
            try:await asyncio.wait_for(proc.wait(),4)
            except asyncio.TimeoutError:proc.terminate()
        occupied=False
    return ws
async def main():
    global origin
    for sig in (signal.SIGINT,signal.SIGTERM):asyncio.get_running_loop().add_signal_handler(sig,finished.set)
    app=web.Application(middlewares=[headers],client_max_size=4096)
    app.router.add_post('/pair',pair)
    app.router.add_get('/talk',talk)
    app.router.add_get('/{path:.*}',page)
    runner=web.AppRunner(app,access_log=None)
    await runner.setup()
    site=web.TCPSite(runner,'127.0.0.1',0)
    await site.start()
    port=runner.addresses[0][1]
    cf=await asyncio.create_subprocess_exec(os.environ.get('CLOUDFLARED','/opt/homebrew/bin/cloudflared'),'tunnel','--no-autoupdate','--protocol','http2','--url',f'http://127.0.0.1:{port}',stdout=-1,stderr=-2)
    async def monitor():
        global origin
        while raw:=await cf.stdout.readline():
            match=re.search(rb'https://[a-z0-9-]+\.trycloudflare\.com',raw)
            if match and not origin:
                origin=match[0].decode()
                url=origin+'/#'+key
                qrcode.make(url).save(str(R/'pair.png'))
                (R/'link').write_text(url)
                print(origin,flush=True)
            if b'ERR' in raw:print(raw.decode()[:180],flush=True)
        finished.set()
    task=asyncio.create_task(monitor())
    try:
        async with asyncio.timeout(43200):
            while not finished.is_set() and not (R/'stop').exists():await asyncio.sleep(.5)
    finally:
        for f in ('link','pair.png','stop'):(R/f).unlink(missing_ok=True)
        if cf.returncode is None:cf.terminate()
        for ws in list(clients):await ws.close()
        await runner.cleanup()
asyncio.run(main())
