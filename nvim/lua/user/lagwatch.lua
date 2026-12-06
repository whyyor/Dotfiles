-- lagwatch: logs every time Neovim's main loop stalls, with what Lua was running during it and what had just
-- happened. :LagLog opens the log. No entry for a lag you felt = Neovim wasn't blocked (look at Rex/display)
local M = {}

local uv = vim.uv
local log_path = vim.fn.stdpath("state") .. "/lag.log"
local INTERVAL, THRESHOLD = 50, 120 -- ms: the loop coming back THRESHOLD ms late counts as a stall
local MAX_SAMPLES, MAX_EVENTS = 4000, 80

local samples, si = {}, 0 -- ring buffer of profiler samples { t, vm, stack }
local events, ei = {}, 0 -- ring buffer of recent editor events { t, name, detail }

local function now()
	return uv.hrtime() / 1e6
end

local function record_event(name, detail)
	ei = ei % MAX_EVENTS + 1
	events[ei] = { t = now(), name = name, detail = detail }
end

-- LuaJIT's sampling profiler: every 5ms note the running Lua stack and VM state (N/I/C/G/J)
local function start_profiler()
	local ok, profile = pcall(require, "jit.profile")
	if not ok then
		return
	end
	profile.start("i5", function(thread, _, vmstate)
		si = si % MAX_SAMPLES + 1
		samples[si] = { t = now(), vm = vmstate, stack = profile.dumpstack(thread, "l <- ", 5) }
	end)
end

local vm_names = { N = "native/JIT", I = "interpreted Lua", C = "C function", G = "garbage collection", J = "JIT compiler" }

local function report(from, to)
	local ms = to - from
	-- what Lua was doing during the stall
	local stacks, vms, n = {}, {}, 0
	for _, s in pairs(samples) do
		if s.t >= from and s.t <= to then
			n = n + 1
			stacks[s.stack] = (stacks[s.stack] or 0) + 1
			vms[s.vm] = (vms[s.vm] or 0) + 1
		end
	end
	local top = {}
	for stack, c in pairs(stacks) do
		top[#top + 1] = { stack = stack, c = c }
	end
	table.sort(top, function(a, b)
		return a.c > b.c
	end)

	-- what had just happened (1s before the stall until its end)
	local recent = {}
	for _, e in pairs(events) do
		if e.t >= from - 1000 and e.t <= to then
			recent[#recent + 1] = e
		end
	end
	table.sort(recent, function(a, b)
		return a.t < b.t
	end)

	local buf = vim.api.nvim_get_current_buf()
	local lsp = {}
	for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
		lsp[#lsp + 1] = c.name .. "(" .. vim.tbl_count(c.requests or {}) .. " pending)"
	end

	local out = {
		string.format(
			"%s  STALL %d ms  mode=%s  file=%s  lines=%d  lsp=%s",
			os.date("%Y-%m-%d %H:%M:%S"),
			ms,
			vim.api.nvim_get_mode().mode,
			vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":~:."),
			vim.api.nvim_buf_line_count(buf),
			#lsp > 0 and table.concat(lsp, ",") or "none"
		),
	}
	if n == 0 then
		out[#out + 1] = "  lua samples: none -> blocked outside Lua (redraw, regex/syntax, a synchronous system call, the terminal)"
	else
		local vm_parts = {}
		for k, c in pairs(vms) do
			vm_parts[#vm_parts + 1] = string.format("%s %d%%", vm_names[k] or k, c * 100 / n)
		end
		out[#out + 1] = "  lua was: " .. table.concat(vm_parts, ", ")
		for i = 1, math.min(5, #top) do
			out[#out + 1] = string.format("  %3d%%  %s", top[i].c * 100 / n, top[i].stack)
		end
	end
	if #recent > 0 then
		local parts = {}
		for _, e in ipairs(recent) do
			parts[#parts + 1] = string.format("%+dms %s%s", e.t - from, e.name, e.detail and ("(" .. e.detail .. ")") or "")
		end
		out[#out + 1] = "  just before: " .. table.concat(parts, "  ")
	end

	local f = io.open(log_path, "a")
	if f then
		f:write(table.concat(out, "\n") .. "\n\n")
		f:close()
	end
end

function M.start()
	start_profiler()

	-- editor events worth knowing about when a stall follows them
	local group = vim.api.nvim_create_augroup("user.lagwatch", { clear = true })
	for _, ev in ipairs({
		"InsertLeave",
		"TextChanged",
		"BufWritePre",
		"BufWritePost",
		"BufEnter",
		"FocusGained",
		"VimResized",
		"DiagnosticChanged",
		"LspAttach",
		"LspProgress",
		"CursorHold",
	}) do
		vim.api.nvim_create_autocmd(ev, {
			group = group,
			callback = function(args)
				record_event(ev, ev == "LspProgress" and args.data and args.data.client_id or nil)
			end,
		})
	end

	-- the stall detector: a timer that should tick every INTERVAL ms
	local timer = uv.new_timer()
	local last = now()
	timer:start(INTERVAL, INTERVAL, function()
		local t = now()
		local late = t - last - INTERVAL
		last = t
		if late > THRESHOLD then
			local from, to = t - late - INTERVAL, t
			vim.schedule(function()
				report(from, to)
			end)
		end
	end)

	vim.api.nvim_create_user_command("LagLog", function()
		vim.cmd("edit " .. vim.fn.fnameescape(log_path))
		vim.cmd("normal! G")
	end, { desc = "Open the lag log" })
end

return M
