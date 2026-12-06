require('user/keymaps')
require('user/options')
require('user/plugins')
-- logs Neovim stalls with their cause (:LagLog); never allowed to break startup
pcall(function() require('user/lagwatch').start() end)
