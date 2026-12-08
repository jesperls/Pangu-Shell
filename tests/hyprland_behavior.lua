local source = assert(arg[1])

local function reset_modules()
  for _, name in ipairs({
    "pangu.generated",
    "pangu.popout",
    "pangu.events",
    "pangu.fullscreen",
    "pangu.primary",
  }) do
    package.loaded[name] = nil
    package.preload[name] = nil
  end
end

-- 1. Popout & Scratchpad behavior tests
reset_modules()
package.preload["pangu.generated"] = function()
  return { scratchpad = { width = 900, height = 700 } }
end

local dispatches = {}
local execs = {}
local close_cb
local dp2 = {
  name = "DP-2",
  x = 0,
  y = 0,
  width = 5120,
  height = 1440,
  scale = 1,
  transform = 0,
  active_workspace = { id = 1, name = "1" },
  active_special_workspace = nil,
}
dp2.active_workspace.monitor = dp2
local dp3 = {
  name = "DP-3",
  x = 5120,
  y = 0,
  width = 2560,
  height = 1440,
  scale = 1,
  transform = 0,
  active_workspace = { id = 2, name = "2" },
  active_special_workspace = nil,
}
dp3.active_workspace.monitor = dp3

local active_mon = dp2
local active_win = nil
local special_windows = {}
local all_windows = {}

