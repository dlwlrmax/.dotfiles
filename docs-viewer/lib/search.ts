import { extname, join } from "node:path";
import { scan, TEXT_SEARCH } from "./files";

export type SearchResult = { path: string; hits: string[] };

function snippet(text, idx, qLen) {
  let start = Math.max(0, idx - 55);
  if (start > 0) {
    const sp = text.indexOf(" ", start);
    if (sp >= 0 && sp < idx) start = sp + 1;
  }
  let end = Math.min(text.length, idx + qLen + 85);
  if (end < text.length) {
    const sp = text.lastIndexOf(" ", end);
    if (sp > idx + qLen) end = sp;
  }
  return (start > 0 ? "… " : "") + text.slice(start, end).trim() + (end < text.length ? " …" : "");
}

export async function searchContent(root: string, q: string): Promise<SearchResult[]> {
  const lq = q.toLowerCase();
  const results: SearchResult[] = [];
  for (const f of scan(root)) {
    const ext = extname(f.path).toLowerCase();
    if (!TEXT_SEARCH.has(ext) || f.size > 2_000_000) continue;
    let text: string;
    try { text = await Bun.file(join(root, f.path)).text(); } catch { continue; }
    if (ext === ".html" || ext === ".htm")
      text = text.replace(/<script[\s\S]*?<\/script>/gi, " ").replace(/<style[\s\S]*?<\/style>/gi, " ").replace(/<[^>]*>/g, " ");
    text = text.replace(/\s+/g, " ");
    const low = text.toLowerCase();
    let idx = low.indexOf(lq);
    if (idx < 0) continue;
    const hits: string[] = [];
    while (idx >= 0 && hits.length < 3) {
      hits.push(snippet(text, idx, lq.length));
      idx = low.indexOf(lq, idx + lq.length);
    }
    results.push({ path: f.path, hits });
    if (results.length >= 30) break;
  }
  return results;
}
