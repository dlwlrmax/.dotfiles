# .dotfiles

Arch Linux config for Hyprland (Wayland) with a Quickshell desktop shell.
Directories follow GNU Stow package layout: files mirror `$HOME`.

## Layout

Stowed by `bootstrap.sh`:

| Package | Contents |
|---|---|
| `hypr/` | Hyprland 0.55 Lua config, keybinds, rules, autostart, `hypridle`, `hyprlock`, `hyprpaper`, helper scripts |
| `quickshell/` | QML shell: bar, panels, notifications, OSD, sync/backup engine |
| `fish/` | Fish config, aliases/functions, fisher plugin list |
| `ghostty/` | Ghostty config (default `$TERMINAL`) |
| `tmux/` | tmux config plus `sesh-fzf` and `tmux-clip` helper bins |
| `nvim/` | Neovim config (LazyVim; plugin specs in `lua/plugins/`) |
| `gitui/`, `lazygit/`, `yazi/` | Git and file-manager TUIs |
| `opencode/` | OpenCode config, agents, commands, selected skills, MCP template |
| `herdr/` | Herdr config (`install.sh` reinstalls its plugins) |
| `obscura/` | systemd user unit for Obscura headless browser CDP on `127.0.0.1:9222` |
| `wireplumber/` | PipeWire/WirePlumber audio session config |
| `xdg-desktop-portal/` | Portal selection (Hyprland + GTK) |
| `rofi/` | Rofi config and launcher fallback (`SUPER+SHIFT+D`) |
| `swaync/`, `mako/` | Alternative notification configs; Quickshell owns notifications |
| `mpv/` | mpv config, scripts, Anime4K shaders, `mimeapps.list` |
| `stremio/` | Stremio `mpv-portable` scripts and shaders |
| `gtk-3.0/`, `gtk-4.0/`, `qt6ct/` | GTK and Qt theming |
| `portainer/` | Portainer Compose file |
| `traefik/` | Traefik Compose/cert scripts; stowed to `/etc/traefik` only with `--all` |

In the repo but not stowed automatically:

| Path | Contents |
|---|---|
| `waybar/` | Legacy Waybar config and weather/update scripts (replaced by Quickshell) |
| `walker/` | Walker launcher config; autostarted as a GApplication service |
| `waypaper/` | Wallpaper picker config (hyprpaper backend, uses `~/.dotfiles/wallpapers`) |
| `fcitx5/` | Fcitx5 + Bamboo (Telex) input method config |
| `zsh/` | Zsh/Oh My Zsh/Powerlevel10k config and `install.sh` |
| `kitty/`, `alacritty/`, `wezterm/` | Alternate terminal configs |
| `zellij/` | Alternate multiplexer config, layouts, scripts |
| `dunst/` | Dunst notification config |
| `fonts/` | Bundled font archive |
| `wallpapers/` | Wallpaper images |
| `rust-utils/` | Rust tools: `sys-stats`, `net-stats`, `net-panel`, `stremio-mpris-bridge` |
| `scripts/` | Utility scripts (commit messages, linters, browser reload, updates, fan control, `check-packages`) |
| `systemd/` | `fancontrol-curve.service`; installed by `scripts/install-fancontrol-curve.sh` |
| `docker-config/` | PHP/nginx Compose template and `base/setup-docker.sh` (not stowed: would create `~/base`) |
| `laravel-config/` | PHPCS and Pint configs |
| `cht.sh/`, `fzf-git/` | cheat.sh and fzf-git helper scripts |
| `docs/` | Quickshell module specs and plans |
| `docs-viewer/` | Bun/lerd app to browse docs with live reload |
| `prompts/` | Agent prompts and setup notes |
| `install.sh` | Third-party OpenAgentsControl installer; unrelated to `bootstrap.sh` |

## Install

Requirements: Arch Linux, GNU Stow, sudo. AUR packages need `paru` or `yay`.

