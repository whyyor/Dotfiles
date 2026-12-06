vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.softtabstop = 4

vim.opt.smartindent = true

vim.opt.wrap = false

vim.opt.number = true
vim.opt.relativenumber = true

-- Remove all the separators and decrease length
vim.opt.numberwidth = 1
vim.opt.fillchars = {
	horiz = " ",
	horizup = " ",
	horizdown = " ",
	vert = " ",
	vertleft = " ",
	vertright = " ",
	verthoriz = " ",
}

vim.opt.wildmode =
"longest:full,full"                    -- complete the longest common match, and allow tabbing the results to fully complete them
vim.opt.completeopt = "menuone,longest,preview"

vim.opt.title = true
vim.opt.mouse = "a" -- enable mouse for all modes

vim.opt.termguicolors = true

vim.opt.spell = false

vim.opt.ignorecase = true
vim.opt.smartcase = true                -- it becomes cases sensitive if we put in capital letters

vim.opt.list = true                     -- enable the below listchars
vim.opt.listchars = { tab = "▸ ", trail = "·" }
vim.opt.fillchars:append({ eob = " " }) -- remove the ~ from end of buffer

vim.opt.splitbelow = true
vim.opt.splitright = true

vim.opt.scrolloff = 16
vim.opt.sidescrolloff = 16

-- System clipboard. Naming the provider skips the slow detection on macOS (neovim#8631), and setting the option
-- after startup keeps it off the startup path
vim.g.clipboard = {
	name = "pbcopy",
	copy = { ["+"] = "pbcopy", ["*"] = "pbcopy" },
	paste = { ["+"] = "pbpaste", ["*"] = "pbpaste" },
	cache_enabled = 0,
}
vim.schedule(function()
	vim.opt.clipboard = "unnamedplus"
end)

-- Folding without nvim-ufo: LSP folds when the server has them (lspconfig.lua), treesitter otherwise
-- (treesitter.lua). Everything open by default
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.opt.foldenable = true
vim.opt.foldtext = ""
-- statuscol's old look: signs, then the line number right-aligned (current line too), no fold column;
-- windows with numbers off (pickers, terminals, dashboard) show none, like statuscol did
vim.opt.statuscolumn = "%s%=%{&nu || &rnu ? (&rnu && v:relnum ? v:relnum : v:lnum) . ' ' : ''}"
-- ufo left folded lines blank after the text instead of filling them with dots
vim.opt.fillchars:append({ fold = " " })

-- Big files (logs, generated code): no treesitter, LSP, folds or undo history, the usual sources of hangs
vim.api.nvim_create_autocmd("BufReadPre", {
	group = vim.api.nvim_create_augroup("user.bigfile", { clear = true }),
	callback = function(args)
		local ok, stat = pcall(vim.uv.fs_stat, args.match)
		if ok and stat and stat.size > 1.5 * 1024 * 1024 then
			vim.b[args.buf].bigfile = true
			vim.opt_local.foldmethod = "manual"
			vim.opt_local.undofile = false
			vim.opt_local.swapfile = false
		end
	end,
})

-- jump to where you left off when reopening a file (was vim-lastplace)
vim.api.nvim_create_autocmd("BufReadPost", {
	group = vim.api.nvim_create_augroup("user.lastplace", { clear = true }),
	callback = function(args)
		if vim.tbl_contains({ "gitcommit", "gitrebase" }, vim.bo[args.buf].filetype) then
			return
		end
		local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
		if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(args.buf) then
			pcall(vim.api.nvim_win_set_cursor, 0, mark)
		end
	end,
})

-- create missing parent folders on save (was vim-heritage); skips oil://, fugitive:// and other non-files
vim.api.nvim_create_autocmd("BufWritePre", {
	group = vim.api.nvim_create_augroup("user.mkdir", { clear = true }),
	callback = function(args)
		if args.match:match("^%w%w+:[\\/][\\/]") then
			return
		end
		vim.fn.mkdir(vim.fn.fnamemodify(vim.uv.fs_realpath(args.match) or args.match, ":p:h"), "p")
	end,
})

-- .arb (Flutter translations) are JSON; used to live in the none-ls config
vim.filetype.add({ extension = { arb = "json" } })

vim.opt.confirm = true            -- ask for confirmation instead of erroring

vim.opt.signcolumn = "yes:2"

vim.o.cmdheight = 0

-- one global statusline from the start, so nothing flashes per-window bars before lualine loads
vim.o.laststatus = 3

vim.opt.undofile = true       -- persistent undo
vim.opt.backup = true         -- automatically save a backup file
vim.opt.backupdir:remove(".") -- keep backups out of the current directory

vim.opt.showmode = false

-- INFO: Sets up transparency
local function setup_transparency()
	local highlights = {
		"Normal",
		"NormalFloat",
		"NormalNC",
		"Pmenu",
		"PmenuSbar",
		"PmenuThumb",
		"LineNr",
		"CursorLineNr",
		"Folded",
		"NonText",
		"SpecialKey",
		"VertSplit",
		"WinSeparator",
		"SignColumn",
		"EndOfBuffer",
		"TablineFill",
		"StatusLine",
		"StatusLineNC",
		"MsgArea",
		"MsgSeparator",
		-- Lualine specific highlights
		"lualine_c_normal",
		"lualine_c_inactive",
		"lualine_c_insert",
		"lualine_c_visual",
		"lualine_c_replace",
		"lualine_c_command",
		"lualine_c_terminal",
	}

	for _, name in pairs(highlights) do
		vim.cmd.highlight(name .. " guibg=NONE ctermbg=NONE")
	end

	-- Force lualine highlights to be transparent
	vim.cmd([[
		highlight! link LualineSeparator Normal
		highlight LualineSeparator guibg=NONE guifg=NONE ctermbg=NONE ctermfg=NONE
	]])
end

-- Set up transparency on ColorScheme events
vim.api.nvim_create_autocmd("ColorScheme", {
	callback = setup_transparency,
})

-- Also set up transparency immediately
vim.api.nvim_create_autocmd("VimEnter", {
	callback = function()
		-- Delay to ensure lualine is loaded
		vim.defer_fn(setup_transparency, 100)
	end,
})

-- Additional autocmd for when lualine refreshes
vim.api.nvim_create_autocmd("User", {
	pattern = "LualineRefresh",
	callback = setup_transparency,
})
