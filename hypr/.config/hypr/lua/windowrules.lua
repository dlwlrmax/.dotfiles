-- ──────────────────────────────────────────────
-- Workspace assignments
-- ──────────────────────────────────────────────
local vars = require("lua/variables")
local ok, local_cfg = pcall(require, "lua/local")
local overrides = ok and local_cfg or {}
local zen_ws = ok and local_cfg.zen_ws or 10
local ws = {
  { pat = "^(Chromium)$", id = 2 },
  { pat = "^(Lark|Ferdium|ferdium)$", id = 3 },
  { pat = "^(Code|code-oss)$", id = 4 },
  { pat = "tabularis", id = 5 }, -- DBeaver: see dbeaver-* rules below
  { pat = "^(OpenPencil)$", id = 5 },
  { pat = "^(Postman|yaak-app|bruno|vesktop)$", id = 6 },
  { pat = "^(Spotify)$", id = 7 },
  { pat = "^(zen-beta|zen)$", id = zen_ws },
  { pat = "^(com.mitchellh.ghostty)$", id = overrides.terminal_ws or 10 },
}
for _, v in ipairs(ws) do
  hl.window_rule({ match = { class = v.pat }, workspace = v.id })
end
-- Per-machine app → workspace rules (gitignored lua/local.lua):
--   M.app_workspaces = { ["^class-regex$"] = workspace_id }
for pat, id in pairs(overrides.app_workspaces or {}) do
  hl.window_rule({ match = { class = pat }, workspace = id })
end
local pip_position = overrides.pip_position or "1358 644"
local pip_size = "543 306"

-- ──────────────────────────────────────────────
-- Float rules
-- ──────────────────────────────────────────────

-- Simple float-only apps
local float_apps = {
  "nemo",
  "org.qbittorrent.qBittorrent",
  "git-cola",
  "org.kde.audiotube",
  "org.gnome.Nautilus",
  "blueman-manager",
  "org.kde.kdeconnect.app",
  "swappy",
  "org.pulseaudio.pavucontrol",
  "org.quickshell",
  "waypaper",
  "org.kde.ark",
  "font-manager",
  "com.interversehq.qView",
  "qview",
}
hl.window_rule({
  match = { class = string.format("^(%s)$", table.concat(float_apps, "|")) },
  float = true,
})
hl.window_rule({ match = { class = "^(Dictionary)$" }, float = true, center = true, workspace = 2 })
hl.window_rule({ match = { title = "^(Library)$" }, float = true })
hl.window_rule({ match = { title = ".*(Tài khoản Google|Google Account|accounts\\.google\\.com).*" }, float = true })
hl.window_rule({ match = { title = ".*Tailscale.*" }, float = true })
-- Chrome home workspace. Default 1 everywhere; lua/local.lua chrome_workspace
-- overrides per machine (gitignored).
hl.window_rule({
  match = { class = "^(google-chrome)$" },
  workspace = overrides.chrome_workspace or 1,
})
-- title must be non-empty: Steam's dropdown menus / tooltips are untitled
-- xwayland windows (managed since Hyprland 0.57) that position themselves;
-- matching them here would yank them to screen center.
hl.window_rule({
  match = { class = "^(steam|net.lutris.Lutris)$", title = "negative:^(notificationtoasts.*|)$" },
  workspace = 4,
  center = true,
})
hl.window_rule({
  match = { class = "^(obsidian)$" },
  float = true,
  size = "(monitor_w*0.65) (monitor_h*0.75)",
  center = true,
  workspace = 2,
  focus_on_activate = true,
})
hl.window_rule({
  match = { class = "^([Tt]hunar|[Oo]rg.gnome.Nautilus|[Oo]rg.kde.dolphin)$" },
  float = true,
  size = "(monitor_w*0.65) (monitor_h*0.75)",
  center = true,
  workspace = 2,
})

-- Float + sizing
-- Removed: min_size "800 600" for ^(Chromium|Google-chrome|Navicat)$ — it applied
-- to popups as well, so small dialogs were forced up to 800x600. Popups now keep
-- the size the application asks for.
hl.window_rule({
  name = "mission-center",
  match = { class = "^(io.missioncenter.MissionCenter)$" },
  float = true,
  min_size = "800 70%",
})

