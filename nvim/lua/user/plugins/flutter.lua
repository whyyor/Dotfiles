-- puro keeps pub cache here; flutter-tools only knows ~/.pub-cache
if not vim.env.PUB_CACHE or vim.env.PUB_CACHE == "" then
	vim.env.PUB_CACHE = vim.fn.expand("~/.puro/shared/pub_cache")
end

-- treat puro SDK/pub-cache files as deps so they reuse the existing server
local p = require("flutter-tools.utils.path")
local is_dep = p.is_flutter_dependency_path
p.is_flutter_dependency_path = function(f)
	return is_dep(f) or (f ~= nil and f:find("/.puro/", 1, true) ~= nil)
end

local sdk = vim.fn.resolve(vim.fn.fnamemodify(vim.fn.exepath("flutter"), ":h")) .. "/cache/dart-sdk"

require("flutter-tools").setup({
	widget_guides = { enabled = false },
	closing_tags = { enabled = true },
	lsp = {
		-- run analysis server directly so VM flags apply; cap old-gen heap (MB)
		cmd = {
			sdk .. "/bin/dart",
			"--old_gen_heap_size=1536",
			sdk .. "/bin/snapshots/analysis_server.dart.snapshot",
			"--lsp",
			"--client-id=neovim",
		},
		init_options = {
			outline = false,
			flutterOutline = false,
		},
		settings = {
			showTodos = false,
			completeFunctionCalls = true,
			documentation = "summary",
		},
	},
})
