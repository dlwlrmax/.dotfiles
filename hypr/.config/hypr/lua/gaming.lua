-- ──────────────────────────────────────────────
-- Auto gaming profile
-- ──────────────────────────────────────────────
-- While the active window is a fullscreen game, turn off the GPU-heavy eye
-- candy (animations, blur, shadows) and tell quickshell to go quiet (no
-- popups, slower polls). Everything is restored when the game loses focus,
-- leaves fullscreen or closes. Event-driven: no polling.
--
-- Manual override (scripts/gamemode.sh):
--   hyprctl eval 'require("lua/gaming").force(true)'   -- on regardless
--   hyprctl eval 'require("lua/gaming").force(nil)'    -- back to auto

local M = {}

-- Settings switched off while gaming; their current values are captured
-- before switching, so the restore follows whatever variables.lua sets.
-- input.follow_mouse: hover-focus off during games (an APT overlay hover would
-- eat WASD mid-map) AND a guaranteed restore on exit — one PoE 2 session left
-- it stuck at 0 with nothing in any config/script writing it.
local KEYS = {
  "animations.enabled",
  "decoration.blur.enabled",
  "decoration.shadow.enabled",
  "input.follow_mouse",
}

local S = { active = false, forced = nil, saved = nil }

local vars = require("lua/variables")

-- follow_mouse restore target comes from variables.lua (M.input), NOT from a
-- live capture at game enter: something in the PoE 2 launch path (pointer/
-- keyboard grab) zeroes input:follow_mouse before this profile's capture runs,
-- so a live capture would "restore" 0 after the session.
local FOLLOW_MOUSE_RESTORE = (vars.input and vars.input.follow_mouse) or 1

-- Transitions log here when something misbehaves again.
local DEBUG_LOG = "/tmp/opencode/gaming-debug.log"
local function logf(fmt, ...)
  local ok, f = pcall(io.open, DEBUG_LOG, "a")
  if ok and f then
    f:write(os.date("%H:%M:%S ") .. string.format(fmt, ...) .. "\n")
    f:close()
  end
end

local function read_follow_mouse()
  local ok, v = pcall(hl.get_config, "input.follow_mouse")
  if ok and type(v) == "number" then return v end
  return nil
end

local function is_game(w)
  if not w then return false end
  local cls = w.class or ""
  return cls:match("^steam_app_") ~= nil
    or cls == "gamescope"
    or w.content_type == "game"
    or vars.is_poe_game(w)
end

-- Awakened PoE Trade is a separate window that steals focus for a second on
-- every price check. Treat it as part of the game session (while the game is
-- up) instead of flipping the profile off — that would flash the bar back over
-- the game and re-enable blur mid-map.
local function is_trade_overlay(w)
  if not w or tostring(w.class or "") ~= vars.poeTradeClass then return false end
  local ok, wins = pcall(hl.get_windows)
  if not ok or not wins then return false end
  for _, other in ipairs(wins) do
    if vars.is_poe_game(other) then return true end
  end
  return false
end

local function nest(key, value, into)
  local t = into
  local parts = {}
  for part in key:gmatch("[^.]+") do parts[#parts + 1] = part end
  for i = 1, #parts - 1 do
    t[parts[i]] = t[parts[i]] or {}
    t = t[parts[i]]
  end
  t[parts[#parts]] = value
  return into
end

local function apply(on)
  if on == S.active then return end
  S.active = on
  local cfg = {}
  if on then
    S.saved = {}
    for _, k in ipairs(KEYS) do
      local ok, v = pcall(hl.get_config, k)
      if ok and v ~= nil then S.saved[k] = v else S.saved[k] = true end
      nest(k, false, cfg)
    end
    -- Override the live capture: at PoE 2 launch the live value is already 0.
    S.saved["input.follow_mouse"] = FOLLOW_MOUSE_RESTORE
    logf(
      "apply(true): follow_mouse live=%s captured-restore=%s",
      tostring(read_follow_mouse()), tostring(FOLLOW_MOUSE_RESTORE)
    )
  else
    local restore = S.saved and S.saved["input.follow_mouse"] or FOLLOW_MOUSE_RESTORE
    for _, k in ipairs(KEYS) do
      local v = (k == "input.follow_mouse") and FOLLOW_MOUSE_RESTORE or true
      if S.saved and S.saved[k] ~= nil then v = S.saved[k] end
      nest(k, v, cfg)
    end
    logf("apply(false): follow_mouse restore=%s", tostring(restore))
    S.saved = nil
  end
  hl.config(cfg)
  if not on then
    logf("apply(false): follow_mouse readback=%s", tostring(read_follow_mouse()))
    -- Self-heal: if something re-zeroes follow_mouse right after game close
    -- (post-restore strike), re-assert the config value a few seconds later.
    pcall(hl.timer, function()
      local v = read_follow_mouse()
      if v ~= nil and v ~= FOLLOW_MOUSE_RESTORE then
        logf(
          "self-heal: follow_mouse drifted to %s, re-asserting %s",
          tostring(v), tostring(FOLLOW_MOUSE_RESTORE)
        )
        pcall(hl.config, { input = { follow_mouse = FOLLOW_MOUSE_RESTORE } })
      end
    end, { timeout = 3000, type = "oneshot" })
  end
  hl.exec_cmd("qs ipc call gaming set " .. tostring(on))
end

local function evaluate()
  if S.forced ~= nil then return apply(S.forced) end
  local ok, w = pcall(hl.get_active_window)
  if not ok or not w then return apply(false) end
  if is_trade_overlay(w) then return apply(true) end
  if not is_game(w) then return apply(false) end
  -- Every game must be Hyprland-fullscreen except Path of Exile: that one runs
  -- as a monitor-sized borderless window so the Awakened PoE Trade overlay can
  -- draw on top (lua/windowrules.lua), so it never reports fullscreen.
  apply((w.fullscreen or 0) ~= 0 or vars.is_poe_game(w))
end

function M.force(on)
  S.forced = on
  evaluate()
end

function M.is_active()
  return S.active
end

for _, ev in ipairs({ "window.active", "window.fullscreen", "window.close", "window.destroy" }) do
  pcall(hl.on, ev, evaluate)
end

-- A config reload re-applies the normal look; re-enter the profile if a game
-- is still up.
pcall(evaluate)

return M