```bash
git clone git@github.com:dlwlrmax/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap.sh --all
./quickshell/install.sh
```

`bootstrap.sh` profiles: `--essential` (default), `--optional`, `--all`.
Flags: `--dry-run`, `-y`, `--no-stow`, `--no-fisher`.

What it does:

- Installs the package lists defined in `bootstrap.sh`; skips already-installed
  packages and skips AUR packages when no AUR helper exists.
- Stows the packages above with `--ignore='install\.sh'`; existing conflicts
  are reported and left untouched.
- Seeds missing, gitignored `hypr/.config/hypr/lua/{monitors,workspaces,local}.lua`
  from their `.lua.example` files.
- Installs the repo's `post-merge` git hook (syncs selected configs after pull).
- Installs fisher and its `FISHER_PLUGINS` (fzf.fish, tide, autopair, sponge).
- Stows `traefik` into `/etc/traefik` only under `--all`, when that directory exists.

`quickshell/install.sh` installs packages from
`quickshell/.config/quickshell/deps/deps.list` (including `quickshell-git`) and
builds `sys-stats`, `net-stats`, and `net-panel` into `~/.cargo/bin`.

Optional after stowing:

```bash
./herdr/install.sh   # reinstall herdr plugins
./zsh/install.sh     # only if using zsh instead of fish
```

### Manual stow

```bash
stow --ignore='install\.sh' -t ~ fish hypr rofi swaync mako
stow --ignore='install\.sh' -t ~ quickshell mpv stremio
stow --ignore='install\.sh' -t ~ opencode obscura wireplumber xdg-desktop-portal
stow --ignore='install\.sh' -t ~ herdr
stow --ignore='install\.sh' -t ~ ghostty tmux nvim gitui lazygit yazi
stow --ignore='install\.sh' -t ~ gtk-3.0 gtk-4.0 qt6ct
stow --ignore='install\.sh' -t ~ portainer

sudo stow --ignore='install\.sh' -t /etc/traefik traefik

cd ~/.dotfiles/hypr/.config/hypr/lua
for f in monitors workspaces local; do cp -n "$f.lua.example" "$f.lua"; done
```

## Quickshell

Hyprland autostart runs `qs -d` alongside `hyprpaper`, `waypaper --restore`,
`walker --gapplication-service`, `hypridle`, and `wl-paste --watch cliphist store`.

Entry point: `~/.config/quickshell/shell.qml`. The bar supports drag-reordering
widgets; Settings exposes visibility/order, dependency checks, sync, and backup.
Quickshell exports `org.freedesktop.Notifications`.

`~/.config/quickshell/scripts/sync-configs.sh apply|collect` syncs the groups in
`deps/sync.list`. `apply` pulls with `--ff-only`, backs up conflicting files under
`~/.cache/dotfiles-stow-backup/`, protects machine-local
`~/.config/opencode/{opencode.jsonc,cli.json}`, and restows; `collect` copies
live files back and commits without pushing.

`scripts/check-deps.sh` and `scripts/check-configs.sh` back the health panel.

## tmux

`tmux.conf` clones tpm on first run and installs its plugins: tmux-sensible,
catppuccin/tmux, tmux-yank, tmux-pain-control, tmux-fzf, tmux-nerd-font-window-name,
tmux-fingers, tmux.nvim, tmux-autoreload. Prefix is `C-a`; session picker is
`prefix + C-s` or `prefix + w` via `~/.local/bin/sesh-fzf`.

## Neovim

LazyVim bootstrap runs on first launch. Custom plugins, keymaps, and options live
in `nvim/.config/nvim/lua/`. Keymap notes: `keymaps.md`.

## Docker

`docker-config/base/setup-docker.sh <hostname> <port>` copies the PHP/nginx stack
into the current directory, renames services, rewrites host/port/nginx/Traefik
labels, and generates a mkcert certificate under `traefik/`. Fish alias:
`docker-setup`. The Compose file uses external network `traefik_net`.
