local source = assert(arg[1])
local count = 0
for file in io.popen("find '" .. source:gsub("'", "'\\''") .. "' -name '*.lua'"):lines() do
  assert(loadfile(file))
  count = count + 1
end
assert(count > 0, "No Lua files found in " .. source)

local session_dir = os.tmpname()
os.remove(session_dir)
local getenv = os.getenv
local instance = "first-instance"
os.getenv = function(name)
  if name == "XDG_DATA_HOME" then
    return session_dir
  end
  if name == "HYPRLAND_INSTANCE_SIGNATURE" then
    return instance
  end
  return getenv(name)
end
local first_session = dofile(source .. "/session.lua")
first_session.table("slots")[1] = { master = 0, left = { 1 }, right = { 2 } }
first_session.table("weights")[0] = 1.25
first_session.table("layout_modes")[1] = "lua:centered"
first_session.save()
local reloaded_session = dofile(source .. "/session.lua")
assert(reloaded_session.table("slots")[1].master == 0, "Reload lost live window slots")
assert(reloaded_session.table("weights")[0] == 1.25, "Reload lost live window weights")
instance = "second-instance"
local new_session = dofile(source .. "/session.lua")
assert(next(new_session.table("slots")) == nil, "A new compositor inherited slots for reused window IDs")
assert(next(new_session.table("weights")) == nil, "A new compositor inherited weights for reused window IDs")
assert(new_session.table("layout_modes")[1] == "lua:centered", "A new compositor lost workspace layout choices")
new_session.save()
assert(dofile(source .. "/session.lua").data.instance == instance, "The compositor instance was not persisted")
os.getenv = getenv
os.remove(session_dir .. "/pangu/hypr-layout-state.lua")
os.remove(session_dir .. "/pangu")
os.remove(session_dir)

local state = {
  apps = {},
  layouts = { centered = { master_width = 0.5, full_height = true, aspect = { 16, 9 }, height_resize_step = 0.15 } },
}
local slots = { [1] = { master = 10, left = { 11 }, right = { 12 } } }
local weights = { [10] = 2, [11] = 3, [12] = 4, [20] = 2 }
local master_widths = {}
local custom_events = {}
local layout
package.preload["pangu.generated"] = function()
  return state
end
package.preload["pangu.gamemode"] = function()
  return {
    on_change = function() end,
    is_active = function()
      return false
    end,
  }
end
package.preload["pangu.session"] = function()
  local tables = { slots = slots, weights = weights, master_widths = master_widths }
  return {
    table = function(key)
      tables[key] = tables[key] or {}
      return tables[key]
    end,
    save = function() end,
  }
