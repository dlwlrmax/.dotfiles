import { lstatSync, readdirSync, realpathSync } from "node:fs";
import { join, resolve, relative, extname, sep } from "node:path";

export const VIEWABLE = new Set([".html", ".htm", ".md", ".pdf", ".png", ".jpg", ".jpeg", ".gif", ".svg", ".webp", ".txt"]);
export const IMAGE = new Set([".png", ".jpg", ".jpeg", ".gif", ".svg", ".webp"]);
export const TEXT_SEARCH = new Set([".html", ".htm", ".md", ".txt"]);
export const IGNORE = /(^|\/)(\.|node_modules)/;

export type Entry = { path: string; mtime: number; size: number };

export function scan(root: string, dir = root, out: Entry[] = []): Entry[] {
  let names: string[];
  try { names = readdirSync(dir); } catch { return out; }
  for (const name of names) {
    if (name.startsWith(".") || name === "node_modules") continue;
    const full = join(dir, name);
    let st;
    try { st = lstatSync(full); } catch { continue; }
    if (st.isSymbolicLink()) continue; // never follow links out of root (or into loops)
    if (st.isDirectory()) scan(root, full, out);
    else if (VIEWABLE.has(extname(name).toLowerCase()))
      out.push({ path: relative(root, full).split(sep).join("/"), mtime: st.mtimeMs, size: st.size });
  }
  return out;
}

export function safePath(root: string, rootReal: string, p: string): string | null {
  let rel: string;
  try { rel = decodeURIComponent(p); } catch { return null; }
  if (rel.split("/").some((seg) => seg.startsWith(".") || seg === "node_modules")) return null;
  const full = resolve(root, rel);
  if (!full.startsWith(root + sep)) return null;
  let real: string;
  try { real = realpathSync(full); } catch { return full; } // missing → 404 later
  return real.startsWith(rootReal + sep) ? real : null;
}
