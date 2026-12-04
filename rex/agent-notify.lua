-- agent-notify.lua: macOS notification when an agent finishes; opencode goes working -> idle and never reports "done",
-- so Rex's own done-notifications never fire for it. launchd keeps this alive: rex do ~/.config/rex/agent-notify.lua --all
local last, notified = {}, {}

-- Rex only shows notifications from a pane that starts inside a tab (osascript posts as Script Editor, blocked here),
-- and withdraws them when that pane exits. So: a background tab prints OSC 9, gets detached after 2s (no leftover tab),
-- and its pane lives on hidden for 10 min so the notification stays in Notification Center
local function notify(sid, title, body)
  local msg = (title .. ": " .. body):gsub("[%c\\]", " ")
  rex.call("session.attach", { session_id = sid })
  local w = rex.call("session.new_window", { session_id = sid, focus = false, layout = rex.layout.block{
    flavor  = "com.superlogical.terminal.shell",
    options = { command = { "/bin/sh", "-c", 'printf "\\033]9;%s\\007" "$1"; sleep 600', "notify", msg }, shell = "none" },
  } })
  local bid = w and w.block_ids and w.block_ids[1]
  if bid then
    rex.after(2, function()
      rex.call("session.attach", { session_id = sid })
      rex.call("session.detach_block", { session_id = sid, block_id = bid })
    end)
  end
end

-- the session the app is showing (same trick as open_app in init.lua)
local function shown_session()
  local r = rex.exec({ "/usr/bin/defaults", "export", "com.superlogical.rex", "-" })
  local b64 = r and r.stdout:match("<key>Workspace%.lastFocusedSession</key>%s*<data>(.-)</data>")
  if not b64 then return nil end
  local d = rex.exec({ "/usr/bin/base64", "-D" }, { stdin = (b64:gsub("%s", "")) })
  return d and d.stdout:match("session:[%w%-]+")
end

local function rex_in_front()
  local asn = rex.exec({ "/usr/bin/lsappinfo", "front" })
  local r = asn and rex.exec({ "/usr/bin/lsappinfo", "info", "-only", "bundleid", (asn.stdout:gsub("%s", "")) })
  return r ~= nil and r.stdout:find("com.superlogical.rex", 1, true) ~= nil
end

-- finished agents (block_id -> { session, at }) until you look at them; init.lua's agent picker shows them as "done"
local done_dir = os.getenv("HOME") .. "/.local/state/rex"
local done_file = done_dir .. "/agents-done.json"
local done = {}
rex.exec({ "/bin/mkdir", "-p", done_dir })

local function save_done()
  local f = io.open(done_file, "w")
  if f then
    f:write(next(done) and rex.json.encode(done) or "{}")
    f:close()
  end
end
save_done() -- a restart forgets old finishes rather than show stale ones

local function clear_done(bid)
  if done[bid] then
    done[bid] = nil
    save_done()
  end
end

-- you've seen it: Rex is in front, showing that session, with focus on that pane
rex.every(3, function()
  if next(done) == nil or not rex_in_front() then return end
  local sid = shown_session()
  if not sid then return end
  rex.call("session.attach", { session_id = sid })
  local v = rex.call("session.view", { session_id = sid })
  if not v then return end
  for _, w in ipairs(v.windows or {}) do
    if w.window_id == v.active_window_id and w.focused_block_id then clear_done(w.focused_block_id) end
  end
end)

rex.on("block_closed", function(ctx, ev) clear_done(ev.block_id) end)

rex.on("terminal.program_status_changed", function(ctx, ev)
  local r, key = ev.record or {}, ctx.block_id
  local prev = last[key]
  last[key] = r.state
  if r.state == "working" then return clear_done(key) end
  if prev ~= "working" or (r.state ~= "idle" and r.state ~= "done") then return end

  if not done[key] then
    done[key] = { session = ctx.session_id, at = os.time() }
    save_done()
  end

  -- a pane can hold two records for one agent; notify once
  local now = os.time()
  if notified[key] and now - notified[key] < 5 then return end
  notified[key] = now

  -- you're already looking at it
  if rex_in_front() and shown_session() == ctx.session_id then return end

  local v = rex.session.view{}
  local where = v and v.label or "Rex"
  local what = (r.title and r.title ~= "") and (r.title .. " · " .. where) or where
  notify(ctx.session_id, (r.effective_app or r.app or "agent") .. " finished", what)
end)
