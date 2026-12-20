"use strict";
const $=s=>document.getElementById(s), picker=$("picker"), table=$("table"), choose=a=>a[Math.floor(Math.random()*a.length)];
const range=n=>Array.from({length:n},(_,i)=>i),line=(html,cls='')=>'<div class="line '+cls+'">'+html+'</div>';
function shuffle(a){for(let i=a.length-1;i>0;i--){let j=Math.floor(Math.random()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a}
const btn=(label,key,cls='',desc='')=>'<button type="button" class="'+cls+'" data-key="'+key+'" '+(desc?'aria-label="'+desc+'"':'')+'>'+label+'</button>';
let game,id,generation=0,locked=false,over=false;
let skill=1,book=[];
const reduced=()=>window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
function glide(from,to){
 if(!table.querySelector||reduced())return;
 const sq=n=>table.querySelector('[data-key="'+n+'"]');
 const a=sq(from),b=sq(to),piece=b?.firstElementChild;
 if(!piece||!a)return;
 const u=a.getBoundingClientRect(),v=b.getBoundingClientRect();
 piece.animate?.([{transform:'translate('+(u.x-v.x)+'px,'+(u.y-v.y)+'px) scale(1.04)'},{transform:'none'}],{duration:225,easing:'cubic-bezier(.23,.77,.23,1)'})
}
function say(comment){
 if(book.includes(comment))return;
 book=[comment,...book.slice(0,2)];
 if(!reduced())$('say').animate?.([{opacity:.2,transform:'translateY(4px)'},{opacity:1,transform:'none'}],{duration:240});
 $('say').textContent=comment;window.webkit?.messageHandlers?.game?.postMessage({id,comment})}
function paint(status,html){table.setAttribute?.("aria-busy","false");$('status').textContent=status;table.innerHTML=html}
function finish(msg,quote){over=true;$('status').textContent=msg;table.insertAdjacentHTML('afterbegin',line(btn('סיבוב נוסף','again','hot')));say(quote)}
function think(cb,ms=390){locked=true;table.setAttribute?.('aria-busy','true');const stamp=generation;setTimeout(()=>{if(stamp!==generation)return;locked=false;cb()},ms)}
function tease(){if(Math.random()<.29)say(choose(['זה היה בכוונה?','אני משחק עם כפה אחת.','וואו, תראי מה עשיתי!!!','גלידה אחת ואני שוכח הכול.','רגע, מה התור שלי?']))}
function tic(){
 const cells=range(9).map(()=>''), wins=[[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];
 const winner=()=>wins.map(([a,b,c])=>cells[a]&&cells[a]===cells[b]&&cells[b]===cells[c]?cells[a]:null).find(Boolean);
 function search(who,d=0){
  if(winner())return {score:winner()==='O'?10-d:d-10};
  let best;
  for(const i of [4,0,2,6,8,1,3,5])if(!cells[i]){
   cells[i]=who;let {score}=search(who==='X'?'O':'X',d+1);cells[i]='';
   if(!best||(who==='O'?score>best.score:score<best.score))best={score,i};
  }
  return best||{score:0}
 }
 function draw(turn=true){
  paint(turn?'תורך · סימן X':'ג׳רי מתכנן…','<div class="board ttt">'+cells.map((v,i)=>btn(v?'<span class="mark">'+v+'</span>':'',i,(v==='O'?'dark ':'')+(winner()?.includes(i)?'win':''),v||String(i+1))).join('')+'</div>');
  if(winner()||cells.every(Boolean))finish(winner()?winner()+' ניצח':'תיקו',winner()==='O'?'שלושה ברצף!!! תכף אני פותח בית ספר.':winner()?'אני דורש ספירה חוזרת.':'תיקו זה ניצחון לשני חתולים.');
 }
 draw();return i=>{if(cells[i])return;cells[i]='X';draw(false);if(!over)think(()=>{const free=range(9).filter(j=>!cells[j]);cells[skill===0&&Math.random()<.38?choose(free):search('O').i]='O';draw()})}
}
function board(render){return '<div class="board">'+range(64).map(i=>render(i,((i>>3)+i)%2?'dark ':'')).join('')+'</div>'}
function chess(){
 const c=new Chess(),value={p:100,n:320,b:332,r:500,q:915,k:0},icons={p:'♟',n:'♞',b:'♝',r:'♜',q:'♛',k:'♚'};
 let sel='',last=[],promo=[],list=[];
 // chess.js 1.4 bundled engine uses 0x88 square indices. Search on a private
 // copy to preserve actual repetitions, histories and promotion choices.
 function cpu(){
  const model=new Chess(c.fen()),now=()=>Date.now(),deadline=now()+[38,115,220][skill];
  const sign=color=>color==='b'?1:-1;
  const algebra=i=>'abcdefgh'[i&7]+(8-(i>>4));
  const key=m=>m.from*256+m.to;
  const estimate=m=>m.promotion?12000+value[m.promotion]:m.captured?10*value[m.captured]-value[m.piece]:0;
  function evaluate(){
   let score=0;
   for(let i=0;i<120;i++){
    if(i&8){i+=7;continue}
    const p=model._board[i];if(!p)continue;
    const x=i&7,y=i>>4,s=sign(p.color),row=s===1?y:7-y;
    const center=7-Math.abs(3.5-x)-Math.abs(3.5-y);
    let bonus=p.type==='p'?row*6+center*3+(row===6?45:0):
     p.type==='k'?(row===0&&(x===2||x===6)?36:0)-center*5:
     p.type==='r'?row*2:p.type==='q'?center:8*center-(row===0?14:0);
    score+=s*(value[p.type]+bonus)
   }
   return score
  }
  const cutoff={};let visits=0;
  function search(depth,a,b,ply){
   if(++visits%32===0&&now()>deadline)throw cutoff;
   const turn=sign(model.turn()),check=model.isCheck();
   if(depth<0)return turn*evaluate();
   let moves=model._moves();
   if(!moves.length)return check?-100000+ply:0;
   let best=-Infinity;
   if(depth===0&&!check){
    best=turn*evaluate();
    if(best>=b)return best;
    a=Math.max(a,best);
    moves=moves.filter(m=>m.captured||m.promotion)
   }
   moves.sort((x,y)=>estimate(y)-estimate(x));
   for(const m of moves){
    model._makeMove(m);
    const next=-search(depth-1,-b,-a,ply+1);
    model._undoMove();
    if(next>best)best=next;
    if(best>=b)break;
    a=Math.max(a,best)
   }
   return best
  }
  const roots=shuffle(model._moves()).sort((x,y)=>estimate(y)-estimate(x));
  let best=roots[0];
  try{
   for(let depth=1;depth<=[1,3,5][skill];depth++){
    let score=-Infinity,candidate=best;
    roots.sort((x,y)=>Number(key(y)===key(best))-Number(key(x)===key(best)));
    for(const m of roots){
     model._makeMove(m);
     const next=-search(depth-1,-Infinity,-score,1);
     model._undoMove();
     if(next>score){score=next;candidate=m}
    }
    best=candidate;if(score>90000)break
   }
  }catch(e){if(e!==cutoff)throw e}
  play({from:algebra(best.from),to:algebra(best.to),promotion:best.promotion})
 }
 function play(m){
  m=c.move(m);sel='';promo=[];last=[m.from,m.to];draw();
  if(c.isGameOver())finish(c.isCheckmate()?(c.turn()==='w'?'מט · ג׳רי ניצח':'מט · ניצחת!'):'תיקו',c.turn()==='b'?'המלך שלי בתנומה.':'המלכה דורשת גלידה.');
  else {
   glide(m.from,m.to);
   if(m.promotion)say('הכתרה?! חשבתי שאני המלך היחיד בבית הזה.');
   else if(c.isCheck())say(m.color==='b'?'שח!!! תזיז את המלך, אני צריך את הכרית.':'רגע, מלך יכול להזמין מונית?');
   else if(m.captured)say(m.color==='b'?choose(['זה היה על הקצה. הייתי חייב לדחוף.','תפסתי!!! מה מקבלים?','שלי. כמו כל דבר על השולחן.']):choose(['הלו! שיחקתי עם זה!','וואו, הוא לקח לי!!!','עוד כלי הלך. מי סופר בכלל? אני.']));
   else if(m.flags.includes('k')||m.flags.includes('q'))say('גם אני זז ככה כשמוציאים את הקוצץ.');
   if(c.turn()==='b')think(cpu,260)
  }
 }
 function draw(){
  list=sel?c.moves({square:sel,verbose:true}):[];
  let html=board((i,color)=>{
   const sq='abcdefgh'[i%8]+(8-(i>>3)),p=c.get(sq);
   return btn(p?'<span class="piece">'+icons[p.type]+'</span>':'',sq,color+(p?.type==='k'&&c.isCheck()&&p.color===c.turn()?'danger ':'')+(p?.color==='w'?'pale ':'')+(sel===sq?'chosen ':last.includes(sq)?'last ':'')+(list.some(m=>m.to===sq)?'dot':''),sq+(p?' '+({p:'רגלי',r:'צריח',b:'רץ',n:'פרש',q:'מלכה',k:'מלך'})[p.type]+(p.color==='b'?' שחור':' לבן'):''))
  });
  if(promo.length)html+=line(promo.map(m=>btn(icons[m.promotion],'='+m.promotion)).join(''));
  paint(promo.length?'בחרו כלי להכתרה':c.turn()==='b'?'ג׳רי חושב…':c.isCheck()?'שח! תורך בלבן':'תורך · לבן',html)
 }
 draw();return sq=>{
  if(sq[0]==='='&&promo.length)return play(promo.find(m=>m.promotion===sq[1]));
  promo=list.filter(m=>m.to===sq);
  if(promo.length===1)return play(promo[0]);
  if(!promo.length)sel=c.get(sq)?.color==='w'?sq:'';
  draw()
 }
}
function checkers(){
 // English draughts. The turn ends on reaching the back rank.
 let b=range(64).map(i=>((i>>3)+i)%2?(i<24?-1:i>=40?1:0):0),side=1,forced=-1,sel=-1,legal=[],stale=0;
 function moves(a,s,f){
  const jumps=[],walk=[];
  for(let i=0;i<64;i++)if(a[i]*s>0&&(f<0||f===i)){
   for(let dx of [-1,1])for(let dy of Math.abs(a[i])===2?[-1,1]:[-s]){
    const j=i+dy*8+dx,k=i+2*(dy*8+dx),x=i%8;
    if(x+dx<0||x+dx>7)continue;
    if(a[j]===0&&f<0)walk.push({i,j});
    if(a[j]*s<0&&x+2*dx>=0&&x+2*dx<8&&a[k]===0)jumps.push({i,j:k,e:j})
   }
  }return jumps.length?jumps:walk
 }
 function next(a,s,m){
  const v=a.slice();v[m.j]=v[m.i];v[m.i]=0;if(m.e!=null)v[m.e]=0;
  const crown=Math.abs(v[m.j])===1&&(s===1?m.j<8:m.j>=56);if(crown)v[m.j]*=2;
  const chain=m.e!=null&&!crown&&moves(v,s,m.j).length;
  return [v,chain?s:-s,chain?m.j:-1]
 }
 function search(a,s,f,d,alpha=-1e5,beta=1e5){
  if(!d && f<0)return {score:a.reduce((v,p,i)=>v-p*100-(p===-1?-(i>>3):p===1?7-(i>>3):0),0)};
  let best={score:s*9999};for(const m of moves(a,s,f)){
   const {score}=search(...next(a,s,m),Math.max(0,d-1),alpha,beta);
   if(!best.m||score*s<best.score*s)best={score,m};
   if(s===1)beta=Math.min(beta,score);else alpha=Math.max(alpha,score);if(beta<=alpha)break
  }return best
 }
 function act(m){
  stale=m.e!=null||Math.abs(b[m.i])===1?0:stale+1;
  [b,side,forced]=next(b,side,m);sel=forced;draw();glide(m.i,m.j);
  if(!legal.length)return finish(side===1?'ג׳רי ניצח':'ניצחת!',side===1?'הכתר מתאים לי.':'רגע, איפה כולם?');
  if(stale>=80)return finish('תיקו','מתחיל להסתובב לי הראש.');
  if(forced>=0)say(side<0?'עוד אחת!!! הכפה כבר באוויר.':'כמה קפיצות?! מי פה החתול?');
  else if(m.e!=null)say(side>0?'הופ! מחטף קטן.':'החייל שלי עבר דירה בלי להודיע לי.');
  if(side<0)think(()=>act(search(b,side,forced,[2,5,7][skill]).m));
 }
 function draw(){
  legal=moves(b,side,forced);
  paint(side<0?'התור של ג׳רי':forced>=0?'המשיכו לקפוץ עם אותו כלי':legal[0]?.e!=null?'חובה לקפוץ · הלבן שלך':'תורך · לבן',board((i,color)=>btn(!b[i]?'':'<span class="piece disk">'+(Math.abs(b[i])===2?'♛':'')+'</span>',i,color+(b[i]>0?'pale ':'')+(sel===i?'chosen ':'')+(side>0&&legal.some(m=>m.i===sel&&m.j===i)?'dot':side>0&&sel<0&&legal.some(m=>m.i===i&&m.e!=null)?'forced':''),String(i+1))))
 }
 draw();return key=>{let j=+key,m=legal.find(m=>m.i===sel&&m.j===j);if(m)return act(m);if(legal.some(m=>m.i===j)){sel=j;draw()}}
}
const symbols='♠♥♣♦',ranks=['A',2,3,4,5,6,7,8,9,10,'J','Q','K'];
const deck=()=>shuffle(range(52)),rank=v=>v%13,suit=v=>Math.floor(v/13),red=v=>suit(v)%2;
function card(v,key='',pick=false){
 const label=v===-1?'✧':v===null?'·':ranks[rank(v)]+symbols[suit(v)];
 return btn(v===-1?'<span class="crest">✦</span>':v==null?label:'<span>'+ranks[rank(v)]+'</span><span class="suit">'+symbols[suit(v)]+'</span>',key,'card '+(v===-1?'back':v===null?'pad':red(v)?'red':'')+(pick?' pick':''))
}
function durak(){
 let pack=shuffle(range(52).filter(v=>rank(v)===0||rank(v)>=5)),trump=suit(pack[0]),hands=[[],[]],attack=0,pairs=[],limit=6;
 const high=c=>rank(c)||13,weight=c=>high(c)+(suit(c)===trump?20:0);
 function refill(){
  for(const i of [attack,1-attack]){
   while(hands[i].length<6&&pack.length)hands[i].push(pack.pop());
   hands[i].sort((a,b)=>weight(a)-weight(b))
  }
 }
 refill();attack=hands[0].filter(c=>suit(c)===trump).map(high)[0]??99;
 attack=attack<=(hands[1].filter(c=>suit(c)===trump).map(high)[0]??99)?0:1;
 function options(){
  const open=pairs.find(p=>p.length===1),who=open?1-attack:attack,hand=hands[who],actions=[];
  if(open){
   for(const c of hand){
    const top=open[0];
    if((suit(c)===suit(top)&&high(c)>high(top))||(suit(c)===trump&&suit(top)!==trump))actions.push({type:'cover',c});
    if(rank(c)===rank(top)&&pairs.every(p=>p.length===1)&&pairs.length<Math.min(6,hands[attack].length))actions.push({type:'pass',c})
   }
   actions.push({type:'take'});
  } else {
   for(const c of hand)if(pairs.length<limit&&(!pairs.length||pairs.flat().some(v=>rank(v)===rank(c))))actions.push({type:'play',c});
   if(pairs.length)actions.push({type:'done'})
  }
  return {actions,who,open}
 }
 function act(a){
  let {who,open}=options();
  if(a.c!=null)hands[who].splice(hands[who].indexOf(a.c),1);
  if(a.type==='pass'){attack=1-attack;limit=Math.min(6,hands[1-attack].length);pairs.push([a.c]);say(who?'משלוח עד הדלת!!!':'אני לא בבית. תשאירו בחוץ.')}
  if(a.type==='cover')open.push(a.c);
  if(a.type==='play')pairs.push([a.c]);
  if(a.type==='done'||a.type==='take'){
   if(a.type==='take')hands[who].push(...pairs.flat());
   pairs=[];refill();if(a.type==='done')attack=1-attack;
   limit=Math.min(6,hands[1-attack].length);
   if(!hands[0].length||!hands[1].length){
    draw(false);return finish(!hands.flat().length?words('תיקו','Draw','Ничья'):hands[0].length?words('ג׳רי ניצח','Jerry wins','Джерри победил'):words('ניצחת!','You win!','Победа!'),'בסיבוב הבא מערבבים עם הזנב.')
   }
  }
  draw()
 }
 let user=[],lang=0;
 const words=(he,en,ru)=>[he,en,ru][lang];
 const heRules=$('guide').textContent;
 function language(){
  $('guide').textContent=words(heRules,'Shed your cards. Cover with a higher card of the same suit or a trump. Aces are high. Transfer before covering by matching rank if the attacker can defend. Add matching ranks after a defense, up to six cards or the initial defender hand size. Taking ends the round.','Избавьтесь от всех карт. Бейте старшей картой той же масти или козырем. Туз старший. До отбоя можно перевести картой того же достоинства, если сопернику хватит карт. Подкидывайте по достоинству до шести карт или размера руки в начале защиты. Взятие завершает раунд.');
 }
 function draw(auto=true){
  const {who,actions,open}=options();user=who===0?actions:[];
  paint(who?words('ג׳רי חושב…','Jerry is thinking…','Джерри думает…'):open?words('כסו את הקלף, העבירו או קחו','Cover, transfer or take','Бейте, переводите или берите'):words('בחרו קלף להתקפה','Play an attacking card','Выберите карту для атаки'),
   line(['עברית','English','Русский'].map((l,i)=>btn(l,'lang'+i,i===lang?'hot':'')).join(''),'languages')+'<div dir="'+(lang?'ltr':'rtl')+'">'+
   '<p>'+words('לג׳רי ','Jerry ','Джерри ')+hands[1].length+words(' קלפים · בקופה ',' · Deck ',' · Колода ')+pack.length+words(' · שליט ',' · Trump ',' · Козырь ')+symbols[trump]+'</p>'+
   line(pairs.map(p=>'<div class="meld">'+p.map(v=>card(v)).join('')+'</div>').join('')||words('השולחן פנוי','Clear table','Пустой стол'))+
   '<p>'+words('היד שלך','Your hand','Ваши карты')+'</p>'+line(hands[0].map(v=>card(v,'c'+v,user.some(a=>a.c===v&&a.type!=='pass'))).join(''),'hand')+
   line(user.map((a,i)=>a.type==='pass'?btn(words('העברה ','Transfer ','Перевод ')+ranks[rank(a.c)]+symbols[suit(a.c)],i,'hot'):a.c==null?btn(a.type==='take'?words('לקחת','Take','Беру'):words('סיום התקפה','End attack','Бито'),i):'').join(''))+'</div>');
  if(who&&auto)think(()=>{
   // Only public table information and our own hand may guide a decision.
   const hand=hands[1],same=c=>hand.filter(x=>rank(c)===rank(x)).length;
   const cost=a=>{
    if(a.type==='take')return 85;
    if(a.type==='done')return pack.length>6?23:75;
    return weight(a.c)-(a.type==='pass'?16:0)-(a.type==='play'?same(a.c)*2:0)
   };
   act(actions.slice().sort((a,b)=>cost(a)-cost(b))[0])
  },430)
 }
 draw();return k=>{if(k.startsWith('lang')){lang=+k[4];language();return draw()}const a=k[0]==='c'?user.find(a=>a.c===+k.slice(1)&&a.type!=='pass'):user[k];if(a)act(a)}
}
function solitaire(){
 let pile=deck(),w=[],base=[[],[],[],[]],rows=range(7).map(i=>pile.splice(0,i+1)),down=range(7),sel;
 function draw(){
  const top=base.map((a,i)=>a.length?card(a.at(-1),'b'+i,sel?.key==='b'+i):btn(symbols[i],'b'+i,'card pad')).join('');
  const field=rows.map((a,i)=>'<div class="pile">'+(a.map((v,j)=>card(j<down[i]?-1:v,i+'-'+j,sel?.key===i+'-'+j)).join('')||card(null,i+'-0'))+'</div>').join('');
  const n=base.flat().length;
  paint('בבתים '+n+' מתוך 52 · בקופה '+pile.length,'<div class="sol">'+card(pile.length?-1:null,'draw')+card(w.at(-1)??null,'w',sel?.key==='w')+'<span></span>'+top+'</div><div class="sol">'+field+'</div>'+line(btn('העלאה אוטומטית','auto')));
  if(n===52)finish('כל הקלפים בבית!','גם אני. תפתחו לי.')
 }
 function auto(){
  let changed=true;
  while(changed){
   changed=false;
   for(const [i,a] of [...rows,w].entries()){
    const v=a.at(-1);
    if(v!=null&&rank(v)===base[suit(v)].length){
     base[suit(v)].push(a.pop());if(i<7)down[i]=Math.min(down[i],Math.max(0,a.length-1));changed=true
    }
   }
  }
 }
 draw();return k=>{
  if(k==='auto'){auto();sel=null;return draw()}
  if(k==='draw'){if(pile.length)w.push(pile.pop());else{pile=w.reverse();w=[]}sel=null;return draw()}
  const [i,j]=k.split('-').map(Number),home=k[0]==='b',a=home?base[+k[1]]:k==='w'?w:rows[i],index=j??a.length-1;
  if(i>=0&&index<down[i])return;
  if(sel&&a!==sel.a){
   const v=sel.a[sel.index],last=a.at(-1);
   if(home?sel.index===sel.a.length-1&&suit(v)===+k[1]&&rank(v)===a.length:k!=='w'&&(last==null?rank(v)===12:red(v)!==red(last)&&rank(v)+1===rank(last))){
    a.push(...sel.a.splice(sel.index));if(sel.i>=0)down[sel.i]=Math.max(0,Math.min(sel.a.length-1,down[sel.i]));
    sel=null;return draw()
   }
  }
  sel=a.length&&sel?.key!==k?{a,index,key:k,i}:null;draw()
 }
}
function blackjack(){
 let money=100,pack,you,cat,hole;
 const sum=a=>{let n=a.reduce((s,c)=>s+Math.min(10,rank(c)+1),0);return n<=11&&a.some(c=>rank(c)===0)?n+10:n};
 function draw(msg){
  paint(msg+' · '+money+' נקודות דמה','<p>ג׳רי '+(hole?'':sum(cat))+'</p>'+line(cat.map((c,i)=>card(hole&&i===1?-1:c)).join(''),'hand')+'<p>היד שלך · '+sum(you)+'</p>'+line(you.map(c=>card(c)).join(''),'hand')+line(hole?btn('עוד קלף','hit','hot')+btn('מספיק','stay'):btn(money>=10?'יד חדשה':'התחלה מחדש','new','hot')))
 }
 function settle(){
  hole=false;
  if(sum(you)<=21)while(sum(cat)<17)cat.push(pack.pop());
  let a=sum(you),b=sum(cat),delta=a>21?-10:a===21&&you.length===2?(b===21&&cat.length===2?0:15):b===21&&cat.length===2?-10:b>21||a>b?10:a===b?0:-10;
  money+=delta;draw(delta>0?'ניצחת!':delta<0?'ג׳רי ניצח':'תיקו');say(delta>0?'מזל של בני אדם.':delta<0?'היי, ראית?!':'שנינו גאונים.')
 }
 function deal(){
  if(money<10)money=100;
  pack=deck();you=pack.splice(0,2);cat=pack.splice(0,2);hole=true;
  if(sum(you)===21||sum(cat)===21)settle();else draw('יד של 10')
 }
 deal();return k=>{if(k==='new')return deal();if(!hole)return;if(k==='hit')you.push(pack.pop());if(k==='stay'||sum(you)>=21)settle();else draw('יד של 10')}
}
function roulette(){
 const reds=[1,3,5,7,9,12,14,16,18,19,21,23,25,27,30,32,34,36],names=['אדום','שחור','זוגי','אי־זוגי','1–18','19–36'];
 let points=100,ball='✧';
 function draw(msg,spin=false){
  paint(msg+' · '+points+' נקודות דמה','<div class="ring '+(spin?'spin':'')+'"><strong>'+ball+'</strong></div>'+line(names.map((n,i)=>btn(n,i)).join(''))+'<p>10 נקודות לסיבוב · משחק מדומה בלבד</p>')
 }
 draw('בחרו קבוצה');return k=>{
  const n=Math.floor(Math.random()*37),red=reds.includes(n),win=n&&[red,!red,n%2===0,n%2===1,n<=18,n>18][k];
  ball='✧';draw('מסתובב…',true);
  think(()=>{ball=n;points+=win?10:-10;draw((n===0?'אפס':red?'אדום':'שחור')+(win?' · זכית!':' · הפסד'));if(!points)finish('נגמרו נקודות המשחק','מנוחה!');else tease()},520)
 }
}
function tiles(){
 const pool=shuffle(range(48)),hands=[pool.splice(0,10),pool.splice(0,10)],sets=[];
 const value=v=>v%12+1,hue=v=>Math.floor(v/12),cmp=(a,b)=>a-b;
 const tile=(v,click=false)=>btn(value(v),click?'t'+v:'','tile c'+hue(v)+(click&&pick.includes(v)?' pick':''));
 function valid(group){
  const a=group.slice().sort(cmp);
  return a.length>=3&&(a.every(v=>value(v)===value(a[0]))||a.every((v,i)=>hue(v)===hue(a[0])&&v===a[0]+i))
 }
 let pick=[],skips=0;
 function variants(i){
  const h=hands[i],out=[];
  // Every legal sequence and every equal-rank set, including extensions.
  for(const v of h){
   const same=h.filter(x=>value(x)===value(v));
   if(same.length>=3){
    out.push({group:same});if(same.length===4)out.push({group:same.filter(x=>x!==v)})
   }
   const seq=[v];while(h.includes(seq.at(-1)+1)&&hue(seq.at(-1)+1)===hue(v)){
    seq.push(seq.at(-1)+1);if(seq.length>=3)out.push({group:seq.slice()})
   }
   sets.forEach((s,index)=>{if(valid([...s,v]))out.push({group:[v],index})})
  }
  return out.sort((a,b)=>b.group.length-a.group.length)
 }
 function place(i,group,index){
  if(index==null)sets.push(group.slice().sort(cmp));else sets[index]=sets[index].concat(group).sort(cmp);
  hands[i]=hands[i].filter(v=>!group.includes(v));skips=0
 }
 function draw(cpu=false){
  const melds=sets.map((s,i)=>'<div class="meld">'+s.map(v=>tile(v)).join('')+(pick.length&&valid([...s,...pick])?btn('+','s'+i,'hot'):'')+'</div>').join('');
  paint((cpu?'ג׳רי מסדר…':'תורך')+' · לג׳רי '+hands[1].length+' · בקופה '+pool.length,line(melds||'צרו שלישייה או רצף')+'<p>האריחים שלך</p>'+line(hands[0].sort(cmp).map(v=>tile(v,true)).join(''),'hand')+line((valid(pick)?btn('הנחה','put','hot'):'')+btn(pool.length?'משיכה':'ויתור','draw')+btn('רמז','hint')))
 }
 function ended(){
  if(!hands[0].length||!hands[1].length||skips>=2){
   draw();let gap=hands[1].length-hands[0].length;
   finish(gap===0?'תיקו':gap>0?'ניצחת!':'ג׳רי ניצח',gap>0?'הסתרת אריח בשרוול?!':'כל אריח במקום. בערך.');return true
  }
 }
 function take(i){if(pool.length){hands[i].push(pool.pop());skips=0}else skips++}
 draw();return k=>{
  if(k[0]==='t'){let v=+k.slice(1);pick=pick.includes(v)?pick.filter(x=>x!==v):[...pick,v];return draw()}
  if(k==='hint'){pick=variants(0)[0]?.group||[];draw();say(pick.length?'סימנתי לך. פעם אחרונה!!!':'אין לי רעיון. נסו למשוך.');return}
  if(k==='draw')take(0);
  else if(k==='put'&&valid(pick))place(0,pick);
  else if(k[0]==='s'&&pick.length&&valid([...sets[+k.slice(1)],...pick]))place(0,pick,+k.slice(1));else return;
  pick=[];if(ended())return;draw(true);think(()=>{
   const action=variants(1)[0];if(action)place(1,action.group,action.index);else take(1);
   if(!ended()){draw();tease()}
  })
 }
}
const menu={
 tiles:['פסיפס',tiles,'הראשון שגומר את האריחים מנצח. בכל תור מניחים קבוצה אחת של שלושה ומעלה בסדר רצוף באותו צבע או באותו מספר בצבעים שונים. אפשר גם לבחור אריחים וללחוץ על הפלוס בקבוצה קיימת כדי להרחיב אותה. משיכה מעבירה את התור. כשאין קופה ושנינו מוותרים מנצח מי שנשאר עם פחות אריחים.'],
 durak:['דוראק בהעברות',durak,'היפטרו מהקלפים. מכסים בקלף גבוה יותר מאותה סדרה או בשליט. אס גבוה. לפני הכיסוי הראשון אפשר להעביר התקפה עם קלף באותו ערך אם ליריב יש מספיק קלפים. אחרי כיסוי ניתן להוסיף ערך שכבר על השולחן עד שישה קלפים או מספר הקלפים בתחילת ההגנה. לקיחה מסיימת את הסבב מיד והמתקיף נשאר.'],
 checkers:['דמקה',checkers,'הלבן מתחיל. בחרו כלי ואז משבצת מסומנת. משחקים דמקה אנגלית. חייל נע ואוכל רק קדימה, מלך יכול גם אחורה. חובה לאכול ולהמשיך לקפוץ אם אפשר. הכתרה מסיימת תור.'],
 chess:['שחמט',chess,'אתם בלבן. בחרו כלי ואז יעד מסומן. להצרחה הזיזו את המלך שתי משבצות. אפשר להכות דרך הילוכו ולבחור כלי בהכתרה.'],
 solitaire:['סוליטר',solitaire,'משחק יחיד בליווי ג׳רי. סדרו בטורים יורדים בצבעים מתחלפים. בחרו קלף גלוי או תחילת רצף ואז טור יעד. רק מלך לטור ריק. לחצו על הקופה משמאל למשיכה אחת או למחזור. העלו אס עד מלך לכל בית לפי הסדרה, משמאל לימין ♠ ♥ ♣ ♦.'],
 roulette:['רולטה',roulette,'לשעשוע בלבד עם נקודות דמה. בחרו קבוצה. מספר אקראי בין 0 ל־36 קובע את התוצאה. פגיעה מוסיפה 10, החטאה מורידה 10. אפס תמיד מפסיד.'],
 blackjack:['בלאק ג׳ק',blackjack,'נסו להתקרב ל־21 בלי לעבור. ג׳רי עומד ב־17. אס שווה אחת או אחת עשרה. כל יד שווה 10 נקודות דמה וניצחון עם 21 בשני קלפים שווה 15. בלי פיצול והכפלה.'],
 ttt:['איקס עיגול',tic,'אתם X. צרו שלישייה בשורה, בטור או באלכסון לפני ג׳רי.']
};
picker.innerHTML=Object.keys(menu).map(k=>'<option value="'+k+'">'+menu[k][0]+'</option>').join('');
window.openGame=k=>{
 if(!Object.hasOwn(menu,k))return;
 book=[];generation++;over=locked=false;id=k;
 $('difficulty').hidden=!['ttt','chess','checkers'].includes(id);
 if(document.body)document.body.dataset.game=id;picker.value=k;$('guide').hidden=true;$('guide').textContent=menu[k][2];
 say(({tiles:'את כל הירוקים בבקשה. שיתאימו לעיניים.',chess:'המלך זז משבצת אחת? בטח אכל.',checkers:'אחרי כל הקפיצות האלה מגיע לי גלידה.',durak:'אני רק מעביר. ככה עושים אצלנו בבית.',solitaire:'תסדר את הקלפים. אני אשגיח שלא יברחו.',roulette:'הגלגל מסתובב ואני בכלל לא מנסה לתפוס אותו.',blackjack:'אני יודע לספור עד עשרים ואחת. אם זה חטיפים.',ttt:'את העיגולים שומרים לי. אני אוהב להתכרבל.'})[k]);game=menu[k][1]()
};
$('difficulty').onchange=e=>{skill=Number(e.target.value)};
$('reset').onclick=()=>window.openGame(id);
$('help').onclick=()=>{$('guide').hidden=!$('guide').hidden};
picker.onchange=()=>window.openGame(picker.value);
table.onclick=e=>{
 const k=e.target.closest('button')?.dataset.key;
 if(k==='again')return window.openGame(id);
 if(!locked&&!over&&k){
 const keyboard=e.detail===0;
 game(k);
 if(keyboard&&/^[a-h0-9][0-9]?$/.test(k))table.querySelector?.('[data-key="'+k+'"]')?.focus({preventScroll:true});
}
};
const start=new URLSearchParams(location.search).get('game');
if(window.webkit?.messageHandlers?.game && typeof document.documentElement!=='undefined')document.documentElement.classList.add('embedded');
if(!window.webkit?.messageHandlers?.game)window.openGame(Object.hasOwn(menu,start)?start:'ttt');
