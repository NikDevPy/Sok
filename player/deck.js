function parseTracks(text) {
 const result=[];
 for(const raw of text.split(/\r?\n/)){
  const m=raw.match(/\b(?:(\d{1,2}):)?(\d{1,3}):([0-5]\d)\b/);
  if(!m) continue;
  const seconds=Number(m[1]||0)*3600+Number(m[2])*60+Number(m[3]);
  const name=raw.replace(m[0],'').replace(/^\s*(?:\d{1,2}[.)-]\s+)?[\s\[\]()\-–—|•:]+|[\s\[\]()\-–—|•:]+$/g,'').trim();
  if(!name||name.includes('://')||seconds<=(result.at(-1)?.seconds??-1)) continue;
  result.push({name,seconds});
 }
 return result.length>=2?result:[];
}
function initDeck(){
 const el=id=>document.getElementById(id);
 const ru=new URLSearchParams(location.search).get('lang')!=='en';
 const drawer=el('drawer'), list=el('list'), canvas=el('meter'),ctx=canvas.getContext('2d');
 let tracks=[],active=-2,album='',p,follow=0,level=0;
 const peaks=Array(22).fill(0);
 const stamp=s=>[...(s>=3600?[Math.floor(s/3600)]:[]),Math.floor(s/60)%60,Math.floor(s%60)].map(n=>String(n).padStart(2,'0')).join(':');
 const captions=ru?['Предыдущий трек','Пуск / пауза','Следующий трек','Список треков']:['Previous track','Play / pause','Next track','Track list'];
 document.querySelectorAll('#rail button').forEach((b,i)=>b.title=captions[i]);
 function expand(open){
  drawer.classList.toggle('open',open);list.setAttribute('aria-expanded',open);
  drawer.inert=!open;
  if(open)setTimeout(()=>center(),340);
 }
 function center(){
  const row=drawer.children[active];if(row)drawer.scrollTo({top:row.offsetTop-(drawer.clientHeight-row.offsetHeight)/2,behavior:'smooth'});
 }
 function seek(i){if(p&&tracks[i]){follow=0;p.seekTo(tracks[i].seconds,true);p.playVideo()}}
 el('prev').onclick=()=>seek(Math.max(0,active-1));
 el('next').onclick=()=>seek(active+1);
 el('toggle').onclick=()=>{if(p)p.getPlayerState()===1?p.pauseVideo():p.playVideo()};
 list.onclick=()=>expand(!drawer.classList.contains('open'));
 drawer.onwheel=()=>follow=Date.now()+4000;
 function refresh(){
  const t=p?.getCurrentTime()||0,playing=p?.getPlayerState()===1;
  el('toggle').classList.toggle('playing',playing);
  el('toggle').textContent=playing?'Ⅱ':'▶';
  el('clock').textContent=stamp(t)+'  /  '+stamp(p?.getDuration()||0);
  let i=-1;while(tracks[i+1]?.seconds<=t)i++;
  if(i!==active){
   active=i;
   el('track').textContent=tracks[i]?.name||album;
   el('track').title=el('track').textContent;
   Array.from(drawer.children).forEach((b,j)=>b.classList.toggle('current',i===j));
   if(Date.now()>follow)center();
  }
  el('prev').disabled=!p||i<=0;
  el('next').disabled=!p||!tracks[i+1];
  el('toggle').disabled=!p;
  if(!playing)level=0;
 }
 window.attachAlbum=player=>{p=player;refresh()};
 window.chrome.webview.addEventListener('message',({data})=>{
  if(typeof data==='number'){level=Math.min(1,Math.sqrt(Math.max(0,data))*1.4);return}
  if(data.kind==='fold'){document.body.classList.toggle('folded',data.folded);el('deck').style.display=data.folded?'none':'';return}
  if(data.kind!=='album')return;
  album=data.title;tracks=parseTracks(data.description);active=-2;
  drawer.replaceChildren();
  tracks.forEach(({seconds,name},i)=>{
   const b=document.createElement('button'),time=document.createElement('time'),title=document.createElement('span');
   time.textContent=stamp(seconds);title.textContent=name;b.append(time,title);b.onclick=()=>seek(i);drawer.append(b);
  });
  if(!tracks.length){const msg=document.createElement('p');msg.textContent=ru?'В описании нет таймкодов. Альбом играет целиком.':'No timestamps. Playing the full album.';drawer.append(msg)}
  expand(tracks.length>0);refresh();
 });
 setInterval(refresh,260);
 let last=0;
 function draw(now){
  requestAnimationFrame(draw);if(now-last<40)return;last=now;
  peaks.pop();peaks.unshift(level);level*=.88;
  ctx.clearRect(0,0,440,100);
  el('altar').style.setProperty('--pulse',peaks[0]);
  for(let i=0;i<22;i++){
   const h=Math.round(peaks[i]*(45-i*1.35));
   ctx.fillStyle=i%3?'#49ff95':'#afffe7';
   for(const x of [221+i*10,212-i*10])for(let y=0;y<=h;y+=5){ctx.fillRect(x,50-y,6,3);if(y)ctx.fillRect(x,50+y,6,3)}
  }
 }
 refresh();requestAnimationFrame(draw);
 window.chrome.webview.postMessage('deck');
}
if(typeof location!=='undefined'&&location.search.includes('crypt')){document.body.className='crypt';initDeck()}