-- Float + position/size
hl.window_rule({
  name = "nextcloud",
  match = { class = "com.nextcloud.desktopclient.nextcloud" },
  float = true,
  move = "monitor_w-500 35",
  size = "500 400",
})
hl.window_rule({
  name = "chat-gpt",
  match = { title = "(.*chat.openai.com.*)" },
  float = true,
  move = "20 70",
})
hl.window_rule({
  name = "file-manager",
  match = { class = "^(xdg-desktop-portal-gtk)$" },
  float = true,
  rounding = 18,
})

-- ──────────────────────────────────────────────
-- Picture-in-Picture (pinned float on second monitor)
-- ──────────────────────────────────────────────
local pip_monitor = overrides.pipMonitor or "0"
local main_monitor = overrides.mainMonitor or vars.mainMonitor

-- Shared PIP placement; `extra` adds per-app effects.
local function pip_rule(match, extra)
  local rule = {
    match = match,
    monitor = pip_monitor,
    -- Class rules (e.g. zen -> ws 10) win over `monitor` since Hyprland 0.57,
    -- so pin the PiP to a workspace that lives on the PiP monitor too.
    workspace = overrides.pipWorkspace,
    float = true,
    pin = true,
    move = pip_position,
    size = pip_size,
    no_blur = true,
  }
  for k, v in pairs(extra or {}) do
    rule[k] = v
  end
  hl.window_rule(rule)
end

if overrides.mpv_pip then
  pip_rule({ class = "^(mpv)$" }, { focus_on_activate = false })
elseif overrides.mpv_workspace then
  -- mpv opens on a fixed workspace instead of wherever focus happens to be.
  -- Workspace 1 is bound to the main monitor (lua/workspaces.lua), so this also
  -- decides which display playback lands on. Set to false to disable.
  hl.window_rule({
    name = "mpv-workspace",
    match = { class = "^(mpv)$" },
    workspace = overrides.mpv_workspace,
  })
end
pip_rule({ title = "(?i)picture.*picture" }, { dim_around = false, no_shadow = true })
if not overrides.stremio_normal then
  pip_rule({ class = "^(stremio-enhanced|com.stremio.Stremio)$" }, { dim_around = false })
end

-- Fullscreen border highlight
hl.window_rule({
  match = { fullscreen = true },
  border_color = "rgba(255, 19, 0, 0.8)",
})

hl.window_rule({
  match = { float = true },
  border_color = "rgba(102, 57, 173, 0.8)",
})

-- ──────────────────────────────────────────────
-- Chrome popups
-- ──────────────────────────────────────────────
hl.window_rule({ match = { title = "^(chromium-browser|Hình ảnh|Bitwarden)$" }, float = true })
-- Pinned always-on-top: restrict to real browser classes so page-controlled
-- document.title cannot pin an arbitrary window above everything.
hl.window_rule({
  match = {
    class = "^(google-chrome|Google-chrome|chromium|Chromium|chromium-browser|zen|zen-beta|firefox)$",
    title = "^(chromium-browser)$",
  },
  pin = true,
})
-- Removed: `match = { title = "^(Clipman)$" }, size = "100 20"` — it forced that
-- popup to 100x20 px. Popups size themselves now.

-- ──────────────────────────────────────────────
-- Terminal opacity
-- ──────────────────────────────────────────────
hl.window_rule({ match = { class = "^(org.wezfurlong.wezterm)$" }, opacity = 0.95 })
hl.window_rule({ match = { class = "^(com.mitchellh.ghostty|kitty|herdr-app)$" }, opacity = 0.90 })

-- ──────────────────────────────────────────────
-- Misc window rules
-- ──────────────────────────────────────────────
hl.window_rule({ match = { class = "^(fcitx)$" }, pseudo = true })
-- Matches helper/override-redirect windows that carry neither class nor title.
hl.window_rule({ match = { class = "^()$", title = "^()$" }, no_blur = true })

