vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site")

local wanted = {
	"lua",
	"vim",
	"vimdoc",
	"query",
	"markdown",
	"markdown_inline",
	"bash",
	"json",
	"yaml",
	"html",
	"css",
	"javascript",
	"typescript",
	"tsx",
	"python",
	"go",
	"gomod",
	"gosum",
	"gowork",
	"rust",
	"c",
	"cpp",
}

-- only install what is missing; asking for the whole list kicked off install checks on every start
local have = {}
for _, lang in ipairs(require("nvim-treesitter").get_installed()) do
	have[lang] = true
end
local missing = vim.tbl_filter(function(lang)
	return not have[lang]
end, wanted)
if #missing > 0 then
	require("nvim-treesitter").install(missing)
end

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("user.treesitter", { clear = true }),
	callback = function(args)
		local buf = args.buf
		local filetype = args.match

		local skip = {
			dashboard = true,
			alpha = true,
			NvimTree = true,
			["neo-tree"] = true,
			["neo-tree-popup"] = true,
			TelescopePrompt = true,
			TelescopeResults = true,
			lazy = true,
			mason = true,
			lspinfo = true,
			checkhealth = true,
			help = true,
			qf = true,
			noice = true,
			notify = true,
			trouble = true,
			Outline = true,
			oil = true,
		}
		if skip[filetype] or vim.b[buf].bigfile then
			return
		end

		local lang = vim.treesitter.language.get_lang(filetype) or filetype

		pcall(function()
			vim.treesitter.start(buf, lang)

			vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"

			-- treesitter folds as the fallback; LspAttach swaps in vim.lsp.foldexpr() when the server has folds
			vim.wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
			vim.wo.foldmethod = "expr"
		end)
	end,
})

local ts_select = function(capture)
	return function()
		require("nvim-treesitter-textobjects.select").select_textobject(capture, "textobjects")
	end
end

for _, mode in ipairs({ "x", "o" }) do
	vim.keymap.set(mode, "if", ts_select("@function.inner"), { desc = "Inner function" })
	vim.keymap.set(mode, "af", ts_select("@function.outer"), { desc = "Outer function" })
	vim.keymap.set(mode, "ia", ts_select("@parameter.inner"), { desc = "Inner parameter" })
	vim.keymap.set(mode, "aa", ts_select("@parameter.outer"), { desc = "Outer parameter" })
end

require("ts_context_commentstring").setup({
	enable = true,
})

vim.g.skip_ts_context_commentstring_module = true
