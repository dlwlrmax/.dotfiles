local vars = require("lua/variables")
local terminal = vars.terminal

local ok, local_cfg = pcall(require, "lua/local")
local overrides = ok and local_cfg or {}

-- Launch one or more commands, optionally with a startup delay.
-- Each command gets its own delayed subprocess (matches `sleep N && cmd` semantics).
local function launch(delay, ...)
  local cmds = { ... }
  for _, cmd in ipairs(cmds) do
    if delay > 0 then
      hl.exec_cmd("sleep " .. delay .. " && " .. cmd)
    else
      hl.exec_cmd(cmd)
    end
  end
end

hl.on("hyprland.start", function()
  -- ═══════════════════════════════════════════════════════════
  -- TIER 1: environment, auth, theming, input — load first
  -- ═══════════════════════════════════════════════════════════
  -- Env export and portal restart are chained: exec_cmd runs commands
  -- concurrently, and the portal must start with the exported env.
  launch(0,
    "dbus-update-activation-environment --systemd --all && systemctl --user restart xdg-desktop-portal.service",
    "gnome-keyring-daemon --start --components=secrets",
    "systemctl --user start hyprpolkitagent",
    "fcitx5 -d",
    "hyprctl setcursor Bibata-Modern-Ice 20",
    "gsettings set org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Ice'",
    "gsettings set org.gnome.desktop.interface color-scheme prefer-dark"
  )

  -- (portal: xdg-desktop-portal-hyprland is D-Bus/systemd activated; the
  -- frontend restart is chained to the env export above)

  -- Hyprland plugins managed by hyprpm (hymission). -n: no notification.
  launch(0, "hyprpm reload -n")

  -- ═══════════════════════════════════════════════════════════
  -- TIER 2b: core desktop — bar, wallpaper, notifications, etc.
  -- (delayed for portal to settle)
  -- ═══════════════════════════════════════════════════════════
  launch(1,
    "qs -d",
    "hyprpaper",
    "waypaper --restore",
    "walker --gapplication-service",
    "hypridle",
    "wl-paste --watch cliphist store"
  )

  -- ═══════════════════════════════════════════════════════════
  -- TIER 3: utilities, cleanup (slight delay)
  -- ═══════════════════════════════════════════════════════════
  launch(2,
    "blueman-applet",
    "easyeffects --gapplication-service"
  )
  launch(3, "cliphist wipe")

  -- ═══════════════════════════════════════════════════════════
  -- TIER 4: user apps — deferred to keep desktop responsive
  -- ═══════════════════════════════════════════════════════════
  launch(5,  terminal)
  launch(6,  "zen-browser") -- MOZ_ENABLE_WAYLAND set globally in variables.lua
  launch(15, "google-chrome-stable --ozone-platform-hint=auto --enable-features=UseOzonePlatform --disable-features=WaylandWpColorManagerV1")
  launch(60, "ferdium --remote-debugging-port=9223 --remote-allow-origins='*'")
  launch(120, "nextcloud --background")

  -- ═══════════════════════════════════════════════════════════
  -- Per-machine extras (defined in gitignored lua/local.lua)
  -- ═══════════════════════════════════════════════════════════
  if overrides.extra_autostart then
    for _, entry in ipairs(overrides.extra_autostart) do
      launch(entry.delay or 0, entry.cmd)
    end
  end
end)