local function apply_tag(win, expr)
  win.tags = win.tags or {}
  local op, tag = expr:match("^([+-])(.+)$")
  if op == "+" then
    win.tags[#win.tags + 1] = tag
  elseif op == "-" then
    for i = #win.tags, 1, -1 do
      if win.tags[i] == tag then
        table.remove(win.tags, i)
      end
    end
  end
end

hl = {
  on = function(ev, cb)
    if ev == "window.close" then
      close_cb = cb
    end
  end,
  exec_cmd = function(cmd, rules)
    execs[#execs + 1] = { cmd = cmd, rules = rules }
  end,
  get_active_monitor = function()
    return active_mon
  end,
  get_active_workspace = function()
    return active_mon.active_workspace
  end,
  get_active_window = function()
    return active_win
  end,
  get_monitors = function()
    return { dp2, dp3 }
  end,
  get_workspace_windows = function(name)
    return special_windows[name] or {}
  end,
  get_windows = function(filter)
    if not filter or not filter.class then
      return all_windows
    end
    local out = {}
    for _, w in ipairs(all_windows) do
      if w.class == filter.class then
        out[#out + 1] = w
      end
    end
    return out
  end,
  dispatch = function(d)
    dispatches[#dispatches + 1] = d
    if d.kind == "tag" then
      apply_tag(d.args.window, d.args.tag)
    elseif d.kind == "float" then
      d.args.window.floating = (d.args.action == "enable")
    elseif d.kind == "pin" then
      d.args.window.pinned = (d.args.action == "enable")
    elseif d.kind == "resize" then
      d.args.window.size = { x = d.args.x, y = d.args.y }
    elseif d.kind == "move" and d.args.workspace then
      local ws_name = tostring(d.args.workspace)
      if ws_name:sub(1, 8) == "special:" then
        d.args.window.workspace = { id = nil, special = true, name = ws_name, monitor = active_mon }
        special_windows[ws_name] = special_windows[ws_name] or {}
        table.insert(special_windows[ws_name], d.args.window)
      else
        d.args.window.workspace = { id = tonumber(ws_name) or 1, name = ws_name, monitor = active_mon }
      end
    elseif d.kind == "move" and d.args.x then
      d.args.window.at = { x = d.args.x, y = d.args.y }
    elseif d.kind == "toggle_special" then
      local sname = "special:" .. d.args
      if active_mon.active_special_workspace and active_mon.active_special_workspace.name == sname then
        active_mon.active_special_workspace = nil
        return
      end
      for _, m in ipairs({ dp2, dp3 }) do
        if m.active_special_workspace and m.active_special_workspace.name == sname then
          m.active_special_workspace = nil
        end
      end
      active_mon.active_special_workspace = { id = nil, special = true, name = sname }
    end
  end,
  dsp = {
    focus = function(args)
      return { kind = "focus", args = args }
    end,
    window = {
      tag = function(args)
        return { kind = "tag", args = args }
      end,
      float = function(args)
        return { kind = "float", args = args }
      end,
      pin = function(args)
        return { kind = "pin", args = args }
      end,
      resize = function(args)
        return { kind = "resize", args = args }
      end,
      move = function(args)
        return { kind = "move", args = args }
      end,
      fullscreen_state = function(args)
        return { kind = "fullscreen_state", args = args }
      end,
      set_prop = function(args)
        return { kind = "set_prop", args = args }
      end,
    },
    workspace = {
      toggle_special = function(name)
        return { kind = "toggle_special", args = name }
      end,
    },
  },
}

local popout = dofile(source .. "/popout.lua")

-- Pin drops fullscreen BEFORE float/pin and restores floating geometry on unpin
local float_win = {
  stable_id = "w1",
  floating = true,
  pinned = false,
  fullscreen = 2,
  at = { x = 300, y = 250 },
  size = { x = 800, y = 600 },
  workspace = dp2.active_workspace,
  monitor = dp2,
}
popout.toggle(float_win)
assert(dispatches[1].kind == "fullscreen_state", "pin must drop fullscreen before floating/pinning")
assert(dispatches[2].kind == "set_prop" and dispatches[2].args.prop == "sync_fullscreen", "dropping fullscreen must restore sync_fullscreen")
assert(float_win.pinned and float_win.size.x == 640 and float_win.at.x == 5120 - 640 - 20)
popout.toggle(float_win)
assert(not float_win.pinned and float_win.size.x == 800 and float_win.at.x == 300, "unpin must restore saved floating geometry")

-- Bidirectional stash / un-stash preserves tiled state
local tiled_win = {
  stable_id = "w2",
  floating = false,
  pinned = false,
  workspace = dp2.active_workspace,
  monitor = dp2,
}
active_win = tiled_win
popout.toggle_scratchpad()
assert(tiled_win.floating and tiled_win.workspace.name == "special:scratchpad", "stash must float and move to special:scratchpad")
assert(tiled_win.size.x == 900 and tiled_win.size.y == 700, "stash must resize to scratchpad_size")

-- Leave scratchpad open on DP-3 with off-screenDP-2 coordinates, then toggle_special on DP-2: moves in 1 press & clamps
tiled_win.at = { x = 6000, y = 200 }
dp3.active_special_workspace = { id = -99, name = "special:scratchpad" }
active_mon = dp2
popout.toggle_special("scratchpad")
assert(dp3.active_special_workspace == nil and dp2.active_special_workspace ~= nil, "toggle_special must pull open scratchpad across monitors in one press")
assert(tiled_win.at.x >= 0 and tiled_win.at.x + tiled_win.size.x <= 5120, "toggle_special must clamp window onto target monitor")

-- Un-stash restores tiled window to regular workspace and disables float
popout.toggle_scratchpad(tiled_win)
assert(tiled_win.workspace.id == 1 and not tiled_win.floating, "unstash must restore tiled state on regular workspace")
close_cb(float_win)

-- Named app scratchpad launches on first use
popout.toggle_app_scratchpad({ name = "term", command = "kitty --class scratch-term", class = "scratch-term", width = 1000, height = 650 })
assert(
  #execs == 1
    and execs[1].cmd == "kitty --class scratch-term"
    and type(execs[1].rules) == "table"
    and execs[1].rules.workspace == "special:term"
    and execs[1].rules.float == true
    and execs[1].rules.size == "1000 650"
    and execs[1].rules.center == true,
  "app scratchpad must launch via hl.exec_cmd rules table"
)

-- 2. Events: secondary-monitor pinned PiP & unconditional sync_fullscreen restore
reset_modules()
package.preload["pangu.generated"] = function()
  return { auto_fake_fullscreen = { enable = true, classes = { "firefox" } }, monitors = { primary = "DP-2" } }
end
package.preload["pangu.fullscreen"] = function()
  return { suppress = false }
end
package.preload["pangu.popout"] = function()
  return {
    toggle = function(w)
      w.popout_toggled = true
    end,
  }
end
package.preload["pangu.primary"] = function()
  return dofile(source .. "/primary.lua")
end

local event_handlers = {}
dispatches = {}
hl.on = function(ev, cb)
  event_handlers[ev] = cb
end
dofile(source .. "/events.lua")

-- Unpinned browser window in multi-tiled workspace gets sync_fullscreen restored
local browser_win = {
  class = "firefox",
  fullscreen = 2,
  fullscreen_client = 2,
  pinned = false,
  monitor = dp2,
  workspace = {
    get_windows = function()
      return { { floating = false }, { floating = false } }
    end,
  },
}
event_handlers["window.fullscreen"](browser_win)
assert(#dispatches == 2 and dispatches[2].kind == "set_prop" and dispatches[2].args.prop == "sync_fullscreen", "unpinned demotion must restore sync_fullscreen")

-- Pinned PiP window on secondary monitor DP-3 still gets demoted instead of blowing up fullscreen
dispatches = {}
local pip_secondary = {
  class = "firefox",
  fullscreen = 2,
  fullscreen_client = 2,
  pinned = false,
  pin_fullscreened = true,
  monitor = dp3,
}
event_handlers["window.fullscreen"](pip_secondary)
assert(#dispatches == 3 and dispatches[1].kind == "fullscreen_state" and dispatches[3].kind == "pin", "secondary monitor pinned window must stay demoted and pinned")

-- Async Wayland PiP title change auto-triggers popout
local async_pip = { title = "Picture in picture", pinned = false }
event_handlers["window.title"](async_pip)
assert(async_pip.popout_toggled, "async Picture-in-Picture title must trigger popout")

-- 3. Primary monitor desc: prefix & DPMS cache
reset_modules()
package.preload["pangu.generated"] = function()
  return { monitors = { primary = "desc:Samsung Odyssey", primary_workspaces = { 1 } } }
end
local primary_desc = dofile(source .. "/primary.lua")
assert(primary_desc.monitor({ name = "DP-2", description = "Samsung Odyssey G9 (DP-2)" }), "desc: must match description prefix")

reset_modules()
package.preload["pangu.generated"] = function()
  return { monitors = { primary = nil, primary_workspaces = {} } }
end
local monitors_list = { { name = "DP-2" }, { name = "DP-3" } }
hl.get_monitors = function()
  return monitors_list
end
local primary_cached = dofile(source .. "/primary.lua")
assert(primary_cached.monitor({ name = "DP-2" }))
monitors_list = { { name = "DP-3" }, { name = "DP-2" } }
assert(primary_cached.monitor({ name = "DP-2" }) and not primary_cached.monitor({ name = "DP-3" }), "primary monitor must stay cached across DPMS reorder")

-- 4. Laptop touchpad, horizontal workspace animation and trackpad gestures
reset_modules()
package.loaded["pangu.settings"] = nil
package.loaded["pangu.binds"] = nil
package.loaded["pangu.layouts"] = nil
package.loaded["pangu.layout_modes"] = nil
package.preload["pangu.generated"] = function()
  return {
    apps = { terminal = "kitty", browser = "firefox", file_manager = "thunar", editor = "nvim" },
    keyboard_layout = "se",
    input = {
      repeat_rate = 40,
      repeat_delay = 300,
      numlock = false,
      touchpad = {
        natural_scroll = true,
        tap_to_click = true,
        tap_and_drag = true,
        disable_while_typing = true,
        clickfinger_behavior = true,
        scroll_factor = 0.6,
      },
    },
    gestures = {
      workspace_swipe = true,
      workspace_swipe_direction = "horizontal",
      workspace_swipe_fingers = 3,
      workspace_swipe_distance = 500,
      overview_swipe = true,
      scratchpad_swipe = true,
    },
    layouts = { default = "dwindle", centered = { height_resize_step = 0.15 } },
    render = { direct_scanout = 2 },
    tearing = { enable = false },
    theme = { animations = { enabled = true, speed = 2.0, workspace_style = "slide" }, font_family = "Inter" },
  }
end
package.preload["pangu.fullscreen"] = function()
  return { dispatch_real = function() end }
end
package.preload["pangu.layouts"] = function()
  return { start_drag = function() end, end_drag = function() end, master_focused = function() return false end }
end
package.preload["pangu.layout_modes"] = function()
  return { toggle = function() end, set = function() end }
end
local overview_open = false
local scratchpad_open = false
package.preload["pangu.popout"] = function()
  return {
    toggle = function() end,
    toggle_special = function(name)
      if name == "scratchpad" then
        scratchpad_open = not scratchpad_open
      end
    end,
    toggle_scratchpad = function() end,
    toggle_app_scratchpad = function() end,
  }
end
package.preload["pangu.load_optional"] = function()
  return dofile(source .. "/load_optional.lua")
end

local captured_cfg
local captured_anims = {}
local captured_gestures = {}
hl = {
  config = function(c) captured_cfg = c end,
  curve = function() end,
  animation = function(a) captured_anims[a.leaf] = a end,
  bind = function() end,
  gesture = function(g) captured_gestures[#captured_gestures + 1] = g end,
  get_layers = function(filter)
    if filter and filter.namespace == "pangu:overview" and overview_open then
      return { { namespace = "pangu:overview" } }
    end
    return {}
  end,
  get_active_special_workspace = function()
    return scratchpad_open and { name = "special:scratchpad" } or nil
  end,
  exec_cmd = function(cmd)
    execs[#execs + 1] = { cmd = cmd }
    if cmd == "pangu run overview" then
      overview_open = not overview_open
    end
  end,
  dsp = setmetatable({
    exec_cmd = function(c) return c end,
    layout = function(m) return m end,
    focus = function(a) return a end,
    window = setmetatable({}, { __index = function() return function(a) return a end end }),
  }, { __index = function() return function(a) return a end end }),
}
dofile(source .. "/settings.lua")
assert(captured_anims.workspaces and captured_anims.workspaces.style == "slide", "workspace_style must override slidevert")
assert(captured_cfg.input.touchpad.clickfinger_behavior == true, "touchpad clickfinger_behavior must propagate")
assert(captured_cfg.input.touchpad.scroll_factor == 0.6, "touchpad scroll_factor must propagate")
assert(captured_cfg.gestures and captured_cfg.gestures.workspace_swipe_distance == 500, "gestures config must apply when workspace_swipe is enabled")
assert(captured_cfg.gestures.workspace_swipe_forever == false, "workspace_swipe_forever must default to false")

dofile(source .. "/binds.lua")
assert(#captured_gestures == 3, "workspace, overview, and scratchpad gestures must register")
assert(captured_gestures[1].fingers == 3 and captured_gestures[1].direction == "horizontal" and captured_gestures[1].action == "workspace")
assert(captured_gestures[2].fingers == 3 and captured_gestures[2].direction == "up" and type(captured_gestures[2].action) == "function")
assert(captured_gestures[3].fingers == 3 and captured_gestures[3].direction == "down" and type(captured_gestures[3].action) == "function")

-- Stateful vertical gestures: scratchpad <-> normal <-> overview
local swipe_up = captured_gestures[2].action
local swipe_down = captured_gestures[3].action
swipe_down()
assert(scratchpad_open and not overview_open, "swipe down from normal must open scratchpad")
swipe_down()
assert(scratchpad_open and not overview_open, "swipe down while scratchpad open must stay in scratchpad")
swipe_up()
assert(not scratchpad_open and not overview_open, "swipe up from scratchpad must return to normal, not open overview")
swipe_up()
assert(overview_open and not scratchpad_open, "swipe up from normal must open overview")
swipe_up()
assert(overview_open and not scratchpad_open, "swipe up while overview open must stay in overview")
swipe_down()
assert(not overview_open and not scratchpad_open, "swipe down from overview must return to normal, not open scratchpad")

print("Hyprland popout, scratchpad, fullscreen, PiP, primary-monitor and gesture behavior tests passed")
