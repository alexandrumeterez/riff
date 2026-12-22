// Runs in the test app's isolated content world, using a fresh signed-out session.
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
const frame = () => new Promise(resolve => requestAnimationFrame(resolve));
const by = document.querySelector.bind(document);
const report = {};
const stats = values => {
  const sorted = values.slice().sort((a,b)=>a-b);
  const p = n => +sorted[Math.floor((sorted.length-1)*n)].toFixed(1);
  return {count:sorted.length, median:p(.5), p95:p(.95), worst:p(1), over25ms:values.filter(t=>t>25).length};
};
await delay(4000);
const first = by('ytmusic-carousel-shelf-renderer');
if (!first || !by('#riff')) throw Error('Home did not finish loading');
let scroller = document.scrollingElement;
for(let e=first.parentElement; e; e=e.parentElement){
  if(e.scrollHeight>e.clientHeight+150 && /auto|scroll/.test(getComputedStyle(e).overflowY)){
    scroller=e; break;
  }
}
report.scrollRoot = [scroller.localName,scroller.id,scroller.scrollHeight,scroller.clientHeight,document.visibilityState];
let writes=0, reads=0;
new MutationObserver(records=>{writes+=records.length}).observe(by('#riff'),{attributes:true,childList:true,subtree:true});
// Only the client world is instrumented. The site uses a separate world.
for(const method of ['querySelector','querySelectorAll']){
  const original = document[method];
  document[method]=function(...args){ reads++; return original.apply(this,args); };
}
async function scroll(name, el, step){
  el.scrollTop=0;
  await delay(250);
  const times=[];
  let prev=await frame(),peak=0;
  reads=0;writes=0;
  for(let i=1;i<=180;i++){
    el.scrollTop=Math.min(i,180-i)*step;
    const t=await frame();
    times.push(t-prev);
    prev=t;
    peak=Math.max(peak,el.scrollTop);
  }
  report[name]={...stats(times),peak,reads,writes,elements:document.getElementsByTagName('*').length};
}
await scroll('home',scroller,36);
await scroll('warm',scroller,36);
// Reproduce a feed changing while the user is browsing, without sending requests.
const scratch=document.createElement('span');
scratch.hidden=true;
by('ytmusic-app-layout > #content').append(scratch);
await delay(400);
writes=reads=0;
for(let i=0;i<15;i++){
  scratch.textContent=String(i);
  await delay(65);
}
await delay(400);
report.feedUpdates={reads,writes};
scratch.remove();
const recent=by('#riff .rf-tab[aria-label="Recently Played"]');
const panel=by('.rf-panel');
let clicks=[];
for(let i=0;i<9;i++){
  await frame();
  const t=performance.now();
  recent.click();
  const rows=panel.querySelectorAll('.rf-row');
  if(rows.length!==80 || !rows[0].offsetHeight) throw Error('Expected 80 rows');
  clicks.push(performance.now()-t);
  await frame();
  if(i<8)recent.click();
}
report.openHistory=stats(clicks);
report.openHistory.first=clicks[0];
await scroll('list',panel,40);
panel.scrollTop=panel.scrollHeight;
await frame();
await frame();
await frame();
if(!panel.querySelector('.rf-row:last-child .rf-entry')) throw Error('Missing last track after scroll');
return JSON.stringify(report);