hl.window_rule({
  match = { xwayland = true, float = true, title = ".*[Dd]rag([^o].*|$)" },
  no_focus = true,
})

hl.window_rule({
  match = { class = "^(firefox|zen|zen-beta)$", title = "^(Save File)$" },
  float = true,
  center = true,
})

hl.window_rule({
  match = { class = "^(zen)$", title = "^(Little Zen)$" },
  float = true,
  center = true,
})

-- DBeaver (class "DBeaver"). Rule regexes are RE2 FullMatch — the whole
-- string must match — which is why an older `^DBeaver\\s` title split never
-- took effect ("DBeaver 26.2.2" needs the trailing `.*`).
-- Every DBeaver window goes to workspace 5 without switching there.
-- The startup splash is a plain Java window (class "java", title "Dbeaver")
-- that would otherwise tile on the current workspace for ~5s.
hl.window_rule({
  name = "dbeaver-splash",
  match = { class = "java", initial_title = "Dbeaver" },
  float = true,
  workspace = "5 silent",
})
hl.window_rule({
  name = "dbeaver-workspace",
  match = { class = "DBeaver" },
  workspace = "5 silent",
})
-- Main window: initial title "DBeaver <version>". Floats at a usable default
-- size (DBeaver asks for a tiny one); after the first close lua/floatsize.lua
-- restores wherever you last left it.
hl.window_rule({
  name = "dbeaver-main",
  match = { class = "DBeaver", initial_title = "DBeaver \\d.*" },
  float = true,
  size = "(monitor_w*0.75) (monitor_h*0.8)",
  center = true,
})
-- Dialogs only (not the main window): cap, dim behind, center. `float = true`
-- in match is a filter (already-floating windows).
hl.window_rule({
  name = "dbeaver-popups",
  match = { class = "DBeaver", float = true, initial_title = "negative:DBeaver \\d.*" },
  max_size = "1200 800",
  dim_around = true,
  center = true,
})

-- ──────────────────────────────────────────────
-- Gaming performance rules
-- ──────────────────────────────────────────────
local game_classes = "^(steam_app_.*)$"
-- Per-machine game screen (lua/local.lua gameMonitor). Workspace 1 is pinned
-- to the main monitor, so only force it when games stay on the main monitor;
-- otherwise they open on the game monitor's active workspace.
local game_monitor = overrides.gameMonitor or main_monitor
local game_ws = (game_monitor == main_monitor) and 1 or nil
hl.window_rule({ match = { content = "game", fullscreen = true }, confine_pointer = true })
hl.window_rule({
  match = { class = game_classes },
  workspace = game_ws,
  monitor = game_monitor,
  confine_pointer = true,
  immediate = true,
  fullscreen = true,
  center = true,
  no_blur = true,
  no_shadow = true,
  idle_inhibit = "fullscreen", -- controller-only play must not trigger lock/DPMS
})
-- Path of Exile. Declared AFTER the generic steam_app_* rule on purpose: rules
-- apply top-to-bottom, so this one has to win on fullscreen/centre/geometry.
-- Class depends on how it is launched (umu/Faugus: steam_app_default or
-- steam_app_faugus<id>; native: pathofexile.exe), so match the title.
-- Deliberately NOT Hyprland-fullscreen: the Awakened PoE Trade overlay is a
-- separate X11 window and a fullscreen game covers it. Borderless at monitor
-- size instead (in-game setting: Windowed Fullscreen). idle_inhibit switches to
-- "always" because "fullscreen" idle inhibit no longer fires for this window.
-- border_size 0 + rounding 0: with resize_on_border, a floating monitor-sized
-- window puts its resize-hover zones (border ring + curved-corner zone) at the
-- very edges of the screen, so focusing the game back with the mouse shows the
-- WM resize cursor instead of the in-game cursor. Zero border/rounding kills
-- every edge zone for this window (see InputManager::setCursorIconOnBorder).
hl.window_rule({
  match = { class = "^(steam_app_.*|pathofexile\\.exe)$", title = "^(" .. vars.poeGameTitle .. ")$" },
  float = true,
  monitor = game_monitor,
  workspace = game_ws,
  fullscreen = false,
  center = false,
  size = "monitor_w monitor_h",
  move = "0 0",
  border_size = 0,
  rounding = 0,
  confine_pointer = true,
  idle_inhibit = "always",
  no_anim = true, -- the guard below corrects geometry after map: land instantly
})
-- The game reconfigures its own window after mapping, and a window rule is
-- applied once, at map:
--   • it asks X11 for fullscreen (borderless-windowed mode), which covers the
--     overlay, and no rule can leave fullscreen;
--   • on launch it also resizes itself and re-homes to whatever workspace was
--     focused — the launch trace showed 2560x1440 on workspace 1 turning into
--     1080x810 on the terminal's workspace a few seconds later.
-- So re-assert the borderless geometry whenever the game window reports a
-- change. The checks are idempotent: once the window matches, nothing is
-- dispatched and the handler settles.
local function game_monitor_obj()
  for _, m in ipairs(hl.get_monitors() or {}) do
    if m.name == game_monitor then
      return m
    end
  end
  return hl.get_active_monitor()
