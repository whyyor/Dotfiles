-- fzf-lua: replaces telescope (faster in big repos, no extension stack); look ported from the old telescope.lua
local M = {}

local ignore = "-g '!.git' -g '!node_modules'"

function M.setup()
	require("fzf-lua").setup({
		winopts = {
			height = 0.9,
			width = 0.95,
			border = "solid",
			-- just the title pill, no "h"/"i" flag badges next to it
			title_flags = false,
			preview = {
				layout = "horizontal",
				horizontal = "right:50%",
				border = "solid",
				scrollbar = false,
				-- telescope's preview had no line numbers
				winopts = { number = false, relativenumber = false },
			},
		},
		fzf_opts = { ["--layout"] = "reverse", ["--prompt"] = "   ", ["--pointer"] = " " },
		fzf_colors = true,
		-- telescope's plain search prompt instead of the cwd path
		files = { cmd = "rg --files --hidden --sortr=modified " .. ignore, git_icons = false, cwd_prompt = false, prompt = "   " },
		grep = { rg_opts = "--hidden --column --line-number --no-heading --color=always --smart-case " .. ignore },
		buffers = { sort_lastused = true, previewer = false },
		oldfiles = { cwd_only = true, include_current_session = true },
	})

	local hl = vim.api.nvim_set_hl
	hl(0, "FzfLuaNormal", { bg = "#111111" })
	hl(0, "FzfLuaBorder", { fg = "#111111", bg = "#111111" })
	hl(0, "FzfLuaPreviewNormal", { bg = "#111111" })
	hl(0, "FzfLuaPreviewBorder", { fg = "#111111", bg = "#111111" })
	-- Monokai red pill, like gomuks' Chats and herdr's Workspaces
	hl(0, "FzfLuaTitle", { fg = "#fff1f3", bg = "#f92672" })
	hl(0, "FzfLuaPreviewTitle", { fg = "#111111", bg = "#a2d472" })
	hl(0, "FzfLuaCursorLine", { bg = "#333333", fg = "#ffffff" })
end

-- entry points shared by keymaps, the dashboard and the plugin spec
function M.files() require("fzf-lua").files() end
function M.all_files() require("fzf-lua").files({ cmd = "rg --files --hidden --no-ignore -g '!.git'", winopts = { title = " All Files " } }) end
function M.buffers() require("fzf-lua").buffers() end
function M.grep() require("fzf-lua").live_grep() end
function M.history() require("fzf-lua").oldfiles() end
function M.symbols() require("fzf-lua").lsp_document_symbols() end
function M.references() require("fzf-lua").lsp_references() end
function M.implementations() require("fzf-lua").lsp_implementations() end

return M
