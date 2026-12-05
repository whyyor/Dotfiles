-- blink.cmp: replaces nvim-cmp + 6 sources + LuaSnip. Fuzzy matching is a prebuilt Rust binary; snippets from LSP
-- use Neovim's own vim.snippet (there were no custom LuaSnip snippets). Keys/look ported from the old cmp.lua
require("blink.cmp").setup({
	keymap = {
		preset = "none",
		["<C-j>"] = { "select_next", "snippet_forward", "show", "fallback" },
		["<C-k>"] = { "select_prev", "snippet_backward", "fallback" },
		-- Karabiner sends Left Option+j/k as arrow keys
		["<Down>"] = { "select_next", "fallback" },
		["<Up>"] = { "select_prev", "fallback" },
		["<CR>"] = { "accept", "fallback" },
	},
	appearance = {
		-- reuse the CmpItemKind*/CmpItemAbbrMatch colors monokai already defines for nvim-cmp
		use_nvim_cmp_as_default = true,
		kind_icons = {
			Text = "󱄽",
			Method = "",
			Function = "󰆧",
			Constructor = "󰒓",
			Field = "󰜢",
			Variable = "󰫧",
			Class = "",
			Interface = "",
			Module = "",
			Property = "󰜢",
			Unit = "󰑭",
			Value = "󰎠",
			Enum = "",
			Keyword = "󰌆",
			Snippet = "",
			Color = "󰏘",
			File = "󰈙",
			Reference = "󰈇",
			Folder = "󰉋",
			EnumMember = "",
			Constant = "󱊐",
			Struct = "",
			Event = "",
			Operator = "󰆕",
			TypeParameter = "",
		},
	},
	completion = {
		-- like cmp's confirm({ select = true }): the first item is picked, Enter accepts it
		list = { selection = { preselect = true, auto_insert = false } },
		menu = {
			border = "solid",
			scrollbar = false,
			-- cmp's winhighlight: transparent menu, theme's PmenuSel for the picked row
			winhighlight = "Normal:None,FloatBorder:None,CursorLine:PmenuSel,Search:None",
			-- cmp's layout: kind icon + kind, then the word, then [LSP]/[Buffer]/...
			draw = {
				columns = { { "kind_icon", "kind", gap = 1 }, { "label", "label_description", gap = 1 }, { "source_name" } },
				components = {
					source_name = { text = function(ctx) return "[" .. ctx.source_name .. "]" end },
				},
			},
		},
		documentation = {
			auto_show = true,
			window = {
				border = "solid",
				scrollbar = false,
				winhighlight = "Normal:None,FloatBorder:None,CursorLine:None,Search:None",
			},
		},
		ghost_text = { enabled = true },
	},
	-- cmp never had its own signature window or cmdline menu; keep the native wildmenu and K/hover for those
	signature = { enabled = false },
	cmdline = { enabled = false },
	sources = {
		default = { "lsp", "snippets", "buffer", "path" },
		providers = {
			lsp = { name = "LSP" },
			snippets = { name = "Snippet" },
			buffer = { name = "Buffer" },
			path = { name = "Path" },
		},
	},
	fuzzy = { implementation = "prefer_rust_with_warning" },
})
