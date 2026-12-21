const $=s=>document.querySelector(s);
const ls=(k,d)=>{try{const v=JSON.parse(localStorage[k]);return v??d}catch{return d}};
let files=[],rootDir='',cur=decodeURIComponent(location.hash.slice(2)),fresh=new Set(),
  openDirs=new Set(ls('openDirs',[])),pins=new Set(ls('pins',[])),recent=ls('recent',[]),read=new Set(ls('read',[])),
  onlyDocs=localStorage.onlyDocs==='1',visible=[],searchResults=[],searchTimer=0,searchSeq=0;
if(localStorage.theme==='light')document.body.classList.add('light');
const IMG=new Set(['png','jpg','jpeg','gif','svg','webp']);
const extOf=p=>(p.split('.').pop()||'').toLowerCase();
const isImage=p=>IMG.has(extOf(p));
async function load(){const r=await fetch('/api/files');const d=await r.json();files=d.files;rootDir=d.root||'';render()}
const esc=s=>s.replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const svg=(cls,d)=>'<svg class="'+cls+'" viewBox="0 0 24 24" fill="currentColor"><path d="'+d+'"/></svg>';
const CHEV='<svg class="chev" viewBox="0 0 24 24" fill="currentColor"><path d="M9 6l6 6-6 6z"/></svg>';
const FOLDER=svg('fo fo-c','M3 5.5A1.5 1.5 0 0 1 4.5 4h5l2 2.5h8A1.5 1.5 0 0 1 21 8v10.5a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 18.5z')
  +svg('fo fo-o','M3 5.5A1.5 1.5 0 0 1 4.5 4h5l2 2.5h7A1.5 1.5 0 0 1 20 8v1.5H7.2a1.5 1.5 0 0 0-1.4 1L3 18.5zM6.6 11h15.2l-2.9 8a1.5 1.5 0 0 1-1.4 1H3.6z');
