local ok_state, state = pcall(require, "pangu.generated")

if ok_state and state and state.shell == false then
  return true
end

require("pangu.load_optional")("hyprland.lua")

return true
