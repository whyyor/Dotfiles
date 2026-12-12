-- What lsp-zero used to do, with plain Neovim APIs: its default keys (only where nothing else is mapped, like
-- its preserve_mappings), sign text. Floats stay borderless (lsp-zero's border never applied on 0.11+). Formatting is conform; word highlight is illuminate

vim.api.nvim_create_autocmd("LspAttach", {
	group = vim.api.nvim_create_augroup("user.lsp.attach", { clear = true }),
	callback = function(args)
		local buf = args.buf
		local client = vim.lsp.get_client_by_id(args.data.client_id)

		-- big files get no LSP (see options.lua)
		if vim.b[buf].bigfile and client then
			vim.schedule(function() vim.lsp.buf_detach_client(buf, client.id) end)
			return
		end

		local function map(lhs, rhs, desc)
			if vim.fn.mapcheck(lhs, "n") == "" then
				vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc })
			end
		end
		map("gD", vim.lsp.buf.declaration, "Declaration")
		map("go", vim.lsp.buf.type_definition, "Type definition")
		map("gl", vim.diagnostic.open_float, "Line diagnostics")
		map("<F2>", vim.lsp.buf.rename, "Rename")
		map("<F3>", function() require("conform").format({ async = true, lsp_format = "fallback" }) end, "Format")
		map("<F4>", vim.lsp.buf.code_action, "Code action")

		-- folds from the server when it offers them; options.lua falls back to treesitter
		if client and client:supports_method("textDocument/foldingRange") then
			local win = vim.api.nvim_get_current_win()
			vim.wo[win][0].foldexpr = "v:lua.vim.lsp.foldexpr()"
		end
	end,
})

-- tell every server what blink.cmp can do (snippets, resolve...); lsp-zero used to fill this in from nvim-cmp
vim.lsp.config("*", { capabilities = require("blink.cmp").get_lsp_capabilities() })

-- Setup Mason to automatically install LSP servers
require("mason").setup()

require("mason-lspconfig").setup({
	automatic_installation = true, -- Automatically install LSP servers.
	ensure_installed = {
		"cssls",
		"dockerls",
		"html",
		"eslint",
		"emmet_ls",
		"gopls",
		"jsonls",
		"lua_ls",
		"prismals",
		"basedpyright",
		"ruff",
		"ts_ls",
		"tailwindcss",
	},
	-- Prevent duplicate Python servers if these are ever reinstalled
	-- stylua is a formatter (conform runs it); its LSP mode would be one more server per lua buffer
	automatic_enable = { exclude = { "pyright", "pylsp", "stylua" } },
})

-- Non-LSP Mason tools (mason-lspconfig only handles servers)
local registry = require("mason-registry")
registry.refresh(function()
	-- prettierd + stylua feed conform (format on save); debugpy feeds nvim-dap
	for _, name in ipairs({ "debugpy", "prettierd", "stylua" }) do
		local ok, pkg = pcall(registry.get_package, name)
		if ok and not pkg:is_installed() then
			pkg:install()
		end
	end
end)

require("user/plugins/lsp/html")
-- Use vpn if they don't install for some reason

-- NOTE: formatting on save is conform's (plugins/conform.lua), on BufWritePre so the file on disk is formatted.

-- Diagnostic configuration; sign text is what lsp-zero's ui() set (sign_define no longer drives diagnostics)
vim.diagnostic.config({
	virtual_text = true,
	underline = false,
	float = {
		source = true,
	},
	signs = {
		text = {
			[vim.diagnostic.severity.ERROR] = "✘",
			[vim.diagnostic.severity.WARN] = "▲",
			[vim.diagnostic.severity.HINT] = "⚑",
			[vim.diagnostic.severity.INFO] = "»",
		},
	},
})

-- INFO: Configure language servers here
-- setup ts-server for all sorts of languages
vim.lsp.config.ts_ls = {
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = false
		client.server_capabilities.documentRangeFormattingProvider = false
	end,
}

-- setup json for all sorts of languages
vim.lsp.config.jsonls = {
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = false
		client.server_capabilities.documentRangeFormattingProvider = false
	end,
}

vim.lsp.config.lua_ls = {
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = false
		client.server_capabilities.documentRangeFormattingProvider = false
	end,
}

