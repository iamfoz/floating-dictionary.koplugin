--[[--
The buttons that other plugins add to KOReader's dictionary window, for the card and the small menu.

Since KOReader v2026.07, a plugin hands them to ReaderDictionary:addToDictButtons(). Before that, it waited for the event
DictButtonsReady and changed the rows of buttons that came with it. Both ways are asked here, as many plugins know only
one of them. The functions of the plugins expect the dictionary window, and get a stand-in for it.
--]]

local DictQuickLookup = require("ui/widget/dictquicklookup")
local Event = require("ui/event")
local logger = require("logger")

local PluginButtons = {}

-- Asks a function of another plugin, whose faults are not to stop the look-up.
local function ask(fn, ...)
	local ok, answer = pcall(fn, ...)
	if ok then
		return answer
	end
	logger.warn("FloatingDictionary: a button of another plugin does not work:", answer)
end

--- A stand-in for KOReader's dictionary window. It has all functions of the real one, and is never on the screen.
-- fields: what KOReader would open the window with: ui, word, results, word_boxes, ...
-- entry: the one of the results that is on the card
-- close: function(no_clear), called when a plugin closes the window
function PluginButtons.newWindow(fields, entry, close)
	fields.lookupword = entry.word or fields.word
	fields.dictionary = entry.dict
	fields.definition = entry.definition
	fields.is_html = entry.is_html
	fields.lang = entry.lang
	fields.button_table = {
		button_by_id = {},
		getButtonById = function()
			local function doNothing() end
			return { setText = doNothing, refresh = doNothing, enable = doNothing, disable = doNothing }
		end,
	}
	function fields:onClose(no_clear)
		close(no_clear)
		return true
	end
	fields.onHoldClose = fields.onClose
	fields.onCloseWidget = function() -- UIManager:close() was called for it
		close()
	end
	return DictQuickLookup:extend(fields)
end

--- The buttons that the plugins offer for the entry that the window is about.
-- is_for_settings: also those that are not for this entry
-- Returns a list of { key =, label =, name = for the settings, is_disabled =, callback = }. With is_transient, the button
-- belongs to this look-up only, like the answers to a question of Vocabulary Builder, and is not for the reader to choose.
function PluginButtons.find(window, is_for_settings)
	local found = {}
	local is_known = { vocabulary = true } -- the button of Vocabulary Builder that adds a word: "Save" does that
	local function add(button, name, key)
		if button.label and not is_known[key] then
			is_known[key] = true
			button.key, button.name = key, name or button.label
			table.insert(found, button)
		end
	end

	local specs = window.ui.dictionary and window.ui.dictionary._dict_buttons or {}
	local ids = {}
	for id in pairs(specs) do
		table.insert(ids, id)
	end
	table.sort(ids) -- the order that they have in KOReader's window
	for _, id in ipairs(ids) do
		local spec = specs[id]
		local is_shown = not spec.show_func or ask(spec.show_func, window)
		if spec.callback and (is_shown or is_for_settings) then
			local is_enabled = spec.enabled
			if spec.enable_func then
				is_enabled = ask(spec.enable_func, window)
			end
			add({
				label = spec.text_func and ask(spec.text_func, window) or spec.text or spec.menu_text or id,
				is_disabled = is_enabled == false,
				is_transient = spec.conditional,
				callback = function()
					return spec.callback(window)
				end,
			}, spec.menu_text, id)
		end
	end

	-- The rows as KOReader had them, because some plugins put their button beside or in the place of one of these.
	local can_use_selection = window.highlight ~= nil
	local rows = {
		{ { id = "prev_dict" }, { id = "highlight", enabled = can_use_selection }, { id = "next_dict" } },
		{ { id = "wikipedia" }, { id = "search", enabled = can_use_selection }, { id = "close" } },
	}
	local is_from_koreader = {}
	for _, row in ipairs(rows) do
		for _, button in ipairs(row) do
			button.text = button.id
			button.callback = function() end
			is_from_koreader[button] = true
		end
	end
	ask(window.ui.handleEvent, window.ui, Event:new("DictButtonsReady", window, rows))
	for _, row in ipairs(rows) do
		for _, spec in ipairs(type(row) == "table" and row or {}) do
			if type(spec) == "table" and spec.callback and not is_from_koreader[spec] then
				local label = spec.text_func and ask(spec.text_func) or spec.text or spec.id -- some only have an icon
				local is_enabled = spec.enabled
				if spec.enabled_func then
					is_enabled = ask(spec.enabled_func)
				end
				add({
					label = label,
					is_disabled = is_enabled == false,
					is_transient = spec.id == "got_it" or spec.id == "forgot",
					callback = spec.callback,
				}, nil, spec.id or "text:" .. tostring(label))
			end
		end
	end
	return found
end

return PluginButtons
