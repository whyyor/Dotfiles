local dashboard = require("dashboard")
dashboard.setup({
	theme = "doom",
	config = {
		header = {
			"",
			"",
			"",
			"",
			"",
			" |\\__/,|   (`\\ ",
			" |_ _  |.--.) )",
			" ( T   )     / ",
			"(((^_(((/(((_/ ",
			"",
			"",
			"",
			"",
		}, --your header
		center = {
			{
				icon = "               󰈔  ",
				desc = "New file",
				action = "enew",
			},

			{
				icon = "                 ",
				shortcut = "SPC f",
				desc = "Find file",
				action = function() require("user.plugins.fzf").files() end,
			},

			{
				icon = "               󱣹  ",
				shortcut = "SPC h",
				desc = "Recent files           ",
				action = function() require("user.plugins.fzf").history() end,
			},

			{
				icon = "               󰈞  ",
				shortcut = "SPC g",
				desc = "Grep Word",
				action = function() require("user.plugins.fzf").grep() end,
			},
		},
		footer = {
			"",
			"",
			"",
			"  Have a great coding session  🎉 ",
			"  Don't wake up the sleeping kitten (ᴗ.ᴗ)💤 ",
			"",
			"",
			"",
		}, --your footer
	},
})
