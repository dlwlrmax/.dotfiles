import { basename } from "node:path";

// ---- Markdown → HTML (no dependencies) ----
const escHtml = (s: string) => s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
const safeUrl = (u: string) => /^\s*(javascript|vbscript|data):/i.test(u) ? "#" : u;

function inlineMd(s: string): string {
  const codes: string[] = [];
  s = escHtml(s);
  s = s.replace(/`([^`]+)`/g, (_, c) => { codes.push(c); return `\u0000${codes.length - 1}\u0000`; });
  s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)(?:\s+&quot;[^)]*&quot;)?\)/g, (_, alt, url) =>
    `<img src="${safeUrl(url)}" alt="${alt}" loading="lazy">`);
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)(?:\s+&quot;[^)]*&quot;)?\)/g, (_, txt, url) =>
    `<a href="${safeUrl(url)}" target="_blank" rel="noopener">${txt}</a>`);
  s = s.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
  s = s.replace(/__([^_]+)__/g, "<strong>$1</strong>");
  s = s.replace(/(^|[^*])\*([^*\n]+)\*/g, "$1<em>$2</em>");
  s = s.replace(/~~([^~]+)~~/g, "<del>$1</del>");
  s = s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${codes[Number(i)]}</code>`);
  return s;
}

function mdToHtml(src: string): string {
  const lines = src.replace(/\r\n?/g, "\n").split("\n");
  const out: string[] = [];
  let para: string[] = [];
  const flushPara = () => {
    if (!para.length) return;
    out.push(`<p>${inlineMd(para.join("\n")).replace(/\n/g, "<br>")}</p>`);
    para = [];
  };
  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    const fence = line.match(/^\s*(```|~~~)\s*(\S*)\s*$/);
    if (fence) {
      flushPara();
      const marker = fence[1], lang = fence[2];
      const buf: string[] = [];
      i++;
      while (i < lines.length && !new RegExp(`^\\s*${marker}\\s*$`).test(lines[i])) buf.push(lines[i++]);
      i++; // closing fence
      out.push(`<pre><code${lang ? ` class="lang-${escHtml(lang)}"` : ""}>${escHtml(buf.join("\n"))}</code></pre>`);
      continue;
    }
    if (!line.trim()) { flushPara(); i++; continue; }
    const heading = line.match(/^(#{1,6})\s+(.*?)\s*#*\s*$/);
    if (heading) {
      flushPara();
      const lvl = heading[1].length;
      out.push(`<h${lvl}>${inlineMd(heading[2])}</h${lvl}>`);
      i++;
      continue;
    }
    if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(line)) { flushPara(); out.push("<hr>"); i++; continue; }
    if (line.includes("|") && i + 1 < lines.length && /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/.test(lines[i + 1])) {
      flushPara();
      const splitRow = (r: string) => r.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map((c) => c.trim());
      const head = splitRow(line);
      i += 2;
      const body: string[][] = [];
      while (i < lines.length && lines[i].includes("|") && lines[i].trim()) body.push(splitRow(lines[i++]));
      const firstHead = (head[0] ?? "").replace(/[*_]/g, "").trim();
      const tableClass = /^(#|stt|no\.?|idx|index)$/i.test(firstHead) ? ' class="tight-first"' : "";
      const labels = head.map((c) => escHtml(c.replace(/[*_`~]/g, "").trim()));
      out.push(`<div class="tw"><table${tableClass}><thead><tr>${head.map((c) => `<th>${inlineMd(c)}</th>`).join("")}</tr></thead><tbody>${body.map((r) => `<tr>${head.map((_, j) => `<td data-label="${labels[j] ?? ""}">${inlineMd(r[j] ?? "")}</td>`).join("")}</tr>`).join("")}</tbody></table></div>`);
      continue;
    }
    if (/^\s*>\s?/.test(line)) {
      flushPara();
      const buf: string[] = [];
      while (i < lines.length && /^\s*>\s?/.test(lines[i])) buf.push(lines[i++].replace(/^\s*>\s?/, ""));
      out.push(`<blockquote>${mdToHtml(buf.join("\n"))}</blockquote>`);
      continue;
    }
    if (/^\s*(?:[-*+]|\d+\.)\s+/.test(line)) {
      flushPara();
      const ordered = /^\s*\d+\.\s+/.test(line);
      const tag = ordered ? "ol" : "ul";
      const items: string[] = [];
      while (i < lines.length) {
        const m = lines[i].match(/^\s*(?:[-*+]|\d+\.)\s+(.*)$/);
        if (m) { items.push(m[1].trim()); i++; }
        else if (lines[i].trim() && /^\s{2,}/.test(lines[i]) && items.length) { items[items.length - 1] += " " + lines[i].trim(); i++; }
        else if (!lines[i].trim() && i + 1 < lines.length && /^\s*(?:[-*+]|\d+\.)\s+/.test(lines[i + 1])) i++;
        else break;
      }
      out.push(`<${tag}>${items.map((t) => `<li>${inlineMd(t)}</li>`).join("")}</${tag}>`);
      continue;
    }
    para.push(line.trim());
    i++;
  }
  flushPara();
  return out.join("\n");
}