end

local function keep_poe_borderless(w)
  if not vars.is_poe_game(w) then
    return
  end
  local mon = game_monitor_obj()
  if not mon then
    return
  end
  local sel = "address:" .. w.address
  if (w.fullscreen or 0) ~= 0 then
    hl.dispatch(hl.dsp.window.fullscreen_state({ window = sel, internal = 0, client = 0 }))
    w = hl.get_window(sel) or w
  end
  if not w.floating then
    hl.dispatch(hl.dsp.window.float({ window = sel, action = "enable" }))
    w = hl.get_window(sel) or w
  end
  if game_ws and w.workspace and w.workspace.id ~= game_ws then
    hl.dispatch(hl.dsp.window.move({ window = sel, workspace = tostring(game_ws) }))
    w = hl.get_window(sel) or w
  end
  if w.size and (w.size.x ~= mon.width or w.size.y ~= mon.height) then
    hl.dispatch(hl.dsp.window.resize({ window = sel, x = mon.width, y = mon.height }))
  end
  if w.at and (w.at.x ~= mon.x or w.at.y ~= mon.y) then
    hl.dispatch(hl.dsp.window.move({ window = sel, x = mon.x, y = mon.y }))
  end
end

-- These events fire synchronously inside CWindow::mapWindow /
-- changeWorkspace / focus while the layout space for the window is still
-- being constructed. Dispatching resize (or float/move) from inside that
-- chain re-enters the layout and segfaults CSpace::resizeTarget (crash
-- reports 2026-12-02 20:34 + 20:37, launched PoE). So: never act inline —
-- hand the address to a 100 ms oneshot timer, by which time the map
-- chain has unwound and the window object is stable. The 3 s sweep below
-- remains the backstop if the tick fires on a dead window.
for _, ev in ipairs({
  "window.open",
  "window.title",
  "window.fullscreen",
  "window.move_to_workspace",
  "window.update_rules",
}) do
  pcall(hl.on, ev, function(w)
    if not (w and vars.is_poe_game(w)) then return end
    local addr = w.address
    pcall(hl.timer, function()
      local win = hl.get_window("address:" .. addr)
      if win then pcall(keep_poe_borderless, win) end
    end, { timeout = 100, type = "oneshot" })
  end)
end

-- Hyprland emits no event for a plain client resize, and that is exactly how the
-- game drifts off the rule, so sweep the windows that exist once in a while.
pcall(hl.timer, function()
  local ok, wins = pcall(hl.get_windows)
  if not ok or not wins then
    return
  end
  for _, w in ipairs(wins) do
    if vars.is_poe_game(w) then
      pcall(keep_poe_borderless, w)
    end
  end
end, { timeout = 3000, type = "repeat" })
-- Awakened PoE Trade price-check overlay (class from lua/variables.lua). It runs
-- as an X11/XWayland client on purpose (~/.config/awakened-poe-trade-flags.conf):
-- electron-overlay-window tracks the game window over X11 only and its hotkeys
-- are X11 grabs, so PoE must be XWayland too (Faugus "wayland-driver" off /
-- PROTON_ENABLE_WAYLAND=0). The overlay sizes and places itself over the game
-- window, so never tile, decorate, animate or focus it. Matched on class only —
-- the title changes with mode (overlay vs --no-overlay browser window).
hl.window_rule({
  name = "poe-trade-overlay",
  match = { class = "^(" .. vars.poeTradeClass .. ")$" },
  float = true,
  decorate = false,
  no_blur = true,
  no_shadow = true,
  no_anim = true,
  no_initial_focus = true,
})

