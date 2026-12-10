-- Run from the repository root:
-- nvim --headless -u NONE --cmd 'set rtp+=.,../animate.nvim' -l tests/scroll_regression.lua
local win = vim.api.nvim_get_current_win()
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_win_set_buf(win, buf)
local animations = {}
local original_animate = package.loaded.animate
package.loaded.animate = setmetatable({
	setup = function() end,
	enabled = function()
		return true
	end,
}, {
	__call = function(_, from, to, callback)
		local animation = {
			from = from,
			to = to,
			callback = callback,
			stopped = false,
			stop = function(self)
				self.stopped = true
			end,
		}
		table.insert(animations, animation)
		return animation
	end,
})
local scroll = require("scroll")

vim.o.lines = 24
vim.o.columns = 40
vim.wo[win].wrap = true
vim.wo[win].smoothscroll = true
vim.wo[win].scrolloff = 0
local lines = {}
for i = 1, 100 do
	lines[i] = "line " .. i
end
lines[20] = string.rep("x", 240)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
local function enable_filter()
	return true
end
scroll.setup({ filter = enable_filter })

local function set_view(topline, lnum)
	vim.api.nvim_win_call(win, function()
		vim.fn.winrestview({ topline = topline, lnum = lnum or topline, col = 0 })
	end)
end
-- The target's long wrapped line must not be counted past its first screen row.
set_view(10, 10)
local state = require("scroll.state").get(win)
state.current = vim.deepcopy(vim.fn.winsaveview())
set_view(20, 20)
scroll.check(win)
local expected = vim.api.nvim_win_text_height(win, {
	start_row = 9,
	end_row = 19,
	end_vcol = 0,
}).all
assert(
	animations[1] and animations[1].to == expected,
	("wrapped-line distance mismatch: got %s, expected %s"):format(
		animations[1] and animations[1].to or "nil",
		expected
	)
)

-- A one-screen-line update cancels an older animation instead of restoring its stale target.
set_view(11, 11)
scroll.check(win)
assert(animations[1].stopped, "small user scroll did not stop the active animation")

-- Debug timer callbacks that notify must run in the main event loop.
local in_fast_event
vim.notify = function()
	in_fast_event = vim.in_fast_event()
end
scroll.disable()
scroll.setup({ debug = true })
assert(
	vim.wait(300, function()
		return in_fast_event ~= nil
	end),
	"debug timer did not run"
)
assert(not in_fast_event, "debug notification ran in a fast event")
scroll.disable()

local health_errors = {}
local health = vim.health
local old_start, old_ok, old_error = health.start, health.ok, health.error
health.start = function() end
health.ok = function() end
health.error = function(message)
	table.insert(health_errors, message)
end
require("scroll.health").check()
health.start, health.ok, health.error = old_start, old_ok, old_error
assert(#health_errors == 0, "healthcheck failed with lib.animate available")

package.loaded.animate = original_animate
print("scroll regression checks passed")
