#!/usr/bin/env bun
// docs-viewer: browse spec / flow / guide HTML files with live reload.
// Usage: bun server.ts [root=~/Documents] [--port 4321]
// Under lerd (host-proxy site, see .lerd.yaml) HOST/PORT are injected.
import { existsSync, realpathSync } from "node:fs";
import { join, resolve, extname } from "node:path";
import { homedir, networkInterfaces } from "node:os";
import { scan, safePath } from "./lib/files";
import { mdPage } from "./lib/markdown";
import { searchContent } from "./lib/search";
import { startReload } from "./lib/reload";

const args = process.argv.slice(2);
const portIdx = args.indexOf("--port");
const PORT = Number(portIdx >= 0 ? args[portIdx + 1] : process.env.PORT ?? process.env.DOCS_PORT ?? 4321);
const positional = args.filter((a, i) => !a.startsWith("--") && args[i - 1] !== "--port");
const ROOT = resolve(positional[0] ?? process.env.DOCS_ROOT ?? join(homedir(), "Documents"));

if (!existsSync(ROOT)) { console.error(`docs-viewer: root not found: ${ROOT}`); process.exit(1); }
const ROOT_REAL = realpathSync(ROOT);
// Host header allowlist: blocks DNS rebinding to 127.0.0.1:PORT.
const HOSTS = new Set(["localhost", "127.0.0.1", "[::1]", ...(process.env.DOCS_HOSTS ?? "docs.test").split(",")]);

const CLIENT_DIR = join(import.meta.dir, "client");
const ASSETS: Record<string, string> = {
  "/app.css": "text/css; charset=utf-8",
  "/app.js": "text/javascript; charset=utf-8",
  "/favicon.svg": "image/svg+xml",
  "/favicon.ico": "image/x-icon",
};

function clientFile(name: string, type: string) {
  return new Response(Bun.file(join(CLIENT_DIR, name)), { headers: { "content-type": type, "cache-control": "no-store" } });
}

function isLocal(ip?: string): boolean {
  if (!ip) return false;
  ip = ip.replace(/^::ffff:/, "");
  if (ip === "::1" || ip.startsWith("127.")) return true;
  return Object.values(networkInterfaces()).some((l) => l?.some((a) => a.address === ip));
}

const hub = startReload(ROOT);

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
    if (url.pathname === "/") return clientFile("index.html", "text/html; charset=utf-8");
    const asset = ASSETS[url.pathname];
    if (asset) return clientFile(url.pathname.slice(1), asset);
    if (url.pathname === "/api/files") return Response.json({ root: ROOT, files: scan(ROOT).sort((a, b) => a.path.localeCompare(b.path)) });
    if (url.pathname === "/api/search") {
      const q = (url.searchParams.get("q") ?? "").trim();
      if (q.length < 2) return Response.json({ results: [] });
      return Response.json({ results: await searchContent(ROOT, q) });
    }
    if (url.pathname === "/api/events") {
      let ctrl: ReadableStreamDefaultController;
      const stream = new ReadableStream({
        start(c) { ctrl = c; hub.clients.add(c); c.enqueue(hub.enc.encode(": hi\n\n")); },
        cancel() { hub.clients.delete(ctrl); },
      });
      return new Response(stream, { headers: { "content-type": "text/event-stream", "cache-control": "no-cache", "x-accel-buffering": "no" } });
    }
    if (url.pathname.startsWith("/f/")) {
      const full = safePath(ROOT, ROOT_REAL, url.pathname.slice(3));
      if (!full) return new Response("forbidden", { status: 403 });
      const file = Bun.file(full);
      if (!(await file.exists())) return new Response("not found", { status: 404 });
      const ext = extname(full).toLowerCase();
      if (ext === ".md" && url.searchParams.get("raw") !== "1") {
        const md = await file.text();
        const theme = url.searchParams.get("theme") === "light" ? "light" : "dark";
        return new Response(mdPage(md, full, theme), { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
      }
      const headers: Record<string, string> = { "cache-control": "no-store" };
      if (ext === ".md" || ext === ".txt") headers["content-type"] = "text/plain; charset=utf-8";
      return new Response(file, { headers });
    }
    return new Response("not found", { status: 404 });
  },
});

console.log(`docs-viewer: http://${process.env.HOST ?? "127.0.0.1"}:${PORT}  (root: ${ROOT})`);
