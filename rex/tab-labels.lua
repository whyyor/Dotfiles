-- tab-labels.lua: number every tab and name it after its folder, e.g. "1 wishtales", "2 dank"
-- event handlers don't run from init.lua, so launchd keeps this alive: rex do ~/.config/rex/tab-labels.lua --all
local term = "com.superlogical.terminal"
local home = os.getenv("HOME")
local auto = {} -- window_id -> folder name we set, so names you give a tab yourself are kept

local function folder(sid, bid)
  local p = rex.block.call(term, "process", { session_id = sid, block_id = bid })
  local cwd = p and p.foreground and p.foreground.cwd
  if not cwd then return nil end
  if cwd == home then return "~" end
  return cwd:match("([^/]+)/?$")
end

local function relabel(sid)
  rex.call("session.attach", { session_id = sid })
  local v = rex.call("session.view", { session_id = sid })
  if not v then return end
  for i, w in ipairs(v.windows or {}) do
    local current = w.label or ""
    local name = current:gsub("^%d+ ", "")
    -- only rename tabs that still have Rex's default name or the folder we gave them
    if (name == "" or name:match("^Window %x+$") or name == auto[w.window_id]) and w.focused_block_id then
      name = folder(sid, w.focused_block_id) or name
      auto[w.window_id] = name
    end
    local want = i .. " " .. name
    if want ~= current then
      rex.call("session.set_window_label", { session_id = sid, window_id = w.window_id, label = want })
    end
  end
end

local function relabel_all()
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do relabel(s.session_id) end
end

-- events come in bursts, so relabel once per session shortly after the last one
local pending = {}
local function soon(sid)
  if not sid then return end
  if pending[sid] then pending[sid]:cancel() end
  pending[sid] = rex.after(0.3, function()
    pending[sid] = nil
    relabel(sid)
  end)
end

for _, e in ipairs({ "window_created", "window_closed", "session_view_changed", "terminal.pwd_changed", "terminal.process_changed" }) do
  rex.on(e, function(ctx, ev) soon(ctx.session_id) end)
end

-- a plain `cd` may not send any event, so sweep too; every 30s (each sweep queries every pane, a 5s one spiked the server)
relabel_all()
rex.every(30, relabel_all)