end
hl = {
  on = function() end,
  dsp = {
    event = function(payload)
      return payload
    end,
  },
  dispatch = function(payload)
    custom_events[#custom_events + 1] = payload
  end,
  get_monitors = function()
    return {
      {
        name = "DP-2",
        x = 0,
        y = 0,
        width = 5120,
        height = 1440,
        scale = 1,
        transform = 0,
        active_workspace = {
          id = 1,
          tiled_layout = "lua:centered",
        },
      },
    }
  end,
  get_workspace_windows = function(id)
    return id == 1 and { { stable_id = 10, floating = false, fullscreen = 0 } } or {}
  end,
  get_windows = function()
    return {
      { stable_id = 10, floating = false, fullscreen = 0, workspace = { id = 1 } },
      { stable_id = 11, floating = false, fullscreen = 0, workspace = { id = 1 } },
      { stable_id = 12, floating = false, fullscreen = 0, workspace = { id = 1 } },
      { stable_id = 20, floating = false, fullscreen = 0, workspace = { id = 2 } },
    }
  end,
  get_workspaces = function()
    return { { id = 1 }, { id = 2 }, { name = "special:scratchpad", id = nil, special = true } }
  end,
  timer = function()
    return { set_enabled = function() end }
  end,
  layout = {
    register = function(_, implementation)
      layout = implementation
    end,
  },
}
local layouts_mod = dofile(source .. "/layouts.lua")
layouts_mod.emit_gaps(false)
assert(#custom_events == 1 and custom_events[1] == "centergap,DP-2,1280,2560,0", "Initial centergap was not emitted")
layouts_mod.emit_gaps(false)
assert(#custom_events == 1, "Unforced emit_gaps re-emitted unchanged centergap")
layouts_mod.emit_gaps(true)
assert(#custom_events == 2 and custom_events[2] == "centergap,DP-2,1280,2560,0", "Forced emit_gaps must re-emit centergap for restarted shell")
layout.layout_msg({ targets = { { window = { workspace = { id = 1 } } } } }, "hresize +0.1")
assert(math.abs(master_widths[1] - 0.6) < 0.001, "hresize must adjust per-workspace master width ratio")
layouts_mod.emit_gaps(false)
assert(custom_events[#custom_events] == "centergap,DP-2,1024,3072,0", "hresize must update centergap width")

layout.layout_msg({ targets = { { window = { workspace = { id = 1 } } } } }, "equalize")
assert(weights[10] == nil and weights[11] == nil and weights[12] == nil)
assert(master_widths[1] == nil, "Equalize must reset per-workspace master width")
assert(weights[20] == 2, "Equalize changed another workspace")

-- Pushing master toward an empty side when the opposite side has a window promotes the opposite window.
slots[7] = { master = 70, left = {}, right = { 71 } }
layout.layout_msg({ targets = { { window = { stable_id = 70, active = true, workspace = { id = 7 } } } } }, "move l")
assert(slots[7].master == 71 and slots[7].left[1] == 70 and #slots[7].right == 0, "Master move into empty side must swap with opposite side")

-- Narrow-side monitor shrinks centergap when more than 1 tiled window is present.
local orig_monitors, orig_ws_windows = hl.get_monitors, hl.get_workspace_windows
hl.get_monitors = function()
  return {
    {
      name = "DP-3",
      x = 0,
      y = 0,
      width = 2660,
      height = 1440,
      scale = 1,
      transform = 0,
      active_workspace = { id = 5, tiled_layout = "lua:centered" },
    },
  }
end
hl.get_workspace_windows = function()
  return {
    { stable_id = 50, floating = false },
    { stable_id = 51, floating = false },
  }
end
layouts_mod.emit_gaps(true)
assert(custom_events[#custom_events] == "centergap,DP-3,100,2460,0", "centergap must reserve 200px for side columns when >1 tiled windows exist")
hl.get_monitors, hl.get_workspace_windows = orig_monitors, orig_ws_windows

local appliedSettings
hl.config = function(config)
  appliedSettings = config
end
state.theme = { animations = { enabled = true } }
state.tearing = { enable = false }
state.input, state.render = {}, {}
hl.curve, hl.animation = function() end, function() end
dofile(source .. "/settings.lua")
assert(
  appliedSettings.layout.single_window_aspect_ratio[2] == 0,
  "Global single-window padding must not shrink an already centered layout"
)
local placed
local target = {
  window = { stable_id = 99, active = true, workspace = { id = 99 } },
  place = function(_, box)
    placed = box
  end,
}
layout.recalculate({ area = { x = 0, y = 44, w = 5120, h = 1396 }, targets = { target } })
assert(placed.w == 2560 and placed.x == 1280, "Single centered window lost its width")

local binds, bind_flags, dispatched, dispatch_log, drag_started, release_binds = {}, {}, 0, {}, 0, 0
local floating = true
local function dispatcher(name)
  return function(arg)
    return { name = name, arg = arg }
  end
end
hl = {
  bind = function(_, callback, flags)
    if flags.description then
      binds[flags.description] = callback
      bind_flags[flags.description] = flags
    elseif flags.release then
      release_binds = release_binds + 1
    end
  end,
  dsp = setmetatable({
    window = setmetatable({}, {
      __index = function(_, key)
        return dispatcher("window." .. key)
      end,
    }),
    workspace = setmetatable({}, {
      __index = function(_, key)
        return dispatcher("workspace." .. key)
      end,
    }),
  }, {
    __index = function(_, key)
      return dispatcher(key)
    end,
  }),
  dispatch = function(cmd)
    dispatched = dispatched + 1
    dispatch_log[#dispatch_log + 1] = cmd
  end,
  get_active_workspace = function()
    return { tiled_layout = "lua:centered" }
  end,
  get_active_window = function()
    return { floating = floating }
  end,
}
package.preload["pangu.layouts"] = function()
  return {
    start_drag = function()
      drag_started = drag_started + 1
    end,
    end_drag = function() end,
  }
end
package.preload["pangu.layout_modes"] = function()
  return { toggle = function() end }
end
package.preload["pangu.fullscreen"] = function()
  return {}
end
package.preload["pangu.popout"] = function()
  return {}
end
package.preload["pangu.load_optional"] = function()
  return dofile(source .. "/load_optional.lua")
end
dofile(source .. "/binds.lua")
assert(bind_flags["Mouse: drag window"] ~= nil and bind_flags["Mouse: resize window"] ~= nil, "Missing primary mouse binds")
assert(bind_flags["Mouse: drag window (side button)"] == nil, "Side mouse buttons must stay unbound by default")
assert(bind_flags["Mouse: resize window (side button)"] == nil, "Side mouse buttons must stay unbound by default")
assert(release_binds == 1, "Default mouse release cleanup bind count mismatch")
binds, bind_flags, release_binds = {}, {}, 0
state.binds = { mouse_side_buttons = true }
dofile(source .. "/binds.lua")
for _, desc in ipairs({
  "Mouse: drag window",
  "Mouse: resize window",
  "Mouse: drag window (side button)",
  "Mouse: resize window (side button)",
}) do
  local f = assert(bind_flags[desc], "Missing mouse bind: " .. desc)
  assert(not f.drag and not f.release, desc .. " must fire on button-down, not drag/release")
end
assert(release_binds == 2, "Mouse release cleanup binds must omit description so cheatsheet hides them")
binds["Mouse: resize window"]()
binds["Mouse: resize window (side button)"]()
assert(dispatched == 2 and drag_started == 0, "Floating windows cannot be resized in centered workspaces")
floating = false
binds["Mouse: resize window"]()
assert(dispatched == 2 and drag_started == 1, "Tiled centered window used the floating resize dispatcher")
assert(
  binds["Monitor: focus previous"].name == "focus" and binds["Monitor: focus previous"].arg.monitor == "-1",
  "comma must focus previous monitor (-1)"
)
assert(
  binds["Monitor: focus next"].name == "focus" and binds["Monitor: focus next"].arg.monitor == "+1",
  "period must focus next monitor (+1)"
)
assert(binds["Tools: color picker"].arg == "pangu run colorpicker", "Super+Shift+C must route through pangu colorpicker")
assert(
  binds["Media: volume up"].arg:find("pangu run volume-up", 1, true) ~= nil,
  "Volume up key must route through pangu volume-up for overAmplify support"
)
assert(
  binds["Media: volume down"].arg:find("pangu run volume-down", 1, true) ~= nil,
  "Volume down key must route through pangu volume-down"
)
assert(
  binds["Media: mute"].arg:find("pangu run volume-mute", 1, true) ~= nil,
  "Mute key must route through pangu volume-mute"
)
assert(
  binds["Media: mic mute"].arg:find("pangu run mic-mute", 1, true) ~= nil,
  "Mic mute key must route through pangu mic-mute"
)
dispatch_log = {}
floating = false
binds["Window: resize (right)"]()
assert(dispatch_log[#dispatch_log].name == "layout" and dispatch_log[#dispatch_log].arg == "hresize +0.05", "Super+Ctrl+Right must hresize in centered layout")
floating = true
binds["Window: resize (right)"]()
assert(dispatch_log[#dispatch_log].name == "window.resize", "Floating window resize must use window.resize")

local modes = { [1] = "lua:centered", [2] = "dwindle", [3] = "bogus", [4] = "lua:centered" }
local ruled = {}
local handlers = {}
local live = {
  [1] = { id = 1, monitor = { name = "primary" }, tiled_layout = "lua:centered" },
  [4] = { id = 4, monitor = { name = "secondary" }, tiled_layout = "dwindle" },
}
for _, name in ipairs({ "pangu.generated", "pangu.session", "pangu.layouts", "pangu.primary" }) do
  package.loaded[name] = nil
end
package.preload["pangu.generated"] = function()
  return { layouts = { default = "dwindle", cycle = { "dwindle", "lua:centered" } }, monitors = {} }
end
package.preload["pangu.session"] = function()
  return {
    table = function()
      return modes
    end,
    save = function() end,
  }
end
package.preload["pangu.layouts"] = function()
  return { center_active = function() end, schedule_scan = function() end }
end
local layout_events = {}
hl = {
  get_workspace = function(id)
    return live[id]
  end,
  get_active_workspace = function()
    return live[4]
  end,
  dsp = {
    event = function(payload)
      return payload
    end,
  },
  dispatch = function(payload)
    layout_events[#layout_events + 1] = payload
  end,
  on = function(event, callback)
    handlers[event] = callback
  end,
  workspace_rule = function(rule)
    rule.enabled = true
    ruled[#ruled + 1] = rule
    return {
      set_enabled = function(_, enabled)
        rule.enabled = enabled
      end,
    }
  end,
}
package.preload["pangu.primary"] = function()
  return {
    workspace_id = function(id)
      return id == 4
    end,
    workspace = function(workspace)
      return workspace.monitor.name == "primary"
    end,
  }
end
local layout_modes_mod = dofile(source .. "/layout_modes.lua")
assert(modes[1] == "lua:centered", "A live-primary centered mode was deleted on restore")
assert(modes[2] == "dwindle")
assert(modes[3] == nil, "An invalid layout mode target was not discarded")
assert(#ruled == 2, "Restore must use the live monitor before the static mapping")
live[4].monitor.name = "primary"
handlers["workspace.move_to_monitor"](live[4])
assert(#ruled == 3 and ruled[3].layout == "lua:centered", "A preserved mode was not restored on the primary monitor")
live[4].tiled_layout = "lua:centered"
live[4].monitor.name = "secondary"
handlers["workspace.move_to_monitor"](live[4])
assert(ruled[3].enabled == false, "Centered layout stayed enabled on the secondary monitor")
assert(#ruled == 4 and ruled[4].layout == "dwindle" and ruled[4].enabled == false, "Secondary monitor did not fall back to default layout")
live[4].tiled_layout = "dwindle"
live[4].monitor.name = "primary"
handlers["workspace.move_to_monitor"](live[4])
assert(#ruled == 5 and ruled[5].layout == "lua:centered" and ruled[5].enabled == true, "Fresh rule was not recreated on return")

live[1].tiled_layout = "dwindle"
hl.get_active_workspace = function()
  return live[1]
end
layout_modes_mod.set("lua:centered")
assert(layout_events[#layout_events] == "layoutmode,primary,lua:centered", "layout_modes.set must emit layoutmode custom event")

local floated_classes = {}
package.loaded["pangu.generated"] = nil
package.loaded["pangu.popout"] = nil
package.loaded["pangu.shell_rules"] = nil
package.preload["pangu.generated"] = function()
  return { theme = { translucent_opacity = 0.9, translucent_apps = {} }, tearing = { enable = false, class_patterns = {} } }
end
package.preload["pangu.popout"] = function()
  return { scratchpad_size = { x = 900, y = 700 } }
end
package.preload["pangu.shell_rules"] = function()
  return true
end
hl = {
  window_rule = function(rule)
    if rule.float and rule.match and rule.match.class then
      floated_classes[rule.match.class] = true
    end
  end,
}
dofile(source .. "/windowrules.lua")
assert(floated_classes["^zenity$"], "zenity dialogs must float")
assert(floated_classes["^xdg-desktop-portal-hyprland$"], "xdg-desktop-portal-hyprland dialogs must float")
print("Hyprland syntax, workspace isolation, floating resize and layout-mode restore tests passed")