export function mdPage(md: string, fullPath: string, theme: string): string {
  const name = basename(fullPath);
  const body = mdToHtml(md);
  return `<!DOCTYPE html><html lang="vi"${theme === "light" ? ' class="light"' : ""}><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="icon" href="/favicon.svg" type="image/svg+xml"><link rel="icon" href="/favicon.ico" sizes="any"><title>${escHtml(name)}</title>
<style>
:root{
  --paper:#19253e;--paper-top:#1b2945;--bg:#19253e;
  --surface:rgba(10,17,31,.30);--surface-2:rgba(255,255,255,.045);
  --code:rgba(255,189,118,.10);--pre-bg:rgba(10,17,31,.34);
  --fg:#d8e0f1;--fg-strong:#f7f9ff;--muted:#c2cee4;--faint:#9aaac7;
  --link:#ffbd76;--accent:#ffbd76;--accent-soft:rgba(255,189,118,.08);--accent-2:#8ce2c8;
  --border:rgba(255,255,255,.09);--border-soft:rgba(255,255,255,.055);
  --th-bg:rgba(255,255,255,.065);--card-bg:rgba(10,17,31,.38);
  --glow:rgba(255,189,118,.14);--mark-bg:rgba(255,189,118,.24);--mark-fg:#ffe5c4;
  --display:"Red Hat Display","Bricolage Grotesque",sans-serif;
  --sans:"Red Hat Text","Cantarell",sans-serif;
  --mono:"Red Hat Mono","JetBrains Mono",monospace;
  color-scheme:dark;
}
html.light{
  --paper:#fbfcff;--paper-top:#ffffff;--bg:#fbfcff;
  --surface:#f2f6fc;--surface-2:#e9f0f9;
  --code:#fff5e5;--pre-bg:#f2f6fc;
  --fg:#35435f;--fg-strong:#13203a;--muted:#52617d;--faint:#7a88a2;
  --link:#9a5a0d;--accent:#a15f0a;--accent-soft:rgba(161,95,10,.07);--accent-2:#0f766e;
  --border:#dbe3ee;--border-soft:#e8eef6;
  --th-bg:#eef3fb;--card-bg:#f5f8fd;
  --glow:rgba(161,95,10,.07);--mark-bg:#f7e2b9;--mark-fg:#402c07;
  color-scheme:light;
}
*{box-sizing:border-box}
html,body{margin:0}
html{
  min-height:100%;
  background:
    radial-gradient(520px 360px at calc(100% - 90px) 40px,var(--glow),transparent 68%),
    linear-gradient(180deg,var(--paper-top) 0%,var(--paper) 240px);
}
body{
  background:transparent;color:var(--fg);
  font:14.8px/1.68 var(--sans);max-width:930px;margin:0 auto;min-height:100vh;
  padding:48px 56px 64px;
  overflow-wrap:break-word;-webkit-font-smoothing:antialiased;
}
::selection{background:var(--mark-bg);color:var(--mark-fg)}
h1,h2,h3,h4,h5,h6{
  font-family:var(--display);line-height:1.22;margin:1.65em 0 .6em;
  font-weight:650;letter-spacing:-.025em;color:var(--fg-strong);
}
h1{
  font-size:clamp(32px,4.2vw,46px);line-height:1.06;letter-spacing:-.032em;
  margin-top:0;max-width:20ch;
}
h2{font-size:24px;line-height:1.3;letter-spacing:-.018em;margin-top:2em}
h3{font-size:17px;letter-spacing:-.01em}
h4{font-size:15px}
p{margin:.85em 0}
a{color:var(--link);text-decoration:underline;text-underline-offset:3px;text-decoration-thickness:.06em}
a:hover{color:var(--fg-strong);text-decoration-color:var(--accent)}
strong{font-weight:650;color:var(--fg-strong)}
code{
  font-family:var(--mono);font-size:.86em;background:var(--code);
  border:1px solid var(--border);padding:1px 6px;border-radius:5px;color:var(--accent);
}
pre{
  background:var(--pre-bg);border:1px solid var(--border);border-radius:14px;
  padding:16px 18px;overflow:auto;line-height:1.6;margin:1.25em 0;
}
pre code{background:none;border:0;padding:0;font-size:.85em;color:var(--fg);}
blockquote{
  margin:1.35em 0;padding:13px 17px;border-left:3px solid var(--accent);
  border-radius:0 14px 14px 0;background:var(--accent-soft);color:var(--fg);
}
blockquote p{margin:.35em 0}
blockquote strong{color:var(--accent)}
.tw{
  overflow-x:auto;margin:1.4em 0;border:1px solid var(--border);border-radius:16px;
  background:var(--surface);-webkit-overflow-scrolling:touch;
}
table{border-collapse:collapse;width:100%;min-width:560px;font-size:.92em;line-height:1.5}
th,td{padding:11px 13px;text-align:left;vertical-align:top}
th{
  background:var(--th-bg);color:var(--fg-strong);font-weight:600;
  font-size:11.8px;line-height:1.35;border-bottom:1px solid var(--border);
}
td{border-top:1px solid var(--border-soft);color:var(--fg)}
tbody tr:first-child td{border-top:0}
table.tight-first th:first-child,table.tight-first td:first-child{
  width:1%;white-space:nowrap;font-variant-numeric:tabular-nums;
}
tbody tr:hover{background:var(--surface-2)}
img{
  max-width:100%;height:auto;border-radius:14px;border:1px solid var(--border);
  margin:1.25em 0;display:block;box-shadow:0 26px 60px -38px rgba(0,0,0,.7);
}
hr{border:0;border-top:1px solid var(--border-soft);margin:2em 0}
ul,ol{padding-left:1.5em;margin:.8em 0}
li{margin:.32em 0}
li::marker{color:var(--accent)}
mark{background:var(--mark-bg);color:var(--mark-fg);border-radius:3px;padding:0 2px}
@media (max-width:700px){
  body{padding:28px 20px 48px;font-size:14.5px}
  h1{font-size:28px;line-height:1.1}
  h2{font-size:20px}
  .tw{border:0;background:transparent;overflow:visible;border-radius:0}
  table{display:block;min-width:0;width:100%;font-size:.95em}
  table thead{display:none}
  table tbody{display:flex;flex-direction:column;gap:10px}
  table tr{display:block;background:var(--card-bg);border:1px solid var(--border);border-radius:12px;padding:8px 12px}
  table td{
    display:grid;grid-template-columns:36% minmax(0,1fr);gap:10px;align-items:start;
    padding:6px 0;border:0;border-top:1px solid var(--border-soft);
  }
  table td:first-child{border-top:0}
  table td::before{
    content:attr(data-label);color:var(--muted);
    font:650 11.5px/1.6 var(--sans);
  }
  table td:empty{display:none}
  table.tight-first th:first-child,table.tight-first td:first-child{width:auto;white-space:normal;font-variant-numeric:normal}
}
</style></head><body>${body}</body></html>`;
}
