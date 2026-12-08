local data = os.getenv("XDG_DATA_HOME") or ((os.getenv("HOME") or "/nonexistent") .. "/.local/share")

return function(rel_path)
  local path = data .. "/pangu/" .. rel_path
  local chunk, load_err = loadfile(path)
  if not chunk then
    local fh = io.open(path, "r")
    if fh then
      fh:close()
      io.stderr:write("pangu: syntax error in " .. path .. ": " .. tostring(load_err) .. "\n")
    end
    return false
  end

  local ok, run_err = pcall(chunk)
  if not ok then
    io.stderr:write("pangu: failed to apply " .. path .. ": " .. tostring(run_err) .. "\n")
    return false
  end
  return true
end
