import { watch, type FSWatcher } from "node:fs";
import { sep } from "node:path";
import { IGNORE } from "./files";

// fs.watch → debounced SSE broadcast
export function startReload(root: string) {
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
      watcher = watch(root, { recursive: true }, (_ev, file) => onChange(file));
      watcher.on("error", (e) => { console.error("watch error, re-arming:", e); watcher?.close(); setTimeout(arm, 1000); });
    } catch (e) { console.error("watch failed, retrying:", e); setTimeout(arm, 5000); }
  }
  arm();

  // keep-alive so proxies / browsers don't drop the stream
  setInterval(() => { for (const c of clients) { try { c.enqueue(enc.encode(": ping\n\n")); } catch { clients.delete(c); } } }, 25000);

  return { clients, enc };
}
