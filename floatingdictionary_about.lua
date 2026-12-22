--[[--
floatingdictionary_about.lua -- the "About" page, in memory of DisastrousPatience83, who created this plugin.

The page, its logo and the farewell on it are theirs. The farewell is in about_text.txt, one paragraph to a line, and is
shown word for word in every language: please leave it as it is.
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local LineWidget = require("ui/widget/linewidget")
local ScrollableContainer = require("ui/widget/container/scrollablecontainer")
local Size = require("ui/size")
local T = require("ffi/util").template
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Updater = require("updater")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("l10n").gettext

local Screen = Device.screen

local AUTHOR = "DisastrousPatience83"
local FAREWELL = (debug.getinfo(1, "S").source:match("^@(.*/)") or "./") .. "about_text.txt"

local GAP = Screen:scaleBySize(10)
local LOGO_SIZE = Screen:scaleBySize(84)

-- The author's words, with an empty line between the paragraphs. nil if the file is missing.
local function readFarewell()
	local file = io.open(FAREWELL, "rb")
	if not file then
		return nil
	end
	local paragraphs = {}
	for line in file:read("*a"):gmatch("[^\r\n]+") do
		if line:find("%S") then
			table.insert(paragraphs, line)
		end
	end
	file:close()
	return table.concat(paragraphs, "\n\n")
end

-- The "F" of the plugin, in the proportions that its author gave it.
local function newLogo()
	local function newStroke(width, height)
		return LineWidget:new({ background = Blitbuffer.COLOR_BLACK, dimen = Geom:new({ w = width, h = height }) })
	end
	local stroke = Screen:scaleBySize(5)
	local upper = math.floor(LOGO_SIZE * 0.47) - stroke
	return VerticalGroup:new({
		align = "left",
		allow_mirroring = false,
		newStroke(LOGO_SIZE, stroke),
		newStroke(stroke, upper),
		newStroke(math.floor(LOGO_SIZE * 0.69), stroke),
		newStroke(stroke, LOGO_SIZE - upper - 2 * stroke),
	})
end

local About = InputContainer:extend({
	scroll_area = nil,
	frame = nil,
})

function About:init()
	if Device:hasKeys() then
		self.key_events.Close = { { Device.input.group.Back } }
	end
	if Device:hasDPad() then
		self.key_events.CloseWithPress = { { "Press" }, event = "Close" }
		self.key_events.ScrollUp = { { "Up" }, event = "ScrollPageUp" }
		self.key_events.ScrollDown = { { "Down" }, event = "ScrollPageDown" }
	end
	self:build()
end

-- What the page says, from top to bottom, with the rows by which it is scrolled, so that no line is cut in two.
function About:makeContent(width, view_height)
	local content = VerticalGroup:new({ align = "center" })
	local rows, bottom = {}, 0
	-- last_row: the height of the lines at the end that are not parted, if it is more than one
	local function add(widget, gap, line_height, last_row)
		if gap then
			table.insert(content, VerticalSpan:new({ width = gap }))
			local row = rows[#rows]
			row.content_bottom, row.bottom = row.bottom, row.bottom + gap -- KOReader wants no holes between the rows
			bottom = bottom + gap
		end
		table.insert(content, widget)
		local last = bottom + widget:getSize().h - (last_row or line_height)
		for top = bottom, last - 1, line_height do
			table.insert(rows, { top = top, bottom = top + line_height - 1 })
		end
		bottom = bottom + widget:getSize().h
		table.insert(rows, { top = last, bottom = bottom - 1 })
	end
	local function addText(text, size, gap, is_bold, is_ending)
		local widget = TextBoxWidget:new({
			text = text,
			face = Font:getFace("cfont", size),
			bold = is_bold,
			width = width,
			alignment = "center",
			auto_para_direction = true, -- the farewell is in English, whatever the language of KOReader
		})
		local height, line_height = widget:getSize().h, widget:getLineHeight()
		add(widget, gap or is_ending and line_height, line_height,
			is_ending and (height <= view_height / 2 and height or 4 * line_height))
	end
	local function addLine()
		add(LineWidget:new({
			background = Blitbuffer.COLOR_DARK_GRAY,
			dimen = Geom:new({ w = math.floor(width / 3), h = Size.line.medium }),
		}), 2 * GAP, Size.line.medium)
	end

	add(newLogo(), nil, LOGO_SIZE)

	local version, build, repo_url, next_version = Updater.getVersionInfo()
	addText(_("Floating Dictionary"), 22, GAP, true)
	addText(build and T(_("Version %1 build %2"), version, build) or T(_("Version %1"), version), 16)
	if next_version then
		addText(T(_("Version %1 is installed and starts with KOReader's next restart."), next_version), 16)
	end

	addLine()
	addText(T(_("In memory of %1"), AUTHOR), 22, 2 * GAP, true)
	addText(_("who created Floating Dictionary and gave it freely to everyone"), 18)
	local farewell = readFarewell()
	if farewell then
		-- The signature does not stand alone on the last page: it stays with the paragraph above it.
		local beginning, ending = farewell:match("^(.+)\n\n([^\n]+\n\n[^\n]+)$")
		addText(beginning or farewell, 20, 3 * GAP)
		if ending then
			addText(ending, 20, nil, false, true)
		end
	end

	addLine()
	addText(_("Floating Dictionary goes on as they wished: free, for anyone who needs it."), 16, 2 * GAP)
	addText(_("Licence: GNU Affero General Public License, version 3"), 16)
	addText(T(_("Updates are checked at: %1"), repo_url), 16)
	return content, rows
end

function About:build()
	local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
	self.dimen = Geom:new({ x = 0, y = 0, w = screen_w, h = screen_h })
	if Device:isTouchDevice() then
		self.ges_events.Tap = { GestureRange:new({ ges = "tap", range = self.dimen }) }
	end

	-- A card with free space around it, no wider than a screen that is held upright.
	local border, padding = Size.border.window, Screen:scaleBySize(20)
	local width = math.floor(math.min(screen_w, screen_h) * 0.84) - 2 * (padding + border)
	local height = math.floor(screen_h * 0.8) - 2 * (padding + border)
	if screen_w > screen_h then
		height = math.floor(screen_h * 0.9) - 2 * (padding + border)
	end
	local close_button = Button:new({
		text = _("Close"),
		width = width,
		callback = function()
			self:onClose()
		end,
		show_parent = self,
	})
	height = height - GAP - close_button:getSize().h

	-- The scroll bar is on one side. As much room is left on the other, so that the text stays in the middle.
	local bar_room = ScrollableContainer:getScrollbarWidth()
	local content, rows = self:makeContent(width - 2 * bar_room, height)
	self.scroll_area = ScrollableContainer:new({
		dimen = Geom:new({ w = width, h = math.min(height, content:getSize().h) }),
		step_scroll_grid = rows,
		hide_truncated_grid_items = true,
		show_parent = self,
		HorizontalGroup:new({
			align = "top",
			HorizontalSpan:new({ width = bar_room }),
			content,
		}),
	})
	self.cropping_widget = self.scroll_area

	self.frame = FrameContainer:new({
		radius = Size.radius.window,
		padding = padding,
		margin = 0,
		bordersize = border,
		background = Blitbuffer.COLOR_WHITE,
		VerticalGroup:new({
			align = "center",
			self.scroll_area,
			VerticalSpan:new({ width = GAP }),
			close_button,
		}),
	})
	self[1] = CenterContainer:new({ dimen = self.dimen, self.frame })
end

-- When the screen is turned, KOReader opens its menu anew, over the page that was opened from it.
function About:onScreenResize()
	UIManager:nextTick(function()
		if UIManager:isWidgetShown(self) then
			UIManager:close(self)
			self[1]:free()
			self:build()
			UIManager:show(self)
		end
	end)
end

function About:onShow()
	UIManager:setDirty(self, function()
		return "ui", self.frame.dimen
	end)
	return true
end

function About:onCloseWidget()
	UIManager:setDirty(nil, function()
		return "ui", self.frame.dimen
	end)
end

function About:onTap(_arg, ges)
	if ges.pos:notIntersectWith(self.frame.dimen) then
		self:onClose()
	end
	return true
end

function About:onClose()
	UIManager:close(self)
	return true
end

return About