const TYPE={html:'html',htm:'html',md:'md',pdf:'pdf',png:'img',jpg:'img',jpeg:'img',gif:'img',svg:'img',webp:'img',txt:'txt'};
function buildTree(list){
  const root={dirs:{},files:[],m:0,n:0,path:''};
  for(const f of list){
    let node=root;node.m=Math.max(node.m,f.mtime);node.n++;
    for(const p of f.path.split('/').slice(0,-1)){
      node=node.dirs[p]??={dirs:{},files:[],m:0,n:0,path:(node.path?node.path+'/':'')+p};
      node.m=Math.max(node.m,f.mtime);node.n++;
    }
    node.files.push(f);
  }
  return root;
}
function filteredFiles(){
  const q=$('#q').value.trim().toLowerCase();
  return files.filter(f=>{
    if(onlyDocs&&isImage(f.path))return false;
    if(q&&!f.path.toLowerCase().includes(q))return false;
    return true;
  });
}
function whenOf(f){
  const d=new Date(f.mtime),now=new Date();
  if(d.toDateString()===now.toDateString())return d.toLocaleTimeString('vi',{hour:'2-digit',minute:'2-digit'});
  const p=n=>String(n).padStart(2,'0');
  return p(d.getDate())+'/'+p(d.getMonth()+1)+(d.getFullYear()!==now.getFullYear()?'/'+String(d.getFullYear()).slice(-2):'');
}
function fileAnchor(f,depth){
  const name=f.path.slice(f.path.lastIndexOf('/')+1),t=TYPE[extOf(name)]||'txt';
  return '<a class="f'+(f.path===cur?' cur':'')+(read.has(f.path)?' read':'')+(fresh.has(f.path)?' fresh':'')+'" style="--d:'+depth+'" href="#/'+encodeURIComponent(f.path)+'" title="'+esc(f.path)+'">'
    +CHEV+'<span class="dot t-'+t+'"></span><span class="nm">'+esc(name)+'</span><small>'+whenOf(f)+'</small></a>';
}
function renderNode(node,depth,q){
  const dirs=Object.entries(node.dirs).sort((a,b)=>b[1].m-a[1].m).map(([name,d])=>{
    const open=q||openDirs.has(d.path)||cur.startsWith(d.path+'/');
    return '<details data-d="'+esc(d.path)+'"'+(open?' open':'')+'><summary style="--d:'+depth+'">'+CHEV+FOLDER
      +'<span class="nm">'+esc(name)+'</span><span class="cnt">'+d.n+'</span></summary>'+renderNode(d,depth+1,q)+'</details>'}).join('');
  const fl=node.files.sort((a,b)=>b.mtime-a.mtime).map(f=>fileAnchor(f,depth)).join('');
  return dirs+fl;
}
function collect(node,out){
  for(const [,d] of Object.entries(node.dirs).sort((a,b)=>b[1].m-a[1].m))collect(d,out);
  for(const f of node.files.sort((a,b)=>b.mtime-a.mtime))out.push(f.path);
}
function renderSpecial(){
  const el=$('#special'),q=$('#q').value.trim();
  if(q){el.innerHTML='';return}
  let h='';
  const pinFiles=[...pins].map(p=>files.find(f=>f.path===p)).filter(Boolean);
  if(pinFiles.length)h+='<div class="sec"><div class="sh">Đã ghim</div>'+pinFiles.map(f=>'<div class="sp">'+fileAnchor(f,0)+'<button class="rm" data-p="'+esc(f.path)+'" title="Bỏ ghim">✕</button></div>').join('')+'</div>';
  const rec=recent.map(p=>files.find(f=>f.path===p)).filter(f=>f&&!pins.has(f.path)).slice(0,8);
  if(rec.length)h+='<div class="sec"><div class="sh">Gần đây</div>'+rec.map(f=>fileAnchor(f,0)).join('')+'</div>';
  el.innerHTML=h;
}
function render(){
  const q=$('#q').value.trim().toLowerCase();
  document.body.classList.toggle('searching',q.length>=2);
  const root=buildTree(filteredFiles());
  $('#tree').innerHTML=renderNode(root,0,q);
  visible=[];collect(root,visible);
  renderSpecial();
}
$('#tree').addEventListener('toggle',e=>{const d=e.target.dataset.d;if(!d||$('#q').value)return;e.target.open?openDirs.add(d):openDirs.delete(d);localStorage.openDirs=JSON.stringify([...openDirs])},true);
function viewUrl(path,bust){
  const base='/f/'+path.split('/').map(encodeURIComponent).join('/');
  const qs=[];
  if(/\.md$/i.test(path))qs.push('theme='+(document.body.classList.contains('light')?'light':'dark'));
  if(bust)qs.push('t='+Date.now());
  return base+(qs.length?'?'+qs.join('&'):'');
}
function touchRecent(p){
  recent=[p,...recent.filter(x=>x!==p)].slice(0,20);
  localStorage.recent=JSON.stringify(recent);
  read.add(p);localStorage.read=JSON.stringify([...read].slice(-500));
}
function updatePinBtn(){
  const b=$('#pin'),on=!!cur&&pins.has(cur),label=on?'Bỏ ghim (p)':'Ghim file (p)';
  b.classList.toggle('on',on);b.title=label;b.setAttribute('aria-label',label);b.setAttribute('aria-pressed',String(on));
}
function updateThemeBtn(){
  const l=document.body.classList.contains('light'),b=$('#theme'),label=l?'Chuyển tối (t)':'Chuyển sáng (t)';
  b.title=label;b.setAttribute('aria-label',label);
}
function setCur(path){
  const el=$('#cur');
  if(!path){el.textContent='Chưa chọn tài liệu';el.title='';return}
  const i=path.lastIndexOf('/');
  el.title=path;
  el.innerHTML=(i>=0?'<span class="dir">'+esc(path.slice(0,i+1))+'</span>':'')+'<b>'+esc(path.slice(i+1))+'</b>';
}
function show(keepScroll){
  const v=$('#view'),img=$('#imgview'),wrap=$('#imgwrap');
  if(!cur){v.hidden=true;wrap.hidden=true;$('#empty').hidden=false;$('#open').hidden=true;setCur('');document.title='Đèn bàn — Thư viện đêm';updatePinBtn();return}
  $('#empty').hidden=true;
  if(isImage(cur)){
    v.hidden=true;wrap.hidden=false;img.classList.remove('zoom');
    img.src='/f/'+cur.split('/').map(encodeURIComponent).join('/')+(keepScroll?'?t='+Date.now():'');
  }else{
    wrap.hidden=true;img.removeAttribute('src');
    let y=0;if(keepScroll){try{y=v.contentWindow.scrollY}catch{}}
    v.hidden=false;
    v.onload=()=>{if(y)try{v.contentWindow.scrollTo(0,y)}catch{}};
    v.src=viewUrl(cur,keepScroll);
  }
  setCur(cur);$('#open').href=viewUrl(cur,false);$('#open').hidden=false;
  document.title=cur.split('/').pop()+' — Đèn bàn';
  fresh.delete(cur);localStorage.lastDoc=cur;
  touchRecent(cur);updatePinBtn();render();
}
const narrow=matchMedia('(max-width:1100px)');
if(localStorage.collapsed==='1')document.body.classList.add('collapsed');
function toggleSidebar(){
  if(narrow.matches)document.body.classList.toggle('open');
  else localStorage.collapsed=document.body.classList.toggle('collapsed')?'1':'0';
}
const closeOverlay=()=>document.body.classList.remove('open');
$('#tog').onclick=toggleSidebar;
$('#scrim').onclick=closeOverlay;
$('#close').onclick=closeOverlay;
$('#tree').addEventListener('click',e=>{if(e.target.closest('a.f'))closeOverlay()});
$('#searchres').addEventListener('click',e=>{if(e.target.closest('a.sr'))closeOverlay()});
$('#special').addEventListener('click',e=>{
  const rm=e.target.closest('.rm');
  if(rm){e.preventDefault();e.stopPropagation();pins.delete(rm.dataset.p);localStorage.pins=JSON.stringify([...pins]);render();return}
  if(e.target.closest('a.f'))closeOverlay();
});
narrow.addEventListener('change',closeOverlay);
function step(d){
  if(!visible.length)return;
  const i=visible.indexOf(cur);
  const n=i<0?0:(i+d+visible.length)%visible.length;
  location.hash='#/'+encodeURIComponent(visible[n]);
}
function togglePin(){
  if(!cur)return;
  pins.has(cur)?pins.delete(cur):pins.add(cur);
  localStorage.pins=JSON.stringify([...pins]);updatePinBtn();render();
}
let copyTimer=0;
async function copyPath(){
  if(!cur)return;
  const full=(rootDir?rootDir+'/':'')+cur,b=$('#copy');
  try{await navigator.clipboard.writeText(full)}
  catch{const ta=document.createElement('textarea');ta.value=full;document.body.appendChild(ta);ta.select();document.execCommand('copy');ta.remove()}
  b.classList.add('done');b.title='Đã copy đường dẫn';clearTimeout(copyTimer);
  copyTimer=setTimeout(()=>{b.classList.remove('done');b.title='Copy đường dẫn'},900);
}
function toggleTheme(){
  document.body.classList.toggle('light');
  localStorage.theme=document.body.classList.contains('light')?'light':'dark';
  updateThemeBtn();
  if(cur&&/\.md$/i.test(cur))show(true);
}
$('#pin').onclick=togglePin;
$('#copy').onclick=copyPath;
$('#reload').onclick=()=>{if(cur)show(true)};
$('#theme').onclick=toggleTheme;
$('#imgview').onclick=()=>$('#imgview').classList.toggle('zoom');
$('#only').checked=onlyDocs;
$('#only').onchange=()=>{onlyDocs=$('#only').checked;localStorage.onlyDocs=onlyDocs?'1':'0';render()};
function hl(text,q){
  const lq=q.toLowerCase(),lt=text.toLowerCase();
  let out='',pos=0,i=0;
  while((i=lt.indexOf(lq,i))>=0){
    out+=esc(text.slice(pos,i))+'<mark>'+esc(text.slice(i,i+lq.length))+'</mark>';
    i+=lq.length;pos=i;
  }
  return out+esc(text.slice(pos));
}
function renderSearch(){
  const q=$('#q').value.trim(),el=$('#searchres');
  if(q.length<2||!searchResults.length){el.innerHTML='';return}
  el.innerHTML='<div class="sh">Trong nội dung · '+searchResults.length+' file</div>'+searchResults.map(r=>
    '<a class="sr" href="#/'+encodeURIComponent(r.path)+'"><div class="p">'+esc(r.path)+'</div>'+r.hits.map(h=>'<div class="snip">'+hl(h,q)+'</div>').join('')+'</a>').join('');
}
function scheduleSearch(){
  clearTimeout(searchTimer);
  const q=$('#q').value.trim();
  if(q.length<2){searchResults=[];renderSearch();return}
  $('#searchres').innerHTML='';
  searchTimer=setTimeout(async()=>{
    const seq=++searchSeq;
    try{const r=await fetch('/api/search?q='+encodeURIComponent(q));const d=await r.json();if(seq!==searchSeq)return;searchResults=d.results||[]}
    catch{if(seq!==searchSeq)return;searchResults=[]}
    renderSearch();
  },180);
}
addEventListener('hashchange',()=>{cur=decodeURIComponent(location.hash.slice(2));show(false);closeOverlay()});
$('#q').addEventListener('input',()=>{render();scheduleSearch()});
const typing=()=>{const a=document.activeElement;return !!a&&(a.tagName==='INPUT'||a.tagName==='TEXTAREA'||a.isContentEditable)};
addEventListener('keydown',e=>{
  if(e.key==='/'&&!typing()){e.preventDefault();narrow.matches?document.body.classList.add('open'):(document.body.classList.remove('collapsed'),localStorage.collapsed='0');$('#q').focus();return}
  if(e.key==='Escape'){$('#q').value='';render();scheduleSearch();$('#q').blur();closeOverlay();return}
  if(typing()||e.ctrlKey||e.metaKey||e.altKey)return;
  if(e.key==='b')toggleSidebar();
  else if(e.key==='j')step(1);
  else if(e.key==='k')step(-1);
  else if(e.key==='r'){if(cur)show(true)}
  else if(e.key==='p')togglePin();
  else if(e.key==='t')toggleTheme();
});
function connect(){
  const es=new EventSource('/api/events');
  es.onopen=()=>$('#dot').classList.add('on');
  es.onerror=()=>$('#dot').classList.remove('on');
  es.onmessage=async e=>{
    const changed=JSON.parse(e.data);
    const before=new Set(files.map(f=>f.path+f.mtime));
    await load();
    for(const f of files)if(!before.has(f.path+f.mtime)&&f.path!==cur)fresh.add(f.path);
    if(cur&&!files.some(f=>f.path===cur)){cur='';history.replaceState(null,'','#/');show(false);return}
    // reload view if current file or any asset (css/js/img, possibly ../shared) changed
    if(cur&&changed.some(c=>c===cur||/\.(css|js|png|jpe?g|gif|svg|webp|json)$/i.test(c)))show(true);
    render();
  };
}
updateThemeBtn();updatePinBtn();
load().then(()=>{
  if(!cur){
    const last=localStorage.lastDoc;
    if(last&&files.some(f=>f.path===last))cur=last;
  }
  if(cur)history.replaceState(null,'','#/'+encodeURIComponent(cur));
  show(false);
  connect();
});
