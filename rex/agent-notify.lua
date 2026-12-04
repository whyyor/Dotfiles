-- agent-notify.lua: macOS notification when an agent finishes; opencode goes working -> idle and never reports "done",
-- so Rex's own done-notifications never fire for it. launchd keeps this alive: rex do ~/.config/rex/agent-notify.lua --all
local last, notified = {}, {}

-- Rex only shows notifications from panes inside a tab (osascript posts as Script Editor, which macOS blocks here),
-- so open a throwaway tab in the agent's session that prints OSC 9 and exits; you're never looking at that session
local function notify(sid, title, body)
  local msg = (title .. ": " .. body):gsub("[%c\\]", " ")
  rex.call("session.attach", { session_id = sid })
  rex.call("session.new_window", { session_id = sid, focus = false, layout = rex.layout.block{
    flavor  = "com.superlogical.terminal.shell",
    options = { command = { "/bin/sh", "-c", 'printf "\\033]9;%s\\007" "$1"; sleep 1', "notify", msg }, shell = "none" },
  } })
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

rex.on("terminal.program_status_changed", function(ctx, ev)
  local r, key = ev.record or {}, ctx.block_id
  local prev = last[key]
  last[key] = r.state
  if prev ~= "working" or (r.state ~= "idle" and r.state ~= "done") then return end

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
