{
  shell = true;
  monitors = {
    primary = null;
    primary_workspaces = [ ];
  };
  keyboard_layout = "us";
  input = {
    accel_profile = null;
    repeat_rate = 40;
    repeat_delay = 300;
    numlock = true;
    touchpad = {
      natural_scroll = true;
      tap_to_click = true;
      tap_and_drag = true;
      disable_while_typing = true;
      clickfinger_behavior = false;
      scroll_factor = 1.0;
    };
  };
  gestures = {
    workspace_swipe = false;
    workspace_swipe_direction = "horizontal";
    workspace_swipe_fingers = 3;
    workspace_swipe_distance = 500;
    workspace_swipe_invert = true;
    workspace_swipe_cancel_ratio = 0.45;
    workspace_swipe_forever = false;
    workspace_swipe_create_new = true;
    workspace_swipe_min_speed_to_force = 30;
    overview_swipe = false;
    scratchpad_swipe = false;
  };
  binds = {
    mouse_side_buttons = false;
  };
  scratchpad = {
    width = 900;
    height = 700;
  };
  render.direct_scanout = 2;
  apps = {
    terminal = "xdg-terminal-exec";
    browser = "sh -c 'b=$(xdg-settings get default-web-browser 2>/dev/null); if [ -n \"$b\" ] && command -v gtk-launch >/dev/null 2>&1; then exec gtk-launch \"\${b%.desktop}\"; fi; exec xdg-open about:blank'";
    file_manager = "xdg-open .";
    editor = "xdg-terminal-exec sh -c 'for e in \"\${VISUAL:-}\" \"\${EDITOR:-}\" nvim vim nano vi; do [ -n \"$e\" ] && command -v \"\${e%% *}\" >/dev/null 2>&1 && eval \"exec \$e\"; done'";
    shortcuts = [ ];
    scratchpads = [ ];
  };
  tearing = {
    enable = false;
    class_patterns = [ ];
  };
  layouts = {
    default = "dwindle";
    cycle = [
      "dwindle"
      "lua:centered"
    ];
    centered = {
      master_width = 0.5;
      height_resize_step = 0.15;
      full_height = false;
      aspect = [
        16
        9
      ];
    };
  };
  auto_fake_fullscreen = {
    enable = false;
    classes = [ ];
  };
  theme = {
    animations = {
      enabled = true;
      speed = 1.0;
      workspace_style = "slidevert";
    };
    translucent_opacity = 1.0;
    translucent_apps = [ ];
    font_family = "Inter";
  };
}
