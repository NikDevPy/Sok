'use strict';
const $=id=>document.getElementById(id), host=window.chrome.webview;
const send=(cmd,args={})=>host.postMessage({cmd,...args});
const esc=s=>String(s??'').replace(/[&<>"']/g,x=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[x]));
let state,p,view='home',origin='home',selected='',slide=0,query='',stars=0,reason='',opened='',mini=false,busy=false;
let current=null,frame=null,tracks=[],index=-1,t=0,duration=0,live=false,level=0,follow=0,drawer=false,prevView='home',playingError=false;
const tr=(a,b)=>p?.language==='en'?b:a;
const key=a=>a.artist+' / '+a.title;
const find=k=>state.albums.find(a=>key(a)===k);
const rating=a=>state.ratings.filter(r=>key(r)===key(a)).at(-1);
const saved=a=>state.later.includes(key(a));
const unavailable=new Set();
const video=a=>a&&!unavailable.has(key(a))&&a?.links?.find(l=>l.freeFullRelease&&/^https:\/\/www\.youtube\.com\/watch\?v=[\w-]{11}$/.test(l.url))?.url.slice(-11);
const btn=(action,text,cls='',attrs='')=>'<button data-do="'+action+'" class="'+cls+'" '+attrs+'>'+text+'</button>';
const label=x=>'title="'+esc(x)+'" aria-label="'+esc(x)+'"';
const art=a=>'<img class="art" alt="" src="'+esc(/^https:\/\//.test(a.cover)?a.cover:'crypt.png')+'">';
const page=$('page'), glass=$('glass'), shell=$('case');
const offsets={home:0,later:0,history:0};
let bridgeReady=false,pendingControl=null;
function rememberCollection(){
 if(view in offsets && $('rows'))offsets[view]=$('rows').scrollTop;
}
function returnToList(){
 const dest=['home','history','later'].includes(prevView)?prevView:origin;
 navigate(dest);
 if($('rows'))$('rows').scrollTop=offsets[dest]||0;
}
function pref(k,v){p[k]=v;send('pref',{k,v})}
function scale(){
 const h=mini?796:1024;
 shell.style.height=h+'px';
 const f=Math.min(innerWidth/500,innerHeight/(h-44));
 shell.style.left=(innerWidth-512*f)/2+'px';shell.style.top=(innerHeight-h*f)/2+'px';
 shell.style.transform='scale('+f+')';shell.style.setProperty('--txt',(p?.text||110)/110);
 shell.style.setProperty('--video',Math.max(201,Math.ceil(201/f))+'px');
}
window.onresize=scale;scale();
function navigate(next){
 if(mini){mini=false;send('mini',{value:false})}
 if(view==='player'&&next!=='player'&&current)prevView=next;
 view=next;opened='';render(true)
}
function render(animate=false){
 if(!state)return;window.scrollTo(0,0);
 document.documentElement.lang=p.language;scale();
 shell.classList.toggle('mini',mini);
 const inPlayer=view==='player';
 $('video').style.display=current?'block':'none';
 if($('playerTop'))$('playerTop').remove();
 $('playing').replaceChildren();
 page.hidden=inPlayer;$('playing').hidden=!inPlayer;
 if(animate&&!inPlayer){page.classList.remove('enter');void page.offsetWidth;page.classList.add('enter')}
 $('heart').classList.toggle('on',view==='history');
 $('gear').classList.toggle('on',['settings','appearance','options','about','taste'].includes(view));
 $('queue').classList.toggle('on',inPlayer&&drawer&&!mini);
 const names={disc:tr('Новинки','Home'),plus:tr('Найти альбомы','Find albums'),heart:tr('История оценок','Rating history'),gear:tr('Настройки','Settings'),previous:tr('Назад','Previous'),play:tr('Пуск / пауза','Play / pause'),next:tr('Далее','Next'),queue:tr('Трек-лист','Track list')};
 for(const [id,name] of Object.entries(names)){$(id).title=name;$(id).setAttribute('aria-label',name)}
 $('queue').disabled=!current;
 $('play').setAttribute('aria-pressed',String(live));
 $('play').disabled=!current&&!video(view==='detail'?find(selected):items()[slide]||items()[0]);
 $('previous').disabled=current?!tracks.length:items().length<2;
 $('next').disabled=current?!tracks[index+1]:items().length<2;
 if(inPlayer){renderPlayer();return}
 if(view==='detail'&&find(selected))detail(find(selected));
 else if(['home','later','history'].includes(view))collection();
 else settings();
}
function items(){
 if(view==='history'){
  const recent=new Map();
  for(const [i,r] of state.ratings.entries())recent.set(key(r),{...r,i});
  return [...recent.values()].sort((a,b)=>b.date.localeCompare(a.date)||b.i-a.i).map(r=>find(key(r))||r);
 }
 return state.albums.filter(a=>video(a)&&!rating(a)&&saved(a)===(view==='later'))
}
function row(a){
 const r=rating(a),name=esc(a.title);
 return btn('album',art(a)+'<span class="copy"><b>'+name+'</b><small>'+esc(a.artist)+'</small></span>'+(r?'<span class="score">'+r.rating+'/10</span>':saved(a)?'<span class="bookmark"></span>':!state.seen.includes(key(a))?'<span class="score">♦</span>':''),'entry'+(current&&key(current)===key(a)?' current':''),'data-key="'+esc(key(a))+'" '+label(a.title+' · '+a.genre))
}
function collection(){
 const list=items(),history=view==='history';
 slide=Math.max(0,Math.min(slide,list.length-1));
 page.innerHTML=history?'<div class="line">'+btn('home','←','back',label(tr('К списку','Back')))+'<h2>'+tr('История оценок','Rating history')+'</h2><i></i></div><input id="filter" type="search" value="'+esc(query)+'" placeholder="'+tr('Поиск','Search')+'">':
 '<div class="tabs">'+btn('home',tr('Новинки','New'),view==='home'?'selected':'')+btn('later',tr('На потом','Later')+'  '+state.later.length,view==='later'?'selected':'')+'<span class="view">'+btn('list','','icon',label(tr('Список','List'))+' aria-pressed="'+!p.compact+'"')+btn('single','','icon grid',label(tr('По одной','Single'))+' aria-pressed="'+!!p.compact+'"')+'</span></div>';
 page.insertAdjacentHTML('beforeend','<div class="scroll" id="rows"></div>');
 const out=$('rows');
 if(history){
  function filter(){
   const terms=query.toLowerCase().trim().split(/\s+/);
   out.innerHTML=list.filter(a=>terms.every(x=>[a.title,a.artist,a.genre,a.year,a.story,rating(a).rating+'/10'].join(' ').toLowerCase().includes(x))).map(row).join('')||'<p>'+tr('Совпадений нет','No matches')+'</p>';
  }
  $('filter').oninput=e=>{query=e.target.value;filter()};filter();
 }else if(!list.length){
  out.innerHTML='<div class="empty"></div><h3 class="center">'+(view==='later'?tr('Пока ничего не отложено','No saved albums'):tr('Новых альбомов пока нет','No new albums yet'))+'</h3>'+btn(view==='later'?'home':'search',view==='later'?tr('К новинкам','Browse'):tr('Искать снова','Search again'),'gem full')+btn('options',tr('Настройки поиска','Search settings'),'full');
 }else if(!p.compact)out.innerHTML=list.map(row).join('')+(view==='later'&&list.length<3?'<div class="seal"></div>':'');
 else {
  const a=list[slide];
  out.innerHTML='<div class="single">'+btn('prev','‹','arrow')+btn('album',art(a),'','data-key="'+esc(key(a))+'" '+label(a.title))+btn('next','›','arrow')+'</div><div class="center"><h2>'+esc(a.title)+'</h2><p>'+esc(a.artist)+'</p><p class="muted">'+(slide+1)+' / '+list.length+'</p></div>';
 }
}
function back(action='back',s=tr('К списку','Back')){return btn(action,'←  '+s,'back')}
function title(a){return '<div class="album">'+art(a)+'<div class="copy"><b>'+esc(a.title)+'</b><span>'+esc(a.artist)+'</span><small>'+esc(a.genre||'')+'</small></div></div>'}
function detail(a){
 const link=video(a),r=rating(a),source=a.source||a.story?.match(/\]\((https:\/\/[^)]+)\)/)?.[1];
 const full=String(a.story||'').replace(/\[[^\]]+\]\(https?:\/\/[^)]+\)/g,'').trim();
 const cut=full.length>125?(full.lastIndexOf(' ',116)>60?full.lastIndexOf(' ',116):116):full.length;
 const story=esc(full.slice(0,cut))+(cut<full.length?'<span id="more" hidden>'+esc(full.slice(cut))+'</span> '+btn('more','… '+tr('Далее','More'),'muted'):'');
 page.innerHTML=back('back',origin==='history'?tr('К истории','Back to ratings'):tr('К списку','Back'))+'<div class="scroll">'+title(a)+
 '<div class="line">'+(link?btn('listen',current&&key(current)===key(a)?tr('К плееру','Player'):tr('▶  Слушать','▶  Listen'),'gem'):tr('Нет ссылки','Unavailable'))+
 (!r?btn('save','<span class="bookmark"></span>','arrow'+(saved(a)?' on':''),label(saved(a)?tr('Вернуть','Restore'):tr('На потом','Save'))):'')+'</div>'+
 '<p class="story">'+story+'</p><div class="line">'+(source?btn('source',tr('Источник ↗','Source ↗'),'muted'):'')+(link?btn('external','YouTube ↗','muted'):'')+'</div>'+
 '<div class="rule"><div class="rating">'+tr('Ваша оценка','Your rating')+'<b id="score" class="score"></b></div><div class="stars">'+Array.from({length:10},(_,i)=>btn('rate','☆','','data-n="'+(i+1)+'" '+label((i+1)+'/10'))).join('')+'</div><div id="confirm"></div></div>'+
 (r?'<p class="muted">'+state.ratings.filter(x=>key(x)===key(a)).reverse().map(x=>esc(x.date)+' · '+x.rating+'/10').join('<br>')+'</p>':'')+
 '<details><summary>'+tr('Продюсерский слух','Producer notes')+'</summary><p>'+esc(a.production||tr('Послушайте, где бас и бочка расходятся по времени. Сравните с ровной сеткой в Ableton.','Compare the bass and kick timing with a quantized groove in Ableton.'))+'</p></details>'+
 (a.reason?'<p class="muted">'+esc(a.reason)+'</p>':'')+btn('similar',tr('Ещё такое','More like this'),'stone full')+'</div>';
 const preview=n=>{document.querySelectorAll('.stars button').forEach((b,i)=>{b.classList.toggle('lit',i<n);b.textContent=i<n?'★':'☆'});$('score').textContent=n?n+'/10':''};
 document.querySelectorAll('.stars button').forEach(b=>{b.onmouseenter=b.onfocus=()=>preview(+b.dataset.n);b.onblur=()=>preview(stars||r?.rating)});
 document.querySelector('.stars').onmouseleave=()=>preview(stars||r?.rating);
 preview(stars||r?.rating);
}
function confirmRating(){
 const reasons=tr(['Слишком попсово','Однообразно','Похоже на ИИ','Не мой звук'],['Too mainstream','Repetitive','Sounds AI-generated','Not my sound']);
 $('confirm').innerHTML=(stars<=5?'<p>'+tr('Что не понравилось?','What didn’t you like?')+'</p>'+reasons.map(x=>btn('reason',(x===reason?'◉  ':'○  ')+x,'choice'+(x===reason?' on':''),'data-reason="'+x+'"')).join(''):'')+btn('commit',tr('Сохранить','Save'),'gem full');
 $('confirm').classList.add('enter');
 const container=$('confirm').closest('.scroll');
 container.scrollTo({top:container.scrollTop+document.querySelector('.rating').getBoundingClientRect().top/Math.max(.5,shell.getBoundingClientRect().width/512)-305,behavior:'smooth'});
}
function select(k,text,choices){
 const currentValue=k==='model'?p.model:choices[p[k]];
 return '<div>'+text+'</div>'+btn('select',esc(currentValue)+'  ⌄','select','data-k="'+k+'"')+(opened===k?'<div class="optionbox">'+choices.map((x,i)=>btn('option',(currentValue===x?'✓  ':'')+esc(x),'option'+(x===currentValue?' on':''),'data-k="'+k+'" data-i="'+i+'" data-text="'+esc(x)+'"')).join('')+'</div>':'');
}
function settings(){
 const sections={appearance:tr('Внешний вид','Appearance'),options:tr('Поиск музыки','Music search'),taste:tr('Музыкальная ДНК','Music DNA'),about:tr('О приложении','About')};
 const root=view==='settings',heading=tr('Настройки','Settings');
 let html=back(root?'home':'settings',root?tr('К списку','Back'):heading)+'<div class="scroll"><h3 class="subhead">'+(root?heading:sections[view])+'</h3>';
 if(root)html+=Object.entries(sections).map(([k,v])=>btn(k,v+'  ›','stone full')).join('')+btn('surprise',tr('Удиви меня','Surprise me'),'gem full');
 if(view==='appearance'){
  html+='<div class="tiles">'+btn('original','<img src="original.png">Original','tile')+btn('appearance','<img src="crypt.png">Winamp Epic','tile on')+'</div><div class="line">'+['ru','en'].map(x=>btn(x,x==='ru'?'Русский':'English',p.language===x?'gem':'stone')).join('')+'</div>';
  for(const k of ['text','scale'])html+='<label><p class="line">'+(k==='text'?tr('Размер текста','Text size'):tr('Масштаб','Scale'))+'<span id="'+k+'Val">'+p[k]+'%</span></p><input type="range" min="80" max="160" step="5" data-k="'+k+'" value="'+p[k]+'" style="--fill:'+((p[k]-80)*1.25)+'%"></label>';
 }
 if(view==='options')html+='<label>'+tr('Жанры','Genres')+'<input id="genres" maxlength="300" value="'+esc(p.genres)+'"></label>'+
 select('model',tr('Модель','Model'),[...new Set(['gpt-6.2-sol','gpt-6.3-astra','gpt-6.1-sol',p.model])])+
 select('depth',tr('Глубина поиска','Release period'),tr(['До года','Последние пять лет','Старше пяти лет'],['Past year','Past five years','Older than five years']))+
 select('discovery',tr('Режим открытия','Discovery mode'),tr(['Ближе к моему вкусу','Баланс','Эксперимент'],['Close to my taste','Balanced','Experimental']));
 if(view==='taste')html+='<p>'+esc(p.dna||tr('Появится после первых высоких оценок','Rate a favorite first'))+'</p>'+state.ratings.filter(r=>r.rating>=7).reverse().slice(0,10).map(r=>'<p class="rule">'+r.rating+'/10  '+esc(r.artist)+' — '+esc(r.title)+'</p>').join('');
 if(view==='about')html+='<div class="album"><div class="vinyl"></div><h2>v'+esc(state.version)+'</h2></div>'+btn('check',state.update==='ready'?tr('Установить обновление','Install update'):tr('Проверить обновления','Check for updates'),'gem full',state.update==='checking'?'disabled':'')+'<p class="score">'+({current:tr('✓ Версия актуальна','✓ Up to date'),error:tr('Ошибка проверки','Check failed'),checking:tr('Проверяю…','Checking…'),ready:tr('Обновление готово','Ready to install')}[state.update]||'')+'</p><h3 class="rule">'+tr('Что нового','Release notes')+'</h3>'+esc(state.notes.split(/^## .+$/m)[p.language==='en'?2:1]?.trim()).replaceAll('\n','<br>');
 page.innerHTML=html+'</div>';
 if(opened)page.querySelector('.optionbox')?.scrollIntoView({block:'nearest'});
}

const stream='https://stream.sok.example';
function control(op,value){
 if(!bridgeReady){pendingControl={op,value};return}
 frame?.contentWindow.postMessage({op,value},stream)
}
function stop(){
 bridgeReady=false;pendingControl=null;follow=0;
 frame?.remove();frame=null;current=null;tracks=[];live=false;index=-1;level=incoming=average=accent=t=duration=0;
 shell.classList.remove('live');send('stop');
}
function start(a){
 if(!video(a))return;
 rememberCollection();
 if(view!=='player')prevView=view==='detail'?origin:view;
 if(current&&key(current)===key(a)){navigate('player');return}
 if(current)stop();
 current=a;drawer=false;playingError=false;
 frame=document.createElement('iframe');frame.title='YouTube';frame.allow='autoplay; encrypted-media; picture-in-picture';
 frame.src=stream+'/index.html?bridge#'+video(a);
 $('video').replaceChildren(frame);
 send('listen',{key:key(a)});navigate('player');
}
const stamp=s=>[...(s>=3600?[Math.floor(s/3600)]:[]),Math.floor(s/60)%60,Math.floor(s%60)].map(n=>String(n).padStart(2,'0')).join(':');
function renderPlayer(){
 const toolbar='<div class="line">'+btn('return','←','back',label(tr('Назад','Back')))+'<span class="clip">'+esc(current.title)+'</span>'+btn('mini',mini?'↗':tr('Мини','Mini'))+btn('stop','×','close',label(tr('Остановить','Stop')))+'</div>';
 if(!$('playerTop'))glass.insertBefore(Object.assign(document.createElement('div'),{id:'playerTop'}),$('video'));
 $('playerTop').innerHTML=toolbar;
 $('playing').innerHTML=(playingError?btn('external',tr('Открыть на YouTube ↗','Open on YouTube ↗'),'stone full'):'')+
 (drawer&&!mini?'<div class="scroll enter" id="tracks">'+(tracks.length?tracks.map((x,i)=>btn('seek','<time>'+stamp(x.seconds)+'</time><span>'+esc(x.name)+'</span>','track','data-i="'+i+'"')).join(''):'<p>'+tr('Нет таймкодов. Альбом играет целиком.','No timestamps. Full album playback.')+'</p>')+'</div>':
 '<div class="song"><b id="song"></b><div class="seek"><span id="time"></span><input aria-label="Seek" id="seek" type="range" min="0" max="1" value="0"><span id="duration"></span></div></div>'+
 (mini?'':btn('queue',tr('Трек-лист  ⌄','Track list  ⌄'),'stone full')));
 if($('tracks'))$('tracks').onwheel=()=>follow=Date.now()+4500;
 updateTrack(true)
}
function updateTrack(force=false){
 const newIndex=tracks.findLastIndex(c=>c.seconds<=t);
 const changed=newIndex!==index;index=newIndex;
 shell.classList.toggle('live',live);
 $('play').setAttribute('aria-pressed',String(live));
 $('play').title=live?tr('Пауза','Pause'):tr('Продолжить','Resume');
 $('play').setAttribute('aria-label',$('play').title);
 if($('song')){
  $('song').textContent=tracks[index]?.name||current?.title||'';
  $('time').textContent=stamp(t);$('duration').textContent=stamp(duration);
  if(!$('seek').matches(':active')){$('seek').max=duration||1;$('seek').value=t;$('seek').style.setProperty('--fill',100*t/(duration||1)+'%')}
 }
 if(changed||force){
  $('next').disabled=!tracks[index+1];$('previous').disabled=!tracks.length;
  $('queue').classList.toggle('on',view==='player'&&drawer&&!mini);
  document.querySelectorAll('.track').forEach((el,i)=>el.classList.toggle('current',i===index));
  const row=document.querySelector('.track.current');
  if(row&&Date.now()>follow)row.parentElement.scrollTo({top:row.offsetTop-(row.parentElement.clientHeight-row.offsetHeight)/2,behavior:'smooth'});
 }
}
window.addEventListener('message',e=>{
 if(e.origin!==stream||e.source!==frame?.contentWindow)return;
 if(e.data.error){playingError=true;live=false;if(view==='player')render();return}
 if(!Number.isFinite(e.data.time))return;
 bridgeReady=true;playingError=false;
 if(pendingControl){const {op,value}=pendingControl;pendingControl=null;control(op,value)}
 t=e.data.time;duration=Number(e.data.duration)||0;live=e.data.live===true;updateTrack()
});
function skip(direction,carousel){
 if(current&&!carousel){
  const c=tracks[index+direction];if(c)control('seek',c.seconds);else if(direction<0)control('seek',0);return;
 }
 const list=items();if(!list.length)return;
 slide=(slide+direction+list.length)%list.length;
 if(!p.compact&&!carousel)pref('compact',true);
 if(!['home','later'].includes(view))view='home';
 render(true)
}
let noticeTimer;
function notify(s,progress=false){
 clearTimeout(noticeTimer);
 const n=$('notice');n.textContent=s;n.hidden=!s;n.classList.toggle('busy',progress);
 if(s&&!progress)noticeTimer=setTimeout(()=>n.hidden=true,5200);
}
function command(action,b){
 const data=b?.dataset||{};
 switch(action){
 case 'home':case 'later':case 'history':slide=0;query='';navigate(action);break;
 case 'appearance':case 'options':case 'settings':case 'about':case 'taste':navigate(action);break;
 case 'list':case 'single':pref('compact',action==='single');slide=0;render(true);break;
 case 'album':
  rememberCollection();origin=view;selected=data.key;stars=0;reason='';
  if(!find(selected)){notify(tr('Нет данных об альбоме','Album details unavailable'));break}
  send('seen',{key:selected});if(!state.seen.includes(selected))state.seen.push(selected);
  navigate('detail');break;
 case 'back':navigate(origin);if($('rows'))$('rows').scrollTop=offsets[origin]||0;break;
 case 'save':send('save',{key:selected});break;
 case 'source':case 'external':send(action,{key:action==='source'||view==='detail'?selected:key(current)});break;
 case 'more': $('more').hidden=false;b.remove();break;
 case 'rate':stars=+data.n;reason='';b.focus({preventScroll:true});b.onmouseenter();confirmRating();break;
 case 'reason':reason=data.reason;confirmRating();break;
 case 'commit':send('rate',{key:selected,value:stars,reason});break;
 case 'check':send('check');if(state.update==='ready'&&current)notify(tr('Сначала закройте плеер','Close the player first'));break;
 case 'original':send('original');break;
 case 'en':case 'ru':pref('language',action);render();break;
 case 'select':opened=opened===data.k?'':data.k;settings();break;
 case 'option':pref(data.k,data.k==='model'?data.text:+data.i);opened='';settings();break;
 case 'search':case 'similar':case 'surprise':
  if(busy)return;send('search',{mode:action,key:selected});slide=0;navigate('home');notify(tr('Запускаю поиск…','Starting search…'),true);break;
 case 'listen':start(find(selected));break;
 case 'prev':case 'next':skip(action==='prev'?-1:1,b.classList.contains('arrow'));break;
 case 'play':if(current&&playingError)navigate('player');else if(current)control('toggle');else start(view==='detail'?find(selected):items()[slide]||items()[0]);break;
 case 'queue':if(current){
  if(view!=='player'){rememberCollection();prevView=view==='detail'?origin:view}
  const closing=view==='player'&&drawer&&!mini;
  if(closing&&$('tracks')&&!matchMedia('(prefers-reduced-motion: reduce)').matches){
   $('tracks').animate([{transform:'none',opacity:1},{transform:'translateY(100%)',opacity:0}],{duration:175,easing:'ease-in'}).finished.then(()=>{if(view==='player'){drawer=false;render()}});
  }else{drawer=!closing;navigate('player')}
 }break;
 case 'return':returnToList();break;
 case 'mini':mini=!mini;send('mini',{value:mini});render(true);break;
 case 'stop':stop();returnToList();break;
 case 'seek':follow=0;control('seek',tracks[+data.i].seconds);break;
 }
}
document.addEventListener('click',e=>{
 const b=e.target.closest('button[data-do]');if(!b)return;
 command(b.dataset.do,b)
});
document.addEventListener('keydown',e=>{if(e.key==='Escape'){if(opened){opened='';settings()}else navigate(view==='detail'?origin:'home')}});
document.addEventListener('input',e=>{
 const b=e.target;
 if(b.type==='range'&&b.dataset.k){$(b.dataset.k+'Val').textContent=b.value+'%';b.style.setProperty('--fill',(b.value-80)*1.25+'%')}
});
document.addEventListener('change',e=>{
 const b=e.target;
 if(b.id==='genres'){if(b.value.trim())pref('genres',b.value.trim());else b.value=p.genres}
 else if(b.id==='seek')control('seek',+b.value);
 else if(b.type==='range'&&b.dataset.k){pref(b.dataset.k,+b.value);scale()}
});
for(const region of [$('drag'),$('oracle')])region.onmousedown=e=>{if(!e.button&&!e.target.closest('button')){e.preventDefault();send('drag')}};
document.addEventListener('error',e=>{if(e.target instanceof HTMLImageElement&&!e.target.src.endsWith('crypt.png'))e.target.src='crypt.png'},true);
host.addEventListener('message',({data:d})=>{
 if(typeof d==='number'){if(live)incoming=Math.max(incoming,d);return}
 if(d.kind==='album'&&current){tracks=parseTracks(d.description);if(view==='player')render();else updateTrack(true);return}
 if(d.kind==='state'){
  state=d;p=d.prefs;
  if(d.action==='rated'){view='history';query='';slide=0}
  if(d.action==='saved')view=origin;
  if(d.action==='refresh'&&view==='home')slide=0;
  render();return
 }
 if(d.kind==='missing'){unavailable.add(d.key);if(view==='detail'&&selected===d.key)render();return}
 if(d.kind==='notice'){notify(d.text);return}
 if(d.kind==='status'){
  if(!state)return;
  busy=d.busy;$('plus').disabled=busy;$('plus').classList.toggle('on',busy);
  if(d.text||$('notice').classList.contains('busy'))notify(d.text,busy);
  if(state&&state.update!==d.update){state.update=d.update;if(view==='about')settings()}
 }
});
const ctx=$('vu').getContext('2d'),samples=Array(24).fill(0);
let incoming=0,average=0,accent=0;
const reduced=matchMedia('(prefers-reduced-motion: reduce)');
const ink=ctx.createLinearGradient(0,6,0,60);
ink.addColorStop(0,'#efffff');ink.addColorStop(.52,'#67ffaf');ink.addColorStop(1,'#08a855');
setInterval(()=>{
 if(!live&&!samples.some(Boolean)&&!accent)return;
 const peak=live?incoming:0;
 incoming=0;
 // Normalize to the recent volume, retaining headroom for transients.
 const ref=Math.max(.035,average);
 const attack=Math.max(0,Math.min(1,(peak/ref-1.08)*1.8));
 if(peak>0)average+=(peak-average)*.065;
 else average*=.986;
 accent=live?Math.max(attack,accent*.74):0;
 if(accent<.003)accent=0;
 level=live?Math.max(level*.69,Math.min(1,.52*peak/ref+.25*attack)):0;
 if(level<.002)level=0;
 samples.pop();samples.unshift(level);
 shell.style.setProperty('--peak',reduced.matches?0:level);
 shell.style.setProperty('--hit',reduced.matches?0:accent);
 ctx.clearRect(0,0,428,68);ctx.fillStyle=ink;
 for(let i=0;i<samples.length;i++){
  const h=Math.round(samples[i]*(6+Math.min(i,10)*.51-Math.max(0,i-12)*.41));
  for(const x of [154-i*6,270+i*6]){
   for(let j=0;j<h;j++)ctx.fillRect(x,57-j*4,4,3);
   if(h){ctx.fillStyle='#ddffec';ctx.fillRect(x,53-h*4,4,2);ctx.fillStyle=ink}
  }
 }
},40);
send('ready');
