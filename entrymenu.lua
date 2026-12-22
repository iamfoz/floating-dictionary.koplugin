--[[--
The menu that a tap on the heading of the card opens: all entries that were found for the word, and other ways to look it up.
--]]--

local BD = require("ui/bidi")
local ButtonDialog = require("ui/widget/buttondialog")
local T = require("ffi/util").template
local TextUtil = require("textutil")
local UIManager = require("ui/uimanager")

local EntryMenu = {}

--- Opens the menu.
-- @param area the place of the heading on the screen
-- @param entries as KOReader gives them; there are no rows for them if there is only one
-- @param shown the index of the one on the card
-- @param show function(index) that puts another one on the card
-- @param actions the rows below them: { { text = "…", callback = function() end }, … }
-- @return its window
function EntryMenu.show(area, entries, shown, show, actions)
	local menu
	local rows = {}
	local function addRow(text, callback)
		table.insert(rows, {
			{
				text = text,
				align = "left",
				font_bold = false,
				callback = function()
					UIManager:close(menu)
					callback()
				end,
			},
		})
	end

	local is_one_word = true
	for index = 2, #entries do
		is_one_word = is_one_word and TextUtil.foldCase(entries[index].word) == TextUtil.foldCase(entries[1].word)
	end
	if #entries > 1 then
		for index, entry in ipairs(entries) do
			local name = BD.wrap(entry.dict)
			if not is_one_word then
				name = BD.wrap(entry.word) .. " — " .. name
			end
			addRow(T("%1. %2%3", index, name, index == shown and "  ✓" or ""), function()
				show(index)
			end)
		end
		table.insert(rows, {}) -- a line
	end
	for _, action in ipairs(actions) do
		addRow(action.text, action.callback)
	end

	menu = ButtonDialog:new({
		buttons = rows,
		width = area.w,
		shrink_unneeded_width = true,
		anchor = function()
			return area, true -- below it, if there is room
		end,
	})
	UIManager:show(menu)
	return menu
end

return EntryMenu
