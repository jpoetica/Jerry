const $=s=>document.querySelector(s),statusLine=$('#status'),button=$('#start')
const secret=location.hash.slice(1)
history.replaceState({},'', '/')
async function pair(){
 if(secret)await fetch('/pair',{method:'POST',headers:{Authorization:'Bearer '+secret}})
 if(!(await fetch('/cat.jpg',{method:'HEAD'})).ok)throw Error()
 $('img').src='/cat.jpg';$('#room').hidden=$('#portrait').hidden=false;statusLine.textContent='מחובר למק • ג׳רי בלבד'
}
pair().catch(()=>statusLine.textContent='סרקו במק את קוד החיבור הפרטי בתפריט העולם של ג׳רי')
let ws,ctx,stream,source,node,at=0,ready=false,pending='',timer
let opening=false,generation=0
const bars=Array.from({length:13},()=>$('#meter').appendChild(document.createElement('i')))
function meter(v){bars.forEach((el,i)=>el.style.height=(3+(0.5+Math.sin(i*1.9)*.29)*Math.min(21,v*68)*(1-Math.abs(6-i)/9))+'px')}
function end(){
 generation++;opening=false;meter(0);button.classList.remove('active')
 const old=ws;ws=null;ready=false;at=0;pending=''
 if(old)old.close()
 if(node)node.disconnect()
 if(stream)stream.getTracks().forEach(t=>t.stop())
 if(ctx)ctx.close()
 stream=ctx=node=null
 button.textContent='שיחה חיה';statusLine.textContent='השיחה הסתיימה'
 clearTimeout(timer)
}
async function open(voice){
 if(opening || ws)return
 opening=true
 const id=++generation
 button.textContent='ביטול';button.classList.add('active')
 try{
 ctx=new AudioContext({sampleRate:48000});await ctx.resume()
 if(id!==generation)return
 if(voice){
 const acquired=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:true,noiseSuppression:true}})
 if(id!==generation){acquired.getTracks().forEach(t=>t.stop());return}
 stream=acquired
 }
 if(!ctx){stream?.getTracks().forEach(t=>t.stop());return}
 opening=false; ws=new WebSocket('wss://'+location.host+'/talk')
 let sock=ws;sock.binaryType='arraybuffer'
 button.textContent='ניתוק';statusLine.textContent='מתחבר לג׳רי…'
 sock.onclose=()=>{if(ws===sock){end();statusLine.textContent='החיבור נסגר. בדקו שהמק ער ונסו שוב'}}
 sock.onmessage=e=>{
  if(sock!==ws)return
  if(typeof e.data==='string'){
   const m=JSON.parse(e.data)
   if(m.ready){
    ready=true;statusLine.textContent=stream?'בשיחה • המיקרופון פתוח':'בשיחה • טקסט בלבד'
    if(stream){
     source=ctx.createMediaStreamSource(stream);node=ctx.createScriptProcessor(2048,1,1)
     node.onaudioprocess=e=>{
      if(!ready||sock!==ws||sock.bufferedAmount>60000)return
      let f=e.inputBuffer.getChannelData(0),p=new Int16Array(Math.round(f.length*48000/ctx.sampleRate))
      for(let i=0;i<p.length;i++)p[i]=Math.max(-1,Math.min(1,f[Math.floor(i*f.length/p.length)]))*32767
      sock.send(p.buffer)
     }
     source.connect(node);node.connect(ctx.destination)
    }
    if(pending){sock.send(pending);pending=''}
   }
   if(m.text&&m.role==='assistant')$('#reply').textContent=m.text
   if(m.error)end()
  }else{
   const pcm=new Int16Array(e.data),b=ctx.createBuffer(1,pcm.length,48000)
   let peak=0;for(let i=0;i<pcm.length;i+=8)peak=Math.max(peak,Math.abs(pcm[i])); meter(peak/32768)
   b.getChannelData(0).set(Float32Array.from(pcm,n=>n/32768))
   const s=ctx.createBufferSource();s.buffer=b;s.connect(ctx.destination)
   at=Math.max(ctx.currentTime+.032,at);s.start(at);at+=b.duration
  }
 }
 }catch{if(id!==generation)return;end();statusLine.textContent='בדקו הרשאות שמע או נסו לשלוח טקסט'}
}
button.onclick=()=>ws||opening?end():open(true)
$('form').onsubmit=e=>{e.preventDefault();const v=$('input').value.trim();if(!v)return;$('input').value='';if(ready)ws.send(v);else{pending=v;if(!ws)open(false)}}
$('#game').onclick=()=>{if(!$('iframe').getAttribute('src'))$('iframe').src='/Arcade/index.html';$('dialog').showModal()}
$('#back').onclick=()=>$('dialog').close()
addEventListener('pagehide',end)
document.addEventListener('visibilitychange',()=>{if(document.hidden)end()})