-- Python: basedpyright owns types/completion/hover, ruff owns lint/format/imports
vim.lsp.config.basedpyright = {
	before_init = function(_, config)
		local root = config.root_dir or vim.fn.getcwd()
		config.settings.python = vim.tbl_extend("force", config.settings.python or {}, {
			pythonPath = require("user.python").path(root),
		})
	end,
	settings = {
		basedpyright = {
			disableOrganizeImports = true,
			analysis = {
				typeCheckingMode = "standard",
				autoSearchPaths = true,
				useLibraryCodeForTypes = true,
				diagnosticMode = "openFilesOnly",
				autoImportCompletions = true,
				inlayHints = {
					variableTypes = true,
					callArgumentNames = true,
					functionReturnTypes = true,
				},
			},
		},
	},
}

vim.lsp.config.ruff = {
	init_options = {
		settings = {
			lint = { extendSelect = { "I" } },
		},
	},
	on_init = function(client)
		client.server_capabilities.hoverProvider = false
	end,
}

vim.api.nvim_create_autocmd("BufWritePre", {
	pattern = "*.py",
	group = vim.api.nvim_create_augroup("user.python.imports", { clear = true }),
	callback = function(args)
		if vim.g.autosaving then
			return
		end
		local client = vim.lsp.get_clients({ bufnr = args.buf, name = "ruff" })[1]
		if not client then
			return
		end
		local params = vim.lsp.util.make_range_params(0, client.offset_encoding)
		params.context = { only = { "source.organizeImports.ruff" }, diagnostics = {} }
		local res = client:request_sync("textDocument/codeAction", params, 1000, args.buf)
		for _, action in ipairs(res and res.result or {}) do
			-- ruff returns lazy actions; fetch the edit via codeAction/resolve
			if not action.edit and action.data then
				local resolved = client:request_sync("codeAction/resolve", action, 1000, args.buf)
				action = resolved and resolved.result or action
			end
			if action.edit then
				vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
			end
		end
	end,
})

vim.lsp.config.dockerls = {
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = true
		client.server_capabilities.documentRangeFormattingProvider = true
	end,
}

vim.lsp.config.nil_ls = {
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = true
		client.server_capabilities.documentRangeFormattingProvider = true
	end,
}

vim.lsp.config.clangd = {
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = true
		client.server_capabilities.documentRangeFormattingProvider = true
	end,
}

-- gopls owns Go formatting: plain gofmt + organizeImports, no null-ls needed
vim.lsp.config.gopls = {
	settings = {
		gopls = {
			-- plain gofmt like the repos use; gofumpt re-wrapped untouched code on every save
			gofumpt = false,
			-- tuimessenger (mautrix) needs these to type-check; harmless for other projects
			buildFlags = { "-tags=goolm,sqlite_fts5" },
			staticcheck = true,
			completeUnimported = true,
			usePlaceholders = true,
			analyses = {
				unusedparams = true,
				unusedwrite = true,
				nilness = true,
				useany = true,
			},
			hints = {
				assignVariableTypes = true,
				compositeLiteralFields = true,
				parameterNames = true,
				rangeVariableTypes = true,
			},
		},
	},
	on_init = function(client)
		client.server_capabilities.documentFormattingProvider = true
		client.server_capabilities.documentRangeFormattingProvider = true
	end,
}

-- Must run before formatting; synchronous so it cannot race the write
vim.api.nvim_create_autocmd("BufWritePre", {
	pattern = "*.go",
	group = vim.api.nvim_create_augroup("user.go.imports", { clear = true }),
	callback = function(args)
		if vim.g.autosaving then
			return
		end
		local params = vim.lsp.util.make_range_params(0, "utf-8")
		params.context = { only = { "source.organizeImports" }, diagnostics = {} }
		local res = vim.lsp.buf_request_sync(args.buf, "textDocument/codeAction", params, 1000)
		for cid, r in pairs(res or {}) do
			for _, action in pairs(r.result or {}) do
				if action.edit then
					vim.lsp.util.apply_workspace_edit(action.edit, "utf-8")
				elseif action.command then
					local client = vim.lsp.get_client_by_id(cid)
					if client then
						client:exec_cmd(action.command, { bufnr = args.buf })
					end
				end
			end
		end
	end,
})
