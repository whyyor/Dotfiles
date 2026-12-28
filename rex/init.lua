-- Leader: ctrl+space starts key sequences (ctrl+space>x). Not a key mode: modes always show the hints panel,
-- sequences honour "hide key hints"; the app resolves them itself, so fast typing never leaks into the pane.
-- Peeking tabs on the prefix is done by Karabiner (karabiner/rex_leader_rule.json): in Rex, ctrl+space is sent as
-- opt+cmd+t (Reveal Toolbar) then ctrl+space, since a sequence prefix can't run an action itself.

-- Leader + t: just peek the tab bar
rex.bind("ctrl+space>t", "client.toolbar.reveal")

-- Leader + n / p: switch tab, then show the tab bar briefly
rex.action{
  name  = "tab_next_reveal",
  title = "Next Tab (Reveal Tabs)",
  run   = function(ctx, args)
    rex.client.queue("client.tab.next")
    rex.client.queue("client.toolbar.reveal")
  end,
}

rex.action{
  name  = "tab_prev_reveal",
  title = "Previous Tab (Reveal Tabs)",
  run   = function(ctx, args)
    rex.client.queue("client.tab.previous")
    rex.client.queue("client.toolbar.reveal")
  end,
}

-- cmd+k freed; leader + s opens the custom session picker (defined further down)
rex.unbind("cmd+k")

-- Command palette moves from shift+cmd+p to leader + ;
rex.unbind("shift+cmd+p")
rex.bind("ctrl+space>;", "client.palette.toggle")

-- Leader + v: split side by side (vim :vsplit)
rex.bind("ctrl+space>v", "pane.split.right")

-- Leader + h/j/k/l: move between panes
rex.bind("ctrl+space>h", "pane.focus.left")
rex.bind("ctrl+space>j", "pane.focus.down")
rex.bind("ctrl+space>k", "pane.focus.up")
rex.bind("ctrl+space>l", "pane.focus.right")

