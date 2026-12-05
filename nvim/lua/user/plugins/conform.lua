-- conform: replaces none-ls + lsp-zero autoformat. prettierd is a long-lived prettier, so saves stop paying
-- a fresh node start each time; filetypes without a formatter here fall back to their LSP (gopls, ruff, clangd...)
local web = { "prettierd", "prettier", stop_after_first = true }

require("conform").setup({
	formatters_by_ft = {
		javascript = web,
		javascriptreact = web,
		typescript = web,
		typescriptreact = web,
		vue = web,
		svelte = web,
		astro = web,
		css = web,
		scss = web,
		less = web,
		html = web,
		json = web,
		jsonc = web,
		yaml = web,
		markdown = web,
		graphql = web,
		handlebars = web,
		-- wiki files are .md, so prettier picks the markdown parser from the name
		vimwiki = web,
		lua = { "stylua" },
	},
	format_on_save = function(buf)
		-- autosave (keymaps.lua) writes as-is; only your own :w formats
		if vim.b[buf].bigfile or vim.g.autosaving then
			return
		end
		return { timeout_ms = 1000, lsp_format = "fallback" }
	end,
})
