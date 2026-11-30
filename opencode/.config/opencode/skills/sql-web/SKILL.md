---
name: sql-web
description: Connect to the web-hosting MySQL server (db-web, 192.168.3.213:3308) which holds one database per website domain. READ ONLY, no exceptions. Use when inspecting live website data (posts, users, leads, logs) outside the ERP servers.
---

# Web DB Connect (db-web)

## Overview

MySQL only. Same host as ERP, different port. One database per website domain — no shared `erp_*` schema.

- Web host: `db-web` / `192.168.3.213:3308`
- User: `ba` (granted `SELECT, INSERT, UPDATE, DELETE ON *.*`, but app policy = **READ ONLY**)
- Charset: `utf8mb4`

Rule: **read only, no exceptions.** Never `INSERT/UPDATE/DELETE/ALTER/CREATE/DROP/TRUNCATE`, even with user approval, even though the grant allows it. Offer a read-only alternative instead.

Distinct from the ERP servers in `sql-langmaster`: `3306` = local dev, `3307` = ERP prod (`erp_*` DBs), `3308` = **this** web server.

## Env Resolution

1. Central source of truth: `~/.dotfiles/.env` → `WEB_DB_*` (real password there only).
   ```bash
   WEB_DB_CONNECTION=mysql
   WEB_DB_HOST=192.168.3.213
   WEB_DB_PORT=3308
   WEB_DB_DATABASE=laravel12.langmaster.edu.vn   # sample; per-site, never shared
   WEB_DB_USERNAME=ba
   WEB_DB_PASSWORD=                              # only in ~/.dotfiles/.env, never in repo
   ```
2. Laravel projects may also map it as a named connection:
   ```bash
   # project .env (.env.example tracked with empty password)
   DB_HOST_WEB_PROD=192.168.3.213
   DB_PORT_WEB_PROD=3308
   DB_DATABASE_WEB_PROD=laravel12.langmaster.edu.vn
   DB_USERNAME_WEB_PROD=ba
   DB_PASSWORD_WEB_PROD=
   ```
   ```php
   // config/database.php
   'web_prod' => [
       'driver' => 'mysql',
       'host' => env('DB_HOST_WEB_PROD'),
       'port' => env('DB_PORT_WEB_PROD'),
       'database' => env('DB_DATABASE_WEB_PROD'),
       'username' => env('DB_USERNAME_WEB_PROD'),
       'password' => env('DB_PASSWORD_WEB_PROD'),
       'charset' => 'utf8mb4',
   ],
   ```
   Then `DB::connection('web_prod')->table('posts')->count()`.
3. Rules:
   - One connection per task. Announce `HOST/DB/ENV` before exec.
   - Mask secrets: `USER:***@HOST:PORT/DB`. Never print full PASS, never commit.
   - Project `./.env` DB_* usually points at the **local dev copy** (port 3306). For live data use this skill's wrapper / `web_prod`, not the default connection.

## Database Inventory

`SHOW DATABASES;` — one DB per site, plus logs/backups. Naming traps:

| Database | Meaning |
|---|---|
| `laravel12.langmaster.edu.vn` | **live** langmaster.edu.vn (Laravel 12) |
| `langmaster.edu.vn.bk` | old/backup copy, stale — do not report as current |
| `langgo.edu.vn`, `langgo.edu.vn.zf2` | langgo site (+ zf2 legacy) |
| `hbr.edu.vn`, `hbr.edu.vn.zf2`, `hbrholdings.vn` | HBR sites |
| `binggo.edu.vn`, `cafemom.vn`, `edumart.com.vn`, `salesfirst.vn` | other brands |
| `careers.*`, `fb-ads-api.*`, `schedule-tasks.*`, `link.*` | per-site subdomains |
| `zz_bak_*`, `*_bk`, `*.zf2` | backups / legacy — check freshness first |

Before reporting data: prove which DB is live (`SELECT MAX(updated_at)`, `migrations` batch, row counts) instead of trusting the name.

Unknown database name → `SHOW DATABASES LIKE '%<domain>%';` then compare table counts + `MAX(updated_at)`.

## Workflow

### Step 1: Wrapper (once per machine)

```bash
printf '#!/bin/bash\nif printf "%%s" "$*" | grep -Eiq "\\b(insert|update|delete|replace|alter|create|drop|truncate|grant|revoke|load|outfile|dumpfile)\\b"; then echo "REFUSED: web DB is read-only (SELECT/SHOW/DESC/EXPLAIN only)" >&2; exit 1; fi\nset -a; source ~/.dotfiles/.env; set +a\nexec env MYSQL_PWD="$WEB_DB_PASSWORD" mysql --default-character-set=utf8mb4 --table -h "$WEB_DB_HOST" -P "$WEB_DB_PORT" -u "$WEB_DB_USERNAME" "$@"\n' > ~/.local/bin/mysql-web
chmod 700 ~/.local/bin/mysql-web
```

