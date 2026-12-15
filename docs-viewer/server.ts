#!/usr/bin/env bun
// docs-viewer: browse spec / flow / guide HTML files with live reload.
// Usage: bun server.ts [root=~/Documents] [--port 4321]
// Under lerd (host-proxy site, see .lerd.yaml) HOST/PORT are injected.
import { watch, lstatSync, readdirSync, realpathSync, existsSync, type FSWatcher } from "node:fs";
import { join, resolve, relative, extname, sep } from "node:path";
import { homedir, networkInterfaces } from "node:os";

const args = process.argv.slice(2);
const portIdx = args.indexOf("--port");
const PORT = Number(portIdx >= 0 ? args[portIdx + 1] : process.env.PORT ?? process.env.DOCS_PORT ?? 4321);
const positional = args.filter((a, i) => !a.startsWith("--") && args[i - 1] !== "--port");
const ROOT = resolve(positional[0] ?? process.env.DOCS_ROOT ?? join(homedir(), "Documents"));

if (!existsSync(ROOT)) { console.error(`docs-viewer: root not found: ${ROOT}`); process.exit(1); }
const ROOT_REAL = realpathSync(ROOT);
// Host header allowlist: blocks DNS rebinding to 127.0.0.1:PORT.
const HOSTS = new Set(["localhost", "127.0.0.1", "[::1]", ...(process.env.DOCS_HOSTS ?? "docs.test").split(",")]);

const VIEWABLE = new Set([".html", ".htm", ".md", ".pdf", ".png", ".jpg", ".jpeg", ".gif", ".svg", ".webp", ".txt"]);
const IGNORE = /(^|\/)(\.|node_modules)/;

type Entry = { path: string; mtime: number; size: number };

function scan(dir = ROOT, out: Entry[] = []): Entry[] {
  let names: string[];
  try { names = readdirSync(dir); } catch { return out; }
  for (const name of names) {
    if (name.startsWith(".") || name === "node_modules") continue;
    const full = join(dir, name);
    let st;
    try { st = lstatSync(full); } catch { continue; }
    if (st.isSymbolicLink()) continue; // never follow links out of ROOT (or into loops)
    if (st.isDirectory()) scan(full, out);
    else if (VIEWABLE.has(extname(name).toLowerCase()))
      out.push({ path: relative(ROOT, full).split(sep).join("/"), mtime: st.mtimeMs, size: st.size });
  }
  return out;
}

// ---- live reload: fs.watch → SSE ----
const clients = new Set<ReadableStreamDefaultController>();
const enc = new TextEncoder();
let pending = new Set<string>();
let timer: Timer | null = null;

function onChange(file: string | Buffer | null) {
  if (!file) return;
  const f = String(file).split(sep).join("/");
  if (IGNORE.test(f)) return;
  pending.add(f);
  timer ??= setTimeout(() => {
    const msg = enc.encode(`data: ${JSON.stringify([...pending])}\n\n`);
    pending = new Set();
    timer = null;
    for (const c of clients) { try { c.enqueue(msg); } catch { clients.delete(c); } }
  }, 150);
}

let watcher: FSWatcher | null = null;
function arm() {
  try {
    watcher = watch(ROOT, { recursive: true }, (_ev, file) => onChange(file));
    watcher.on("error", (e) => { console.error("watch error, re-arming:", e); watcher?.close(); setTimeout(arm, 1000); });
  } catch (e) { console.error("watch failed, retrying:", e); setTimeout(arm, 5000); }
}
arm();

// keep-alive so proxies / browsers don't drop the stream
setInterval(() => { for (const c of clients) { try { c.enqueue(enc.encode(": ping\n\n")); } catch { clients.delete(c); } } }, 25000);

function isLocal(ip?: string): boolean {
  if (!ip) return false;
  ip = ip.replace(/^::ffff:/, "");
  if (ip === "::1" || ip.startsWith("127.")) return true;
  return Object.values(networkInterfaces()).some((l) => l?.some((a) => a.address === ip));
}