-- Leader + [: vim-style copy mode (like tmux/ghostty)
rex.bind("ctrl+space>[", "pane.copy_mode.enter")

-- Leader + c (and cmd+t): new tab, then show the tab bar briefly
rex.action{
  name  = "tab_new_reveal",
  title = "New Tab (Reveal Tabs)",
  run   = function(ctx, args)
    rex.client.queue("client.tab.new")
    rex.client.queue("client.toolbar.reveal")
  end,
}

rex.bind("ctrl+space>c", "tab_new_reveal")
rex.bind("cmd+t", "tab_new_reveal")

-- Leader + x: close the current tab
rex.bind("ctrl+space>x", "client.tab.close")

-- Leader + 1..9: go to that tab, then show the tab bar briefly (herdr's numbered tabs)
rex.action{
  name  = "tab_goto_reveal",
  title = "Go to Tab (Reveal Tabs)",
  args  = { index = "integer" },
  run   = function(ctx, args)
    rex.client.queue("client.tab.goto", { index = args.index })
    rex.client.queue("client.toolbar.reveal")
  end,
}

for i = 1, 9 do
  rex.bind("ctrl+space>" .. i, "tab_goto_reveal", { index = i })
end

-- Leader + N / P: move the current tab forward / back, then show the tab bar so you see where it landed
rex.action{
  name  = "tab_move_reveal",
  title = "Move Tab (Reveal Tabs)",
  args  = { direction = "string" },
  run   = function(ctx, args)
    rex.client.queue(args.direction == "forward" and "client.tab.move.forward" or "client.tab.move.backward")
    rex.client.queue("client.toolbar.reveal")
  end,
}

rex.bind("ctrl+space>shift+n", "tab_move_reveal", { direction = "forward" })
rex.bind("ctrl+space>shift+p", "tab_move_reveal", { direction = "backward" })

rex.bind("ctrl+space>n", "tab_next_reveal")
rex.bind("ctrl+space>p", "tab_prev_reveal")

-- Leader + F: fuzzy-find a folder, then open or create a session named after it
local home = os.getenv("HOME")

-- jump to the session named after the folder, or create it there; shared by the palette and fzf pickers
local function open_folder(dir)
  local label = (dir:match("([^/]+)$"):gsub("%.", "_"))
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
    if s.label == label then
      rex.client.queue("session.select", { session_id = s.session_id })
      return
    end
  end
  local s, err = rex.call("session.create", {
    label = label,
    initial_windows = { { layout = rex.layout.block{
      flavor  = "com.superlogical.terminal.shell",
      options = { cwd = dir },
    } } },
  })
  if s == nil then error(err, 0) end
  rex.client.queue("session.select", { session_id = s.session_id })
end

-- pop (tools/pop) opens a project here: rapp dir=/path
rex.action{
  name  = "open_project",
  title = "Open Project",
  args  = { dir = "string" },
  run   = function(ctx, args) open_folder(args.dir) end,
}

rex.action{
  name  = "sessionizer",
  title = "Open Folder as Session…",
  run   = function(ctx, args)
    local r, err = rex.exec({ "find", home, "-mindepth", "1", "-maxdepth", "2", "-type", "d" }, { timeout = 5 })
    if r == nil then error(err, 0) end

    local items = { { id = "/tmp", title = "tmp", subtitle = "/tmp", icon = "folder" } }
    for dir in r.stdout:gmatch("[^\n]+") do
      items[#items + 1] = {
        id       = dir,
        title    = dir:match("([^/]+)$"),
        subtitle = "~" .. dir:sub(#home + 1),
        icon     = "folder",
      }
    end

    local dir = rex.ui.pick{ title = "Folders", placeholder = "Find a folder", items = items }
    if dir == nil then return end
    open_folder(dir)
  end,
}

-- Hyper-key launcher (port of herdr's hgo/hnew): focus the pane running an app, else start it
-- run from aerospace via scripts/rapp, e.g. `rapp cmd=yazi` or `rapp cmd=jellyfin-tui session=Music cwd=~/Music`
local term   = "com.superlogical.terminal"
local shell  = "com.superlogical.terminal.shell"
local shells = { zsh = true, bash = true, fish = true, sh = true }

-- the session the app is showing; Rex only records it in the app's prefs
local function shown_session()
  local r = rex.exec({ "/usr/bin/defaults", "export", "com.superlogical.rex", "-" })
  local b64 = r and r.stdout:match("<key>Workspace%.lastFocusedSession</key>%s*<data>(.-)</data>")
  if not b64 then return nil end
  local d = rex.exec({ "/usr/bin/base64", "-D" }, { stdin = (b64:gsub("%s", "")) })
  return d and d.stdout:match("session:[%w%-]+")
end

-- actions run from the CLI have no session, so attach before touching one
local function attach(sid) rex.call("session.attach", { session_id = sid }) end

local function foreground(sid, block_id)
  local p = rex.block.call(term, "process", { session_id = sid, block_id = block_id })
  return p and p.foreground
end

local function all_sessions()
  local ids = {}
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do ids[#ids + 1] = s.session_id end
  return ids
end

local function session_by_label(label)
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
    if s.label == label then return s.session_id end
  end
end

-- cwd of the focused pane in the session's active tab
local function focused_cwd(sid)
  attach(sid)
  local v = rex.call("session.view", { session_id = sid })
  if not v then return nil end
  for _, w in ipairs(v.windows or {}) do
    if w.window_id == v.active_window_id and w.focused_block_id then
      local f = foreground(sid, w.focused_block_id)
      return f and f.cwd
    end
  end
end

-- first terminal in these sessions whose foreground process passes `want` (and sits in `cwd`, if given)
local function find(sids, want, cwd)
  for _, sid in ipairs(sids) do
    attach(sid)
    for _, b in ipairs((rex.call("session.list_blocks", { session_id = sid }) or {}).blocks or {}) do
      if b.placement == "placed" and b.creator_name == term then
        local f = foreground(sid, b.block_id)
        if f and want(f) and (cwd == nil or f.cwd == cwd) then return sid, b end
      end
    end
  end
end

local function show(sid, b)
  attach(sid)
  rex.call("session.focus_block", { session_id = sid, block_id = b.block_id })
  rex.client.queue("session.select", { session_id = sid, window_id = b.window_id })
end

rex.action{
  name  = "open_app",
  title = "Open App in Terminal",
  args  = { cmd = "string", match = "string?", global = "boolean?", session = "string?", cwd = "string?" },
  run   = function(ctx, args)
    local prog = args.cmd:match("^(%S+)"):match("([^/]+)$")
    local function is_app(f)
      if args.match then return ((f.name or ""):match(args.match) or (f.argv0 or ""):match(args.match)) ~= nil end
      return f.name == prog or f.argv0 == prog
    end
    local function is_idle(f) return shells[(f.name or ""):gsub("^%-", "")] == true end
    local wanted_cwd = args.cwd and (args.cwd:gsub("^~", home))

    -- session-pinned (hgo) or global (hnew -g): one instance anywhere; otherwise per session + cwd
    local target, cwd
    if args.session then
      target, cwd = session_by_label(args.session), wanted_cwd or home
    else
      target = shown_session()
      if not target then error("can't tell which session Rex is showing", 0) end
      cwd = wanted_cwd or focused_cwd(target) or home
    end
    local anywhere = args.global or args.session ~= nil

    local sid, b = find(anywhere and all_sessions() or { target }, is_app, (not anywhere) and cwd or nil)
    if sid then return show(sid, b) end

    -- pinned session doesn't exist yet: create it already running the app
    if not target then
      local s, err = rex.call("session.create", { label = args.session, initial_windows = { { layout = rex.layout.block{
        flavor = shell, options = { cwd = cwd, initial_input = args.cmd .. "\r" },
      } } } })
      if s == nil then error(err, 0) end
      rex.client.queue("session.select", { session_id = s.session_id })
      return
    end

    -- an idle shell (at this cwd, unless pinned) beats another tab
    local _, idle = find({ target }, is_idle, (not args.session) and cwd or nil)
    if idle then
      attach(target)
      rex.block.call(term, "write", { session_id = target, block_id = idle.block_id, data = args.cmd .. "\r" })
      return show(target, idle)
    end

    attach(target)
    local w, err = rex.call("session.new_window", { session_id = target, layout = rex.layout.block{
      flavor = shell, options = { cwd = cwd, initial_input = args.cmd .. "\r" },
    } })
    if w == nil then error(err, 0) end
    rex.client.queue("session.select", { session_id = target, window_id = w.window_id })
  end,
}

-- Leader + a: pick an agent pane, most urgent first (port of herdr's `ha`); idle agents included
local rank = { blocked = 0, error = 1, failed = 1, done = 2, working = 3, idle = 4 }

-- opencode reports working -> idle, never "done"; rex/agent-notify.lua records those finishes until you look
local done_file = home .. "/.local/state/rex/agents-done.json"
local function finished_agents()
  local f = io.open(done_file, "r")
  if not f then return {} end
  local ok, t = pcall(rex.json.decode, f:read("*a"))
  f:close()
  return (ok and type(t) == "table") and t or {}
end

-- every pane with a live agent status, most urgent first
local function collect_agents()
    local finished = finished_agents()
    local found = {}
    for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
      attach(s.session_id)
      local tabs = {}
      for _, w in ipairs((rex.call("session.view", { session_id = s.session_id }) or {}).windows or {}) do
        tabs[w.window_id] = w.label
      end
      for _, b in ipairs((rex.call("session.list_blocks", { session_id = s.session_id }) or {}).blocks or {}) do
        local st = b.placement == "placed"
          and rex.block.call(term, "program_status", { session_id = s.session_id, block_id = b.block_id })
        -- programs that exit without clearing their status leave a stale record; keep only owners still running here
        local live = {}
        local p = st and rex.block.call(term, "process", { session_id = s.session_id, block_id = b.block_id })
        if p and p.foreground then
          live[p.foreground.pid] = true
          for _, a in ipairs(p.ancestors or {}) do live[a.pid] = true end
        end
        -- a pane can hold several records; keep its most urgent one, preferring one with a title
        local best
        for _, r in ipairs(st and st.records or {}) do
          if not (r.owner and r.owner.pid) or live[r.owner.pid] then
            if not best or (rank[r.state] or 5) < (rank[best.state] or 5) or (not best.title and r.title) then best = r end
          end
        end
        if best then
          local state = (best.state == "idle" and finished[b.block_id]) and "done" or best.state
          found[#found + 1] = { sid = s.session_id, block = b, rec = best, state = state,
            where = s.label .. " › " .. (tabs[b.window_id] or "?") }
        end
      end
    end
    table.sort(found, function(x, y)
      local a, c = rank[x.state] or 5, rank[y.state] or 5
      if a ~= c then return a < c end
      return x.where < y.where
    end)
    return found
end

rex.action{
  name  = "agents",
  title = "Jump to Agent…",
  run   = function(ctx, args)
    local found = collect_agents()
    if #found == 0 then error("no agents are running", 0) end

    local items = {}
    for i, f in ipairs(found) do
      items[i] = {
        id       = tostring(i),
        title    = i .. "  " .. (f.rec.effective_app or f.rec.app or "agent") .. "  " .. (f.rec.title or ""),
        subtitle = f.where,
        detail   = f.state,
        icon     = "terminal",
      }
    end

    local pick = rex.ui.pick{ title = "Agents", placeholder = "Find an agent", items = items }
    if pick == nil then return end
    local f = found[tonumber(pick)]
    show(f.sid, f.block)
  end,
}

-- Rex's own picker (centred); the built-in View Activity refuses with "isn't available here right now"
rex.bind("ctrl+space>a", "agents")
rex.bind("ctrl+space>shift+f", "sessionizer")

-- centred-palette session picker; unbound in favour of the built-in top-left one, still in the palette
rex.action{
  name  = "sessions",
  title = "Switch Session…",
  run   = function(ctx, args)
    local here = shown_session()
    local items, ids = {}, {}
    for i, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
      attach(s.session_id)
      local v = rex.call("session.view", { session_id = s.session_id }) or {}
      local n = #(v.windows or {})
      ids[i] = s.session_id
      items[i] = {
        id       = tostring(i),
        title    = i .. "  " .. s.label,
        subtitle = n .. (n == 1 and " tab" or " tabs"),
        detail   = s.session_id == here and "current" or nil,
        icon     = "folder",
      }
    end

    local pick = rex.ui.pick{ title = "Sessions", placeholder = "Find a session", items = items }
    if pick == nil then return end
    rex.client.queue("session.select", { session_id = ids[tonumber(pick)] })
  end,
}

rex.bind("ctrl+space>s", "session.switch")

-- Leader + u: toggle a floating scratch shell per session (adapted from gist abizer/ce462d8b)
-- hiding detaches it instead of closing, so the shell and its scrollback keep running
local SCRATCH = "scratch"
local return_to = {} -- session id -> pane focused when scratch opened

rex.action{
  name  = "scratch_toggle",
  title = "Toggle Scratch Terminal",
  run   = function(ctx, args)
    local listed, err = rex.session.list_blocks{}
    if not listed then error(err, 0) end

    local scratch
    for _, b in ipairs(listed.blocks) do
      if b.label == SCRATCH then scratch = b end
    end

    if scratch and scratch.placement == "placed" then
      rex.session.detach_block{ block_id = scratch.block_id }
      -- detaching focuses the neighbouring pane, not the one we came from
      local back = return_to[ctx.session_id]
      if back then rex.session.focus_block{ block_id = back } end
      return
    end

    local anchor = ctx.block_id
    return_to[ctx.session_id] = anchor
    if not scratch then
      local f = anchor and foreground(ctx.session_id, anchor)
      local created, cerr = rex.session.new_block{
        flavor  = shell,
        label   = SCRATCH,
        options = { cwd = f and f.cwd or home },
      }
      if not created then error(cerr, 0) end
      scratch = created
    end

    -- a detached block can only float from a layout: place it beside the pane, then lift it
    local placed, perr = rex.session.move_block{ block_id = scratch.block_id, anchor_block_id = anchor }
    if not placed then error(perr, 0) end
    local floated, ferr = rex.session.float_block{ block_id = scratch.block_id, bounds = { 0.1, 0.1, 0.8, 0.8 } }
    if not floated then error(ferr, 0) end
    rex.session.focus_block{ block_id = scratch.block_id }
  end,
}

rex.bind("ctrl+space>u", "scratch_toggle")

-- Pressing ctrl+space twice still sends ctrl+space to the program in the terminal
rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })
-- with Karabiner's peek, the second ctrl+space arrives as opt+cmd+t, ctrl+space
rex.bind("ctrl+space>alt+cmd+t>ctrl+space", "pane.send_key", { key = "ctrl+space" })