Usage:

```bash
mysql-web -e "SHOW DATABASES;"
mysql-web "laravel12.langmaster.edu.vn" -e "SHOW TABLES;"
mysql-web "laravel12.langmaster.edu.vn" -e "SELECT id, title, updated_at FROM posts ORDER BY updated_at DESC LIMIT 20;"
# wide rows: end with \G instead of ;
mysql-web "laravel12.langmaster.edu.vn" -e "SELECT * FROM posts LIMIT 1\G"
```

Guard is argv-based (best-effort). Never pipe stdin or redirect files into `mysql-web`.

### Step 2: Read

- Always `LIMIT` (default 20). No unbounded `SELECT *` — these are live production sites.
- Prefer explicit columns on wide tables (`posts` has long text + meta columns).
- Useful inspection queries:
  ```sql
  SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE();
  SELECT table_name, table_rows FROM information_schema.tables
   WHERE table_schema = DATABASE() ORDER BY table_rows DESC LIMIT 20;
  SHOW CREATE TABLE posts\G
  ```

### Step 3: Writes — forbidden

Refuse all DML/DDL on this server. If a fix is needed: change the site's own code/repo, or hand the user a SQL statement to run themselves. Never run it here.

Note: the `mysql` MCP `read_query` tool uses the project's default connection (local dev copy), not this server. Use `mysql-web` or `web_prod` for live data.

### Step 4: Copy web → local (read from prod, write local only)

1. Compare schema: `SHOW TABLES` on web vs local copy (port 3306). Something the local `dev` user cannot CREATE (DROP/CREATE denied) must come from migrations or an admin.
2. Size check on web: `SELECT COUNT(*)` before dumping.
3. Dump data-only from web (dump is a read):
   ```bash
   set -a; source ~/.dotfiles/.env; set +a
   MYSQL_PWD="$WEB_DB_PASSWORD" mysqldump --default-character-set=utf8mb4 \
     -h "$WEB_DB_HOST" -P "$WEB_DB_PORT" -u "$WEB_DB_USERNAME" \
     --single-transaction --skip-lock-tables --no-tablespaces \
     --no-create-info --skip-triggers --skip-routines --skip-events \
     "laravel12.langmaster.edu.vn" posts > /tmp/opencode/web-posts.sql
   ```
4. Load local: `mysql-local "laravel12.langmaster.edu.vn" -e "DELETE FROM posts;"` then `SOURCE /tmp/opencode/web-posts.sql` (verify scope + row count first).
5. Verify `COUNT(*)` both sides, then `shred -u` the dump.

### Step 5: Verify + Close

- Report: env (`db-web:3308`), DB, rows returned, query used.
- Never reverse direction (local → web). That is a prod write — forbidden.

## Checklist

- [ ] Vars from `WEB_DB_*` (central) or `DB_*_WEB_PROD` (project)?
- [ ] `HOST/DB/ENV` announced (`db-web:3308`)?
- [ ] Correct live DB (not `.bk` / `.zf2` / `zz_bak_*`)?
- [ ] `LIMIT` present?
- [ ] Read-only query only, no write attempted?
- [ ] Secrets masked?

## Troubleshooting

- `2003 (111)` / timeout: VPN/network to `192.168.3.213`; verify `3308` open (`timeout 5 bash -c 'cat < /dev/null > /dev/tcp/192.168.3.213/3308' && echo open`).
- `1049 Unknown database`: DB name = exact domain string, dots included; quote it in shell (`"laravel12.langmaster.edu.vn"`).
- `1045 Access denied`: wrong `WEB_DB_*` password (differs from `PROD_DB_*`? they may be equal now but resolve from `WEB_DB_*` only).
- `@@port` reports `3306` — that is the server's internal port; external is `3308`. Not an error.
- Mojibake `?`/`Ã`: client charset. Wrapper already sets `--default-character-set=utf8mb4`; add it to raw `mysql` calls too.
- Wrong data / empty tables: you are on a `.bk`/`.zf2`/`zz_bak_*` copy — re-check freshness before reporting.
- PHP `SQLSTATE[HY000] [2002]`: check `php artisan config:clear` after editing `.env` (cached config keeps old values).
