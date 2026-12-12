-- Shared constants — single source of truth for all modules.
-- Consume via: local vars = require("lua/variables")
local M = {}

M.terminal    = "ghostty"
M.mainMod     = "SUPER"
M.mainModS    = M.mainMod .. " + SHIFT"
M.fileManager = "env XDG_MENU_PREFIX=arch- dolphin"
M.mainMonitor   = "DP-2"       -- primary / center (per-machine: lua/local.lua)
M.secondMonitor = "HDMI-A-1"   -- secondary / left or right

-- Awakened PoE Trade price-check overlay (WM_CLASS / initialClass, verified).
-- Kept in one place: window rules, float placement and the hotkey pass binds
-- all match on it, and a wrong class there silently disables all three.
M.poeTradeClass = "awakened-poe-trade"

-- The Path of Exile game window. The class depends on how the game is started
-- (umu/Faugus: steam_app_default or steam_app_faugus<id>, native: pathofexile.exe)
-- and is shared with every other Steam game, so the title is the stable part.
M.poeGameTitle = "Path of Exile"

-- True for the game window. Titles are set by the game, so Proton/Faugus windows
-- report a temporary one ("Connecting…") while they are still mapping, and a
-- freshly opened window object carries it as initial_title only.
function M.is_poe_game(w)
  if w == nil then return false end
  local cls = tostring(w.class or "")
  local title = tostring(w.title or "")
  if title == "" then title = tostring(w.initial_title or "") end
  return title == M.poeGameTitle
    and (cls:sub(1, #"steam_app_") == "steam_app_" or cls == "pathofexile.exe")
end

-- Env vars, general, decoration, input, misc, xwayland, cursor

-- XDG Desktop Portal
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
-- KService (Dolphin "Open With") needs an applications.menu; archlinux-xdg-menu ships arch-applications.menu
hl.env("XDG_MENU_PREFIX", "arch-")

-- Fcitx 5
hl.env("GTK_IM_MODULE", "fcitx")
hl.env("ADW_DISABLE_PORTAL", "1")
hl.env("GTK_THEME", "Orchis-Dark")
hl.env("QT_IM_MODULE", "fcitx")
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("SDL_IM_MODULE", "fcitx")

-- QT
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")

-- GDK
hl.env("GDK_SCALE", "1")

-- Toolkit Backend
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("CLUTTER_BACKEND", "wayland")

-- Mozilla
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Cursor size
hl.env("XCURSOR_SIZE", "20")
hl.env("HYPRCURSOR_SIZE", "20")

-- Default terminal
hl.env("TERMINAL", M.terminal)

-- Ozone / Electron
hl.env("OZONE_PLATFORM", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
-- Awakened PoE Trade must stay on XWayland (its hotkeys are uiohook X11 grabs,
-- and keybinds.lua pass-binds deliver to its X window). AWT ≤3.29 forced
-- --ozone-platform=x11 itself; 3.30.101+ honors this wrapper env knob instead.
hl.env("AWAKENED_POE_TRADE_OZONE_PLATFORM", "x11")

-- Gaming: SDL_VIDEODRIVER deliberately NOT set globally — forcing "wayland"
-- breaks older SDL2/Proton titles. Opt in per game via Steam launch options:
--   SDL_VIDEODRIVER=wayland %command%

-- Exported so gaming.lua can restore follow_mouse to the *config* value
-- instead of a live capture: a PoE 2 launch zeroes input:follow_mouse at
-- grab time, before the gaming profile's capture runs, so a live capture
-- would "restore" 0 after the session ends.
M.input = {
  kb_layout = "us",
  kb_variant = "",
  kb_model = "",
  kb_options = "",
  kb_rules = "",
  follow_mouse = 1,
  repeat_rate = 35,
  repeat_delay = 200,
  touchpad = {
    natural_scroll = false,
  },
}

hl.config({
  general = {
    border_size = 3,
    col = {
      active_border = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
      inactive_border = "rgba(595959aa)",
    },
    layout = "dwindle",
    modal_parent_blocking = true,
    gaps_out = 10,
    -- Floating windows ignore gaps_out: without this, maximizing a floating
    -- window (SUPER+F) fills the work area edge-to-edge, bigger than tiled.
    float_gaps = 10,
    allow_tearing = true,
    no_focus_fallback = true,
    resize_on_border = true,
  },

  decoration = {
    rounding = 5,
    active_opacity = 1,
    inactive_opacity = 1,
    fullscreen_opacity = 1,

    blur = {
      enabled = true,
      -- 1 pass at size 5 looks close to 2x3 at half the GPU cost (iGPU).
      size = 5,
      passes = 1,
      xray = false,
      ignore_opacity = true,
      new_optimizations = true,
      noise = 0.02,
      contrast = 1,
      vibrancy = 0.2,
      vibrancy_darkness = 0.3,
    },

    dim_modal = true,
    dim_around = 0.35,

    shadow = {
      enabled = true,
      range = 10,
      render_power = 2,
      color = "0x33000000",
    },
  },

  animations = {
    enabled = true,
  },

  input = M.input,

  xwayland = {
    force_zero_scaling = true,
  },

  cursor = {
    no_hardware_cursors = false,
    inactive_timeout = 5.0,
  },

  misc = {
    disable_splash_rendering = true,
  },

  -- Scan fullscreen games straight to the display (skips compositing).
  -- 2 = only for windows tagged content-type "game", so desktop apps are unaffected.
  render = {
    direct_scanout = 2,
    -- Auto-HDR off: the Odyssey G5 is a 400-nit edge-lit panel. Its HDR picture
    -- preset locks brightness/contrast in the monitor OSD and looks washed out,
    -- so HDR video is tone-mapped to SDR by mpv instead (see mpv.conf).
    -- Set to 1 (or 2 = hdredid) to re-enable fullscreen auto-HDR.
    cm_auto_hdr = 0,
  },
})

-- Snappier than the defaults (speed is in 100 ms units).
hl.curve("snappy", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })
hl.curve("smooth", { type = "bezier", points = { { 0.25, 1 }, { 0.5, 1 } } })
hl.animation({ leaf = "windows",    enabled = true, speed = 4, bezier = "snappy", style = "popin 80%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "smooth", style = "popin 80%" })
hl.animation({ leaf = "border",     enabled = true, speed = 6, bezier = "smooth" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3, bezier = "smooth" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "smooth", style = "slide" })
hl.animation({ leaf = "layers",     enabled = true, speed = 3, bezier = "smooth", style = "fade" })

return M
