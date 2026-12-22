--[[--
The lists of the settings that the reader puts in order, in the window that KOReader has for this. As in KOReader's own
lists of this kind, changes are kept with ✓ and forgotten with ✕.
--]]--

local Device = require("device")
local Notification = require("ui/widget/notification")
local SortWidget = require("ui/widget/sortwidget")
local UIManager = require("ui/uimanager")
local T = require("ffi/util").template
local util = require("util")
local _ = require("l10n").gettext

local Arrange = {}

--- Shows a list. fields:
--   title
--   items: { { id =, text =, is_ticked = }, … } in their present order. Without is_ticked, there is nothing to choose.
--   max: how many can be ticked, or nil
--   save: function(ids, ticked), with all ids in their new order, and { [id] = true } for those that are ticked. It is
--     called whenever the reader has changed something and taps ✓, so it can be called several times.
function Arrange.show(fields)
	local window
	local rows, ticked = {}, {}
	local function tick(row)
		local count = 0
		for _i, other in ipairs(rows) do
			count = count + (ticked[other.id] and 1 or 0)
		end
		if not ticked[row.id] and fields.max and count >= fields.max then
			UIManager:show(Notification:new({ text = T(_("Maximum of %1 buttons. Remove one first."), fields.max) }))
			return
		end
		ticked[row.id] = not ticked[row.id] or nil
		-- Newer versions of KOReader ask before the window closes without saving, but only look for rows that were moved.
		window.orig_item_table = window.orig_item_table or util.tableDeepCopy(rows)
	end
	for i, item in ipairs(fields.items) do
		-- KOReader copies the rows, so they hold nothing that is large or is compared.
		rows[i] = { id = item.id, text = item.text }
		if item.is_ticked ~= nil then
			ticked[item.id] = item.is_ticked or nil
			rows[i].callback = tick
			rows[i].checked_func = function()
				return ticked[item.id] == true
			end
		end
	end
	local function describe()
		local lines = {}
		for i, row in ipairs(rows) do
			lines[i] = row.id .. (ticked[row.id] and " +" or " -")
		end
		return table.concat(lines, "\n")
	end
	local saved = describe()
	window = SortWidget:new({
		title = fields.title,
		item_table = rows,
		callback = function()
			if describe() == saved then
				return -- a list that was only looked at stays as it comes from KOReader, for example
			end
			saved = describe()
			local ids = {}
			for i, row in ipairs(rows) do
				ids[i] = row.id
			end
			fields.save(ids, ticked)
		end,
	})
	UIManager:show(window)
	if Device:hasFewKeys() and next(rows) and rows[1].callback then
		-- KOReader ticks a row with a long press, or with Shift and OK together. These readers can do neither.
		window.key_events.TickRow = { { "Left" } }
		function window:onTickRow()
			local focused = self:getFocusItem()
			if focused and focused.item then
				focused.item:callback()
				self:_populateItems()
			end
			return true
		end
		UIManager:show(Notification:new({ text = _("Press Left to tick a row, and OK to move it.") }))
	end
end

--- The new order of a list of which only a part was shown. The other ids keep their places: they belong to another list,
-- or to something that is switched off or not known at the moment.
-- all: the ids in the old order; shown: some of them in their new order. Those that are not in the old list come last.
function Arrange.merge(all, shown)
	local is_shown, merged, count = {}, {}, 0
	for _i, id in ipairs(shown) do
		is_shown[id] = true
	end
	for _i, id in ipairs(all) do
		if is_shown[id] then
			count = count + 1
			id = shown[count]
		end
		table.insert(merged, id)
	end
	for i = count + 1, #shown do
		table.insert(merged, shown[i])
	end
	return merged
end

return Arrange
