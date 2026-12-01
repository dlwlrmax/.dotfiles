# .dotfiles

Personal dotfiles for Arch Linux with Hyprland (Wayland). Managed with GNU Stow.

## Structure

| Directory | Tool |
|---|---|
| `fish/` | Shell (fisher, tide prompt, fzf.fish) |
| `hypr/` | Hyprland compositor, window rules, keybinds |
| `waybar/` | Status bar (catppuccin theme, media, weather) |
| `rofi/` | App launcher (catppuccin themes) |
| `swaync/` | Notification center |
| `dunst/` | Notification daemon (fallback) |
| `kitty/` | Terminal emulator (primary) |
| `ghostty/` | Terminal emulator |
| `alacritty/` | Terminal emulator |
| `wezterm/` | Terminal emulator |
| `tmux/` | Terminal multiplexer |
| `zellij/` | Terminal multiplexer |
| `nvim/` | Neovim (LazyVim-based) |
| `mpv/` | Media player (anime upscaling shaders) |
| `yazi/` | Terminal file manager |
| `gitui/` | Git TUI |
| `fzf-git/` | fzf git integration |
| `fcitx5/` | Input method (ibus-compat) |
| `wireplumber/` | Audio session manager |
| `gtk-3.0/`, `gtk-4.0/` | GTK theming |
| `qt6ct/` | Qt6 theming |
| `xdg-desktop-portal/` | Portal config for Hyprland |
| `docker-config/` | Docker Compose dev stack (nginx, php) |
| `traefik/` | Reverse proxy |
| `portainer/` | Docker management UI |
| `systemd/` | User services (fan control) |
| `scripts/` | Utility scripts |
| `fonts/` | Fontconfig |
| `wallpapers/` | Wallpaper collection |
| `mako/` | Notification daemon (legacy) |
| `stremio/` | Stremio mpv config |
| `laravel-config/` | Laravel dev settings |
| `rust-utils/` | Rust CLI tools |

## Dependencies

```bash
# Base
sudo pacman -S stow git base-devel cmake curl jq

# AUR helper
sudo pacman -S --needed git base-devel
git clone https://aur.archlinux.org/paru.git /tmp/paru
cd /tmp/paru && makepkg -si

# Hyprland + ecosystem
paru -S hyprland swaybg waybar swaync qt6-wayland \
  xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
  grim slurp wl-clipboard nwg-look nwg-displays dunst

# Terminal
paru -S kitty ghostty alacritty wezterm tmux zellij fish
# fisher is not installed via pacman here; bootstrap.sh sets it up
# (or follow the Fish Shell section below).

# Shell tools
paru -S fzf fd ripgrep bat eza zoxide btop fastfetch

# Neovim
paru -S neovim

# Media / files
paru -S mpv mpv-mpris yazi gitui lazygit

# Dev
paru -S go php nodejs docker docker-compose traefik

# Input / audio
paru -S fcitx5 fcitx5-gtk fcitx5-qt fcitx5-bamboo wireplumber

# Theming
paru -S gtk3 gtk4 qt6ct
```

## Installation

```bash
git clone https://github.com/kienct/.dotfiles ~/.dotfiles
cd ~/.dotfiles
```

### Bootstrap

```bash
./bootstrap.sh --all
```

Installs the Dependencies block above in two layers — `--essential` (base, fish,
editor, core CLI) and `--optional` (desktop, media, dev, theming) — with AUR
names `sesh-bin`, `webtorrent-cli`, and `stremio`. It also stows the configs and
sets up fisher with the plugins listed below.
Run `./bootstrap.sh --help` for profiles (`--essential`, `--optional`, `--all`)
and flags (`--dry-run`, `-y`, `--no-stow`, `--no-fisher`).

Note: the root `install.sh` is a separate third-party OpenCode component
installer, unrelated to this bootstrap script.

### Manual stow

```bash
# Stow configs (use only what you need)
stow -t ~ fish hypr rofi swaync mako            # core desktop (waybar -> quickshell)
stow -t ~ quickshell mpv stremio                # live shell + media
stow -t ~ opencode obscura wireplumber xdg-desktop-portal # CLI + audio/portal
stow -t ~ ghostty tmux nvim gitui lazygit yazi   # terminal + dev (kitty unused)
stow -t ~ gtk-3.0 gtk-4.0 qt6ct                # theming
stow -t ~ portainer                             # containers
# docker-config is not stowed (it would create ~/base);
# run it via the docker-setup alias instead.
```

hypr's per-machine lua modules (`lua/monitors.lua`, `lua/workspaces.lua`,
`lua/local.lua`) are gitignored. Bootstrap seeds any missing one from its
committed `lua/*.lua.example`; after a manual stow, do it by hand:

```bash
cd ~/.dotfiles/hypr/.config/hypr/lua
for f in monitors workspaces local; do cp -n "$f.lua.example" "$f.lua"; done
```

For configs that target paths outside `~/.config`, use explicit target:

```bash
stow -t /etc/traefik traefik
```

## Fish Shell

```bash
# Install fisher plugin manager
curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher install jorgebucaran/fisher

# Plugins used (auto-installed via fish config)
fisher install patrickf1/fzf.fish
fisher install ilancosman/tide@v6
fisher install jorgebucaran/autopair.fish
fisher install meaningful-ooo/sponge
fisher install franciscolourenco/done
fisher install nickeb96/puffer-fish
```

## Tmux

```bash
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
# Inside tmux: prefix + I to install plugins
```

Plugins: tmux-sensible, tmux-fzf, tmux-fingers, tmux-pain-control, tmux-yank, tmux-prefix-highlight, tmux-nerd-font-window-name, tmux.nvim, tmux-autoreload.

## Neovim

Uses [LazyVim](https://www.lazyvim.org/). Custom plugins and keymaps in `nvim/.config/nvim/lua/`.

First launch runs LazyVim bootstrap automatically.

## Docker

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
# Re-login for group to take effect

# Start dev stack
cd ~/.dotfiles/docker-config/base
docker compose up -d
```

## License

MIT
