local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
	vim.fn.system({
		"git",
		"clone",
		"--filter=blob:none",
		"https://github.com/folke/lazy.nvim.git",
		"--branch=stable", -- latest stable release
		lazypath,
	})
end
vim.opt.rtp:prepend(lazypath)

-- the wiki lives here; vimwiki loads when a file in it opens
local wiki = vim.fn.expand("~/notes")

require("lazy").setup({
	{
		"tanvirtin/monokai.nvim",
		config = function()
			require("user/plugins/monokai")
		end,
	},

	{ "tpope/vim-commentary", event = "VeryLazy" },

	-- Add, change, and delete surrounding text.
	-- ys means you surround so usage will be ysiw"" to surround a word
	-- `cs'"` will change surrounding to "" and cs means change surround
	-- ds means delete su
	-- Even works with html and shit. Refer to docs for more
	{ "tpope/vim-surround", event = "VeryLazy" },

	-- Useful commands like :Rename and :SudoWrite.
	{
		"tpope/vim-eunuch",
		cmd = { "Remove", "Delete", "Move", "Rename", "Copy", "Duplicate", "Chmod", "Mkdir", "Cfind", "Clocate", "Lfind", "Llocate", "SudoEdit", "SudoWrite", "Wall", "W" },
	},

	-- Pairs of handy bracket mappings, like [b and ]b.
	{ "tpope/vim-unimpaired", event = "VeryLazy" },

	-- Indent autodetection with editorconfig support.
	{ "tpope/vim-sleuth", event = { "BufReadPre", "BufNewFile" } },

	-- Allow plugins to enable repeating of commands.
	{ "tpope/vim-repeat", event = "VeryLazy" },

	-- DAP - Helps debug application
	{
		"mfussenegger/nvim-dap",
		dependencies = {
			"rcarriga/nvim-dap-ui",
			"nvim-neotest/nvim-nio",
			"mfussenegger/nvim-dap-python",
		},
		config = function()
			require("user/plugins/dap")
		end,
		-- stylua: ignore
		keys = {
			{ "<leader>db", function() require("dap").toggle_breakpoint() end, desc = "Debug: toggle breakpoint" },
			{ "<leader>dB", function() require("dap").set_breakpoint(vim.fn.input("Condition: ")) end, desc = "Debug: conditional breakpoint" },
			{ "<leader>dc", function() require("dap").continue() end, desc = "Debug: start/continue" },
			{ "<leader>di", function() require("dap").step_into() end, desc = "Debug: step into" },
			{ "<leader>do", function() require("dap").step_over() end, desc = "Debug: step over" },
			{ "<leader>dO", function() require("dap").step_out() end, desc = "Debug: step out" },
			{ "<leader>dr", function() require("dap").repl.toggle() end, desc = "Debug: toggle REPL" },
			{ "<leader>dx", function() require("dap").terminate() end, desc = "Debug: terminate" },
			{ "<leader>du", function() require("dapui").toggle() end, desc = "Debug: toggle UI" },
			{ "<leader>dt", function() require("dap-python").test_method() end, desc = "Debug: test under cursor" },
			{ "<leader>dT", function() require("dap-python").test_class() end, desc = "Debug: test class" },
		},
	},

	-- Navigate seamlessly between Vim windows and Tmux panes.
	{ "christoomey/vim-tmux-navigator", event = "VeryLazy" },

	-- Jump to the last location when opening a file.
	{ "farmergreg/vim-lastplace", event = "BufReadPre" },

	-- Enable * searching with visually selected text.
	{ "nelstrom/vim-visual-star-search", event = "VeryLazy" },

	-- Automatically create parent dirs when saving.
	{ "jessarcher/vim-heritage", event = "VeryLazy" },

	-- Highlight words selected; skips huge files so it never stalls them
	{
		"RRethy/vim-illuminate",
		event = { "BufReadPost", "BufNewFile" },
		config = function()
			require("illuminate").configure({ large_file_cutoff = 5000, delay = 150 })
		end,
	},

	-- Text objects for HTML attributes
	{
		"whatyouhide/vim-textobj-xmlattr",
		dependencies = "kana/vim-textobj-user",
		ft = { "html", "htmldjango", "xml", "javascriptreact", "typescriptreact", "vue", "svelte", "astro" },
	},

	-- Automatically set the working directory to the project root.
	{
		"airblade/vim-rooter",
		init = function()
			-- Instead of this running every time we open a file, we'll just run it once when Vim starts.
			vim.g.rooter_manual_only = 1
		end,
		cmd = "Rooter",
	},

	-- Automatically add closing
	{
		"windwp/nvim-autopairs",
		event = "InsertEnter",
		config = function()
			require("nvim-autopairs").setup()
		end,
	},

	-- All closing buffers without closing the split
	{
		"famiu/bufdelete.nvim",
		cmd = { "Bdelete", "Bwipeout" },
	},

	-- Split arrays and methods onto multiple lines, or join them back up.
	-- we use keys `gS` to split and `gJ` to join backup
	{
		"AndrewRadev/splitjoin.vim",
		keys = { "gS", "gJ" },
		init = function()
			vim.g.splitjoin_html_attributes_bracket_on_new_line = 1
			vim.g.splitjoin_trailing_comma = 1
			vim.g.splitjoin_php_method_chain_full = 1
		end,
	},

	-- Automatically fix indentation when pasting code.
	{
		"sickill/vim-pasta",
		event = "VeryLazy",
		init = function()
			vim.g.pasta_disabled_filetypes = { "fugitive" }
		end,
	},

	-- Fuzzy finder (replaced telescope + its five extensions)
	{
		"ibhagwan/fzf-lua",
		dependencies = { "nvim-tree/nvim-web-devicons" },
		cmd = "FzfLua",
		-- stylua: ignore
		keys = {
			{ "<leader>f", function() require("user.plugins.fzf").files() end, desc = "Find files" },
			{ "<leader>F", function() require("user.plugins.fzf").all_files() end, desc = "Find all files" },
			{ "<leader>b", function() require("user.plugins.fzf").buffers() end, desc = "Show buffers" },
			{ "<leader>g", function() require("user.plugins.fzf").grep() end, desc = "Live grep" },
			{ "<leader>h", function() require("user.plugins.fzf").history() end, desc = "File history" },
			{ "<leader>ws", function() require("user.plugins.fzf").symbols() end, desc = "Document symbols" },
		},
		-- code actions and other vim.ui.select callers open in fzf-lua, loading it on first use
		init = function()
			vim.ui.select = function(...)
				require("lazy").load({ plugins = { "fzf-lua" } })
				-- telescope's ui-select was a small dropdown, not the full picker
				require("fzf-lua").register_ui_select({ winopts = { height = 0.4, width = 0.5, preview = { hidden = true } } })
				return vim.ui.select(...)
			end
		end,
		config = function()
			require("user.plugins.fzf").setup()
		end,
	},

	{
		"stevearc/oil.nvim",
		config = function()
			require("user/plugins/oil")
		end,
		dependencies = { { "nvim-mini/mini.icons", opts = {} } },
		lazy = false,
	},

	-- A Status line.
	{
		"nvim-lualine/lualine.nvim",
		event = "VeryLazy",
		dependencies = "nvim-tree/nvim-web-devicons",
		config = function()
			require("user/plugins/lualine")
		end,
	},

	-- Add a dashboard.
	{
		"glepnir/dashboard-nvim",
		event = "VimEnter",
		config = function()
			require("user/plugins/dashboard")
		end,
	},

	-- Lazygit (used to load only as a telescope dependency, so <leader>l waited for telescope)
	{
		"kdheepak/lazygit.nvim",
		cmd = { "LazyGit", "LazyGitCurrentFile", "LazyGitFilter", "LazyGitFilterCurrentFile" },
		keys = { { "<leader>l", "<cmd>LazyGit<CR>", desc = "Open LazyGit" } },
		dependencies = {
			"nvim-lua/plenary.nvim",
		},
		config = function()
			require("user/plugins/lazygit")
		end,
	},

	--- Floating terminal.
	{
		"voldikss/vim-floaterm",
		event = "VeryLazy",
		config = function()
			require("user/plugins/floaterm")
		end,
	},

	-- Improved syntax highlighting
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		lazy = false,
		build = ":TSUpdate",
		dependencies = {
			"JoosepAlviste/nvim-ts-context-commentstring",
			{
				"nvim-treesitter/nvim-treesitter-textobjects",
				branch = "main",
			},
		},
		config = function()
			require("user/plugins/treesitter")
		end,
	},

	-- Language Server Protocol (lsp-zero dropped: its keys/signs/borders live in lspconfig.lua now)
	{
		"neovim/nvim-lspconfig",
		event = { "BufReadPre", "BufNewFile" },
		dependencies = {
			"williamboman/mason.nvim",
			"williamboman/mason-lspconfig.nvim",
			"b0o/schemastore.nvim",
		},
		config = function()
			require("user/plugins/lspconfig")
		end,
	},

	{ "williamboman/mason.nvim", cmd = "Mason" },

	-- Format on save (replaced none-ls + mason-null-ls + lsp-zero autoformat)
	{
		"stevearc/conform.nvim",
		event = "BufWritePre",
		cmd = "ConformInfo",
		config = function()
			require("user/plugins/conform")
		end,
	},

	-- Completion (replaced nvim-cmp, its 6 sources, LuaSnip and lspkind); version pin pulls the prebuilt Rust fuzzy
	{
		"saghen/blink.cmp",
		version = "1.*",
		event = "InsertEnter",
		config = function()
			require("user/plugins/blink")
		end,
	},

	-- Git signs and hunk actions (replaced vgit)
	{
		"lewis6991/gitsigns.nvim",
		event = { "BufReadPre", "BufNewFile" },
		config = function()
			require("user/plugins/gitsigns")
		end,
	},

	-- TODO Comments
	{
		"folke/todo-comments.nvim",
		event = { "BufReadPost", "BufNewFile" },
		dependencies = { "nvim-lua/plenary.nvim" },
		config = function()
			require("user/plugins/todo-comments")
		end,
	},

	-- Trouble to toggle diagnostics at bottom
	{
		"folke/trouble.nvim",
		cmd = "Trouble",
		keys = { "<leader>pp" },
		dependencies = { "nvim-tree/nvim-web-devicons" },
		config = function()
			require("user/plugins/trouble")
		end,
	},

	-- Harpoon
	{
		"ThePrimeagen/harpoon",
		event = "VeryLazy",
		branch = "harpoon2",
		dependencies = { "nvim-lua/plenary.nvim" },
		config = function()
			require("user/plugins/harpoon")
		end,
	},

	--- Flash
	{
		"folke/flash.nvim",
		opts = {},
		-- stylua: ignore
		keys = {
			{ "s",     mode = { "n", "x", "o" }, function() require("flash").jump() end,              desc = "Flash" },
			{ "S",     mode = { "n", "x", "o" }, function() require("flash").treesitter() end,        desc = "Flash Treesitter" },
			{ "r",     mode = "o",               function() require("flash").remote() end,            desc = "Remote Flash" },
			{ "R",     mode = { "o", "x" },      function() require("flash").treesitter_search() end, desc = "Treesitter Search" },
			{ "<c-s>", mode = { "c" },           function() require("flash").toggle() end,            desc = "Toggle Flash Search" },
		},
	},

	----------------------------- Languages ---------------------------------

	-- Flutter - for some reason savings gives error
	-- Workaround - edit a dart file go to another buffer and come back to previous buffer
	{
		"akinsho/flutter-tools.nvim",
		ft = "dart",
		dependencies = { "nvim-lua/plenary.nvim", "reisub0/hot-reload.vim" },
		config = function()
			require("user/plugins/flutter")
		end,
	},

	-- Prisma
	{ "prisma/vim-prisma", ft = "prisma" },

	-- Smooth scrolling; loads on the first scroll key instead of at startup
	{
		"karb94/neoscroll.nvim",
		keys = { "<C-u>", "<C-d>", "<C-b>", "<C-f>", "<C-y>", "<C-e>", "zt", "zz", "zb" },
		opts = {},
	},

	-- Leetcode
	{
		"kawre/leetcode.nvim",
		cmd = "Leet",
		build = ":TSUpdate html",
		dependencies = {
			"nvim-lua/plenary.nvim",
			"MunifTanjim/nui.nvim",
		},
		opts = {
			lang = "cpp",
		},
	},

	----------------------------- Vim Wiki ---------------------------------
	{
		"vimwiki/vimwiki",
		-- loads for files in the wiki, or its index keys; init still sets its globals at startup
		event = { "BufReadPre " .. wiki .. "/*", "BufNewFile " .. wiki .. "/*" },
		cmd = { "VimwikiIndex", "VimwikiTabIndex", "VimwikiDiaryIndex", "VimwikiMakeDiaryNote" },
		keys = { "<leader>ww", "<leader>wt", "<leader>wi", "<leader>w<leader>w" },
		init = function()
			require("user.plugins.vimwiki").setup()
		end,
	},

	-- For pasting images
	{
		-- Not using original clipboard-image due to check-health bug
		-- "ekickx/clipboard-image.nvim",
		"dfendr/clipboard-image.nvim",
		cmd = "PasteImg",
		config = function()
			require("user/plugins/clipboard-image")
		end,
	},

	{
		"OXY2DEV/markview.nvim",
		ft = { "markdown", "quarto", "rmd", "vimwiki" },
		config = function()
			require("user/plugins/markdown")
		end,
		dependencies = {
			"nvim-treesitter/nvim-treesitter",
			"nvim-tree/nvim-web-devicons",
		},
	},
}, {
	performance = {
		rtp = {
			-- built-ins this config never uses; oil replaces netrw
			disabled_plugins = { "gzip", "netrwPlugin", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
		},
	},
	change_detection = { notify = false },
})