-- Enshrouded (Steam AppID 1203620): in-game camera wheel-zoom feels too fast at
-- the default input:scroll_factor=1.0. Override the scroll factor for this window
-- ONLY — global scroll_factor stays 1.0, so all other apps are unaffected.
hl.window_rule({ match = { class = "^(steam_app_1203620)$" }, scroll_mouse = 0.4 })

hl.window_rule({
  match = { class = "^(gamescope)$" },
  workspace = game_ws,
  monitor = game_monitor,
  confine_pointer = true,
  immediate = true,
  fullscreen = true,
  center = true,
  idle_inhibit = "fullscreen",
})

hl.window_rule({
  match = { title = "S.T.A.L.K.E.R.: Anomaly" },
  workspace = game_ws,
  monitor = game_monitor,
  confine_pointer = true,
  immediate = true,
  fullscreen = true,
  center = true,
  no_blur = true,
  no_shadow = true,
  idle_inhibit = "fullscreen",
})

hl.window_rule({
  match = { class = "^(stalker-gamma-commander)$" },
  center = true,
  workspace = 7,
})

hl.window_rule({
  match = { class = "^(hydralauncher)$" },
  workspace = 4,
})

-- Steam client (not games: those are steam_app_*, handled above; not toasts:
-- those are placed corner-wise by the "steam-toast" rule below). Title must be
-- non-empty: dropdown menus / tooltips / hovercards are untitled xwayland
-- windows (managed since Hyprland 0.57) that position themselves — matching
-- them here would float+center them at screen center.
hl.window_rule({
  match = { class = "^(steam)$", title = "negative:^(notificationtoasts.*|)$" },
  fullscreen = false,
  float = true,
  confine_pointer = false,
  immediate = true,
  center = true,
})

hl.window_rule({
  match = { class = "^(steam)$", title = "Steam" },
  float = false,
})

-- Steam toast notifications (title: notificationtoasts_<n>_desktop): float,
-- stay on current workspace, never centered, no focus steal. Corner placement
-- happens in lua/floatsize.lua (window.open) — the static `move` rule effect
-- does not fire for these windows.
-- NOTE: title patterns are RE2 FullMatch — anchor the end explicitly.
hl.window_rule({
  name = "steam-toast",
  match = { class = "^(steam)$", title = "^notificationtoasts.*$" },
  float = true,
  center = false,
  no_focus = true,
})

-- ──────────────────────────────────────────────
-- Layer rules
-- ──────────────────────────────────────────────

-- Quickshell bar and its popup panels: blur what is behind them. ignore_alpha keeps the
-- transparent parts of the full-screen panel overlay (and the bar gaps) unblurred.
hl.layer_rule({ match = { namespace = "^quickshell-(bar|panel)$" }, blur = true, ignore_alpha = 0.4 })

-- Notification overlays (swaync rules removed: swaync is not installed/enabled;
-- quickshell notifications use the "notifications" namespace below)
hl.layer_rule({ match = { namespace = "^(notifications)$" }, blur = true, ignore_alpha = 0.5 })

-- DMS control center
hl.layer_rule({
  name = "control-center",
  animation = "slide right",
  match = { namespace = "dms:control-center" },
})

-- DMS overlay panels
hl.layer_rule({
  name = "dms-overlay",
  blur = true,
  ignore_alpha = 0,
  dim_around = true,
  match = { namespace = "dms:(color-picker|clipboard|spotlight|settings)" },
})