function safePath(p: string): string | null {
  let rel: string;
  try { rel = decodeURIComponent(p); } catch { return null; }
  if (rel.split("/").some((seg) => seg.startsWith(".") || seg === "node_modules")) return null;
  const full = resolve(ROOT, rel);
  if (!full.startsWith(ROOT + sep)) return null;
  let real: string;
  try { real = realpathSync(full); } catch { return full; } // missing → 404 later
  return real.startsWith(ROOT_REAL + sep) ? real : null;
}

Bun.serve({
  hostname: process.env.HOST ?? "127.0.0.1",
  port: PORT,
  idleTimeout: 0,
  async fetch(req, server) {
    // lerd binds 0.0.0.0 and nginx (pasta) reaches us via this host's own LAN IP,
    // so only accept connections whose source is one of this machine's addresses.
    if (!isLocal(server.requestIP(req)?.address)) return new Response("forbidden", { status: 403 });
    const host = (req.headers.get("host") ?? "").replace(/:\d+$/, "");
    if (!HOSTS.has(host)) return new Response("forbidden host", { status: 403 });
    const url = new URL(req.url);
    if (url.pathname === "/") return new Response(PAGE, { headers: { "content-type": "text/html; charset=utf-8" } });
    if (url.pathname === "/api/files") return Response.json({ root: ROOT, files: scan().sort((a, b) => a.path.localeCompare(b.path)) });
    if (url.pathname === "/api/events") {
      let ctrl: ReadableStreamDefaultController;
      const stream = new ReadableStream({
        start(c) { ctrl = c; clients.add(c); c.enqueue(enc.encode(": hi\n\n")); },
        cancel() { clients.delete(ctrl); },
      });
      return new Response(stream, { headers: { "content-type": "text/event-stream", "cache-control": "no-cache", "x-accel-buffering": "no" } });
    }
    if (url.pathname.startsWith("/f/")) {
      const full = safePath(url.pathname.slice(3));
      if (!full) return new Response("forbidden", { status: 403 });
      const file = Bun.file(full);
      if (!(await file.exists())) return new Response("not found", { status: 404 });
      const headers: Record<string, string> = { "cache-control": "no-store" };
      if (full.endsWith(".md") || full.endsWith(".txt")) headers["content-type"] = "text/plain; charset=utf-8";
      return new Response(file, { headers });
    }
    return new Response("not found", { status: 404 });
  },
});

console.log(`docs-viewer: http://${process.env.HOST ?? "127.0.0.1"}:${PORT}  (root: ${ROOT})`);

