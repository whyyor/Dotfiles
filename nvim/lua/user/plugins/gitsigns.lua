-- gitsigns: replaces vgit; diffs run in-process and async, only for drawn lines. Same keys as the old vgit setup
local gs = require("gitsigns")

gs.setup({
	signs = {
		add = { text = "│" },
		change = { text = "│" },
		delete = { text = "│" },
		topdelete = { text = "│" },
		changedelete = { text = "│" },
	},
	attach_to_untracked = false,
	-- vgit didn't draw staged lines differently
	signs_staged_enable = false,
	-- vgit's live blame: author, time and message at the end of the current line
	current_line_blame = true,
	current_line_blame_opts = { delay = 300 },
	current_line_blame_formatter = "<author> • <author_time:%R> • <summary>",
	-- no borders anywhere: the hunk preview (gp) is a plain box like the other floats
	preview_config = { border = "none" },
	-- vgit mapped these globally, so in git files they took over gr/gs (LSP references stays on gr elsewhere)
	on_attach = function(buf)
		local map = function(lhs, rhs, desc)
			vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc })
		end
		map("]h", function() gs.nav_hunk("next") end, "Next hunk")
		map("[h", function() gs.nav_hunk("prev") end, "Prev hunk")
		map("gs", gs.stage_hunk, "Stage hunk")
		map("gr", gs.reset_hunk, "Reset hunk")
		map("gp", gs.preview_hunk, "Preview hunk")
		map("gb", function() gs.blame_line({ full = true }) end, "Blame line")
		map("gf", gs.diffthis, "Diff buffer")
		map("gh", "<cmd>LazyGitFilterCurrentFile<CR>", "File history")
		map("gu", gs.reset_buffer, "Reset buffer")
		map("gl", function() gs.setqflist("all") end, "Project hunks")
		map("gx", gs.preview_hunk_inline, "Inline hunk diff")
	end,
})

local hl = vim.api.nvim_set_hl
hl(0, "GitSignsAdd", { fg = "#acd385" })
hl(0, "GitSignsChange", { fg = "#D7D7D7" })
hl(0, "GitSignsDelete", { fg = "#f65a81" })
-- vgit drew its live blame with Comment
hl(0, "GitSignsCurrentLineBlame", { link = "Comment" })
