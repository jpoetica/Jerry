const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
process.chdir(__dirname+'/Arcade');
const dom={},events=[],queue=[];
const c={document:{getElementById:id=>dom[id]??={insertAdjacentHTML(_,v){this.innerHTML+=v}}},webkit:{messageHandlers:{game:{postMessage:m=>events.push(m)}}},setTimeout:f=>queue.push(f),location:{search:''},URLSearchParams};c.window=c;
vm.createContext(c);for(let f of ['chess.js','play.js'])vm.runInContext(fs.readFileSync(f,'utf8'),c);
let click=key=>dom.table.onclick({target:{closest(){return {dataset:{key:String(key)}}}}});
function flush(){let n=0;while(queue.length){assert(++n<100);queue.shift()()}}
function keys(){return [...dom.table.innerHTML.matchAll(/data-key="([^"]+)"/g)].map(a=>a[1])}
for(let id of ['chess','ttt','checkers','tiles','solitaire','durak','blackjack','roulette']){
 const t=Date.now();c.openGame(id);flush();assert.equal(dom.picker.value,id);
 if(id==='chess'){click('e2');click('e4');assert(queue.length);flush();assert(dom.status.textContent.includes('לבן'))}
 if(id==='ttt'){for(let i of [0,1,2,3,4,5,6,7,8]){click(i);flush()}assert(keys().includes('again'));assert(!dom.status.textContent.includes('X'))}
 if(id==='checkers'){click('40');click('33');assert(queue.length);flush();assert(dom.status.textContent.includes('לבן'))}
 for(let i=0;i<(id==='ttt'||id==='checkers'||id==='chess'?0:1000);i++){
  let list=keys();if(!list.length)throw Error(dom.table.innerHTML);
  if(id==='tiles'&&!list.includes('again')){click('hint');list=keys();click(list.find(k=>k==='put'||k.startsWith('s'))||'draw')}
  else click(list[Math.floor(Math.random()*list.length)]);
  flush();assert(!dom.table.innerHTML.includes('undefined'));
 }
 console.log(id,Date.now()-t,dom.status.textContent)
}
console.log('events',events.length)
c.openGame("durak");flush();click("lang2");assert(dom.table.innerHTML.includes("Ваши карты"));click("lang1");assert(dom.table.innerHTML.includes("Your hand"));
for(let n=0;n<20;n++){
 c.openGame("durak");flush();
 for(let i=0;i<800&&!keys().includes("again");i++){
   const highlighted=[...dom.table.innerHTML.matchAll(/class="card [^"]*pick" data-key="(c\d+)"/g)].map(a=>a[1]);
   const transfer=[...dom.table.innerHTML.matchAll(/data-key="(\d+)"[^>]*>העברה/g)].map(a=>a[1]);
   const actions=keys().filter(k=>/^\d+$/.test(k));
   click(transfer[0]||highlighted[0]||actions[0]);flush();
 }
 assert(keys().includes('again'));
}
console.log('20 durak hands completed')
// Simulate interrupted bot turn: no old timer may affect another game.
c.openGame('chess');click('e2');click('e4');c.openGame('ttt');const fresh=dom.table.innerHTML;flush();assert.equal(fresh,dom.table.innerHTML);
for(const level of [0,1,2]){
 dom.difficulty.onchange({target:{value:String(level)}});
 c.openGame('chess');click('e2');click('e4');flush();
 assert.equal(dom.picker.value,'chess');assert.equal(keys().length,64);
 assert.equal(events.at(-1).id,'chess');
 c.openGame('checkers');click(40);click(33);flush();assert.equal(keys().length,64);
}
console.log('All skill settings and timer isolation passed');