const PAGE = /* html */ `<!DOCTYPE html>
<html lang="vi"><head><meta charset="utf-8"><title>Docs</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
:root{--bg:#1a1b26;--panel:#16161e;--fg:#c0caf5;--muted:#565f89;--accent:#7aa2f7;--hi:#283457;--new:#9ece6a}
*{box-sizing:border-box}
body{margin:0;display:flex;height:100vh;font:13px/1.45 system-ui,sans-serif;background:var(--bg);color:var(--fg)}
aside{width:300px;min-width:200px;resize:horizontal;overflow:auto;background:var(--panel);border-right:1px solid #2a2e42;display:flex;flex-direction:column}
header{padding:10px;position:sticky;top:0;background:var(--panel);border-bottom:1px solid #2a2e42}
header b{display:flex;justify-content:space-between;align-items:center;margin-bottom:6px}
#dot{width:8px;height:8px;border-radius:50%;background:#f7768e}#dot.on{background:var(--new)}
input{width:100%;padding:6px 8px;border-radius:6px;border:1px solid #2a2e42;background:var(--bg);color:var(--fg)}
#tree{padding:6px 0}
summary,a.f{display:flex;align-items:center;gap:6px;padding:3px 10px 3px calc(8px + var(--d)*14px);white-space:nowrap;cursor:pointer}
summary{list-style:none;color:var(--fg);font-weight:500}summary::-webkit-details-marker{display:none}
summary:hover,a.f:hover{background:#1f2335}
.chev{width:10px;flex:none;color:var(--muted);transition:transform .1s}details[open]>summary .chev{transform:rotate(90deg)}
svg{width:16px;height:16px;flex:none}
.fo{color:#e0af68}details[open]>summary .fo-c,details:not([open])>summary .fo-o{display:none}
.nm{overflow:hidden;text-overflow:ellipsis;min-width:0}
summary .cnt{color:var(--muted);font-size:11px}
a.f{color:var(--fg);text-decoration:none}a.f .chev{visibility:hidden}
a.f.cur{background:var(--hi);color:var(--accent)}
a.f.fresh .nm::after{content:" ●";color:var(--new)}
a.f small{color:var(--muted);margin-left:auto;padding-left:6px;font-size:11px}
.t-html{color:#ff9e64}.t-md{color:#7aa2f7}.t-pdf{color:#f7768e}.t-img{color:#9ece6a}.t-txt{color:#a9b1d6}
main{flex:1;display:flex;flex-direction:column;min-width:0}
#bar{padding:6px 12px;border-bottom:1px solid #2a2e42;display:flex;gap:12px;align-items:center;color:var(--muted)}
#bar a{color:var(--accent)}#bar span{flex:1;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#tog{background:none;border:0;color:var(--fg);cursor:pointer;padding:2px;display:flex;border-radius:4px}#tog:hover{background:#1f2335}#tog svg{width:18px;height:18px}
#scrim{display:none}
body.collapsed aside{display:none}
/* narrow screens: sidebar hidden, opens as overlay */
@media (max-width:1100px){
  aside{position:fixed;z-index:10;inset:0 auto 0 0;max-width:85vw;box-shadow:4px 0 24px #0008}
  body:not(.open) aside{display:none}
  body.collapsed.open aside{display:flex}
  body.open #scrim{display:block;position:fixed;inset:0;z-index:9;background:#0006}
}
iframe{flex:1;border:0;background:#fff}
#empty{margin:auto;color:var(--muted)}
</style></head><body>
<aside><header><b>Docs <i id="dot" title="live reload"></i></b><input id="q" placeholder="Lọc file… (/)" autocomplete="off"></header><div id="tree"></div></aside>
<div id="scrim"></div>
<main><div id="bar"><button id="tog" title="Ẩn/hiện danh sách (b)"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/></svg></button><span id="cur">—</span><a id="open" target="_blank" hidden>mở tab mới ↗</a></div><div id="empty">Chọn file bên trái</div><iframe id="view" sandbox="allow-scripts allow-same-origin allow-popups allow-popups-to-escape-sandbox allow-forms allow-modals allow-downloads" hidden></iframe></main>
<script>
const $=s=>document.querySelector(s);
let files=[],cur=decodeURIComponent(location.hash.slice(2)),fresh=new Set(),openDirs=new Set(JSON.parse(localStorage.openDirs||'[]'));
const DAY=864e5;
async function load(){const r=await fetch('/api/files');files=(await r.json()).files;render()}
const esc=s=>s.replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
const svg=(cls,d)=>'<svg class="'+cls+'" viewBox="0 0 24 24" fill="currentColor"><path d="'+d+'"/></svg>';
const CHEV='<svg class="chev" viewBox="0 0 24 24" fill="currentColor"><path d="M9 6l6 6-6 6z"/></svg>';
const FOLDER=svg('fo fo-c','M3 5.5A1.5 1.5 0 0 1 4.5 4h5l2 2.5h8A1.5 1.5 0 0 1 21 8v10.5a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 18.5z')
  +svg('fo fo-o','M3 5.5A1.5 1.5 0 0 1 4.5 4h5l2 2.5h7A1.5 1.5 0 0 1 20 8v1.5H7.2a1.5 1.5 0 0 0-1.4 1L3 18.5zM6.6 11h15.2l-2.9 8a1.5 1.5 0 0 1-1.4 1H3.6z');
const FILE='M6 2.5h8l5 5v13a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1v-17a1 1 0 0 1 1-1zm7.5 1v4.5H18';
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
function renderNode(node,depth,q){
  const dirs=Object.entries(node.dirs).sort((a,b)=>b[1].m-a[1].m).map(([name,d])=>{
    const open=q||openDirs.has(d.path)||cur.startsWith(d.path+'/');
    return '<details data-d="'+esc(d.path)+'"'+(open?' open':'')+'><summary style="--d:'+depth+'">'+CHEV+FOLDER
      +'<span class="nm">'+esc(name)+'</span><span class="cnt">'+d.n+'</span></summary>'+renderNode(d,depth+1,q)+'</details>'}).join('');
  const fl=node.files.sort((a,b)=>b.mtime-a.mtime).map(f=>{
    const name=f.path.slice(f.path.lastIndexOf('/')+1),t=TYPE[name.split('.').pop().toLowerCase()]||'txt';
    const when=Date.now()-f.mtime<DAY?new Date(f.mtime).toLocaleTimeString('vi',{hour:'2-digit',minute:'2-digit'}):new Date(f.mtime).toLocaleDateString('vi');
    return '<a class="f'+(f.path===cur?' cur':'')+(fresh.has(f.path)?' fresh':'')+'" style="--d:'+depth+'" href="#/'+encodeURIComponent(f.path)+'" title="'+esc(f.path)+'">'
      +CHEV+svg('t-'+t,FILE)+'<span class="nm">'+esc(name)+'</span><small>'+when+'</small></a>'}).join('');
  return dirs+fl;
}
function render(){
  const q=$('#q').value.toLowerCase();
  $('#tree').innerHTML=renderNode(buildTree(q?files.filter(f=>f.path.toLowerCase().includes(q)):files),0,q);
}
$('#tree').addEventListener('toggle',e=>{const d=e.target.dataset.d;if(!d||$('#q').value)return;e.target.open?openDirs.add(d):openDirs.delete(d);localStorage.openDirs=JSON.stringify([...openDirs])},true);
function show(keepScroll){
  const v=$('#view');
  if(!cur){v.hidden=true;$('#empty').hidden=false;return}
  let y=0;if(keepScroll){try{y=v.contentWindow.scrollY}catch{}}
  v.hidden=false;$('#empty').hidden=true;
  const src='/f/'+cur.split('/').map(encodeURIComponent).join('/');
  v.onload=()=>{if(y)try{v.contentWindow.scrollTo(0,y)}catch{}};
  v.src=src+(keepScroll?'?t='+Date.now():'');
  $('#cur').textContent=cur;$('#open').href=src;$('#open').hidden=false;document.title=cur.split('/').pop()+' — Docs';
  fresh.delete(cur);render();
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
$('#tree').addEventListener('click',e=>{if(e.target.closest('a.f'))closeOverlay()});
narrow.addEventListener('change',closeOverlay);
addEventListener('hashchange',()=>{cur=decodeURIComponent(location.hash.slice(2));show(false);closeOverlay()});
$('#q').addEventListener('input',render);
addEventListener('keydown',e=>{if(e.key==='/'&&document.activeElement!==$('#q')){e.preventDefault();narrow.matches?document.body.classList.add('open'):(document.body.classList.remove('collapsed'),localStorage.collapsed='0');$('#q').focus()}if(e.key==='Escape'){$('#q').value='';render();$('#q').blur();closeOverlay()}
  if(e.key==='b'&&document.activeElement!==$('#q')&&!e.ctrlKey&&!e.metaKey&&!e.altKey)toggleSidebar()});
function connect(){
  const es=new EventSource('/api/events');
  es.onopen=()=>$('#dot').classList.add('on');
  es.onerror=()=>$('#dot').classList.remove('on');
  es.onmessage=async e=>{
    const changed=JSON.parse(e.data);
    const before=new Set(files.map(f=>f.path+f.mtime));
    await load();
    for(const f of files)if(!before.has(f.path+f.mtime)&&f.path!==cur)fresh.add(f.path);
    // reload view if current file or any asset (css/js/img, possibly ../shared) changed
    if(cur&&changed.some(c=>c===cur||/\\.(css|js|png|jpe?g|gif|svg|webp|json)$/i.test(c)))show(true);
    render();
  };
}
load().then(()=>show(false));connect();
</script></body></html>`;
