--[[--
floatingdictionary_about.lua -- the plugin's "About" panel.

A centered popup (white rounded card with free space around it, Close button;
tap outside the card or Back to close) showing a logo (a big "F" drawn with
box characters) and, below it, the version and the text found in
about_text.txt (same folder as this file). All of it scrolls together when it
does not fit.

Just paste or type your text in about_text.txt, nothing else: no blank
lines, no formatting. Each line of the file becomes a paragraph, and the
panel spaces, centers and wraps everything automatically. An empty file
shows only the logo. No links, no QR code.

USAGE
    require("floatingdictionary_about").show(version_text)
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local UIManager = require("ui/uimanager")
local L10n = require("l10n")

local _ = L10n.gettext
local Screen = Device.screen

local About = {}

-- File (next to this one) whose content is shown under the logo.
local TEXT_FILE = "about_text.txt"

-- The logo: one line per entry. Each line starts at the same left edge, so
-- the vertical bars line up.
local LOGO_LINES = {
	"┏━━━━━━━━━",
	"┃",
	"┃",
	"┣━━━━━━",
	"┃",
	"┃",
	"┃",
}

-- This plugin's own folder, resolved from this file's path.
local function pluginDir()
	local src = (debug.getinfo(1, "S").source or ""):match("^@(.+)$")
	return src and src:match("^(.*)[/\\][^/\\]+$") or nil
end

-- Content of about_text.txt laid out automatically: every non-empty line is
-- a paragraph, separated from the next by one blank line. nil when the file
-- is absent, unreadable or empty.
local function readAboutText()
	local dir = pluginDir()
	if not dir then
		return nil
	end
	local f = io.open(dir .. "/" .. TEXT_FILE, "rb")
	if not f then
		return nil
	end
	local content = f:read("*a")
	f:close()
	if not content then
		return nil
	end
	content = content:gsub("^\239\187\191", "") -- UTF-8 BOM
	content = content:gsub("\r\n", "\n"):gsub("\r", "\n")
	local paragraphs = {}
	for raw in (content .. "\n"):gmatch("(.-)\n") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if line ~= "" then
			paragraphs[#paragraphs + 1] = line
		end
	end
	if #paragraphs == 0 then
		return nil
	end
	return table.concat(paragraphs, "\n\n")
end

-- version_text: the lines between the logo and the text, or nil.
function About.show(version_text)
	local Button = require("ui/widget/button")
	local CenterContainer = require("ui/widget/container/centercontainer")
	local Font = require("ui/font")
	local FrameContainer = require("ui/widget/container/framecontainer")
	local Geom = require("ui/geometry")
	local GestureRange = require("ui/gesturerange")
	local HorizontalGroup = require("ui/widget/horizontalgroup")
	local HorizontalSpan = require("ui/widget/horizontalspan")
	local InputContainer = require("ui/widget/container/inputcontainer")
	local Size = require("ui/size")
	local TextBoxWidget = require("ui/widget/textboxwidget")
	local TextWidget = require("ui/widget/textwidget")
	local VerticalGroup = require("ui/widget/verticalgroup")
	local VerticalSpan = require("ui/widget/verticalspan")

	local sw, sh = Screen:getWidth(), Screen:getHeight()
	-- A smaller card, centered, with free space all around it: tapping that
	-- space closes the panel.
	local margin_x = math.floor(sw * 0.08)
	local margin_y = math.floor(sh * 0.10)
	local frame_w = sw - 2 * margin_x
	local frame_h = sh - 2 * margin_y
	local frame_pad = Screen:scaleBySize(20)
	local border = Size.border.window
	local content_w = frame_w - 2 * frame_pad - 2 * border
	local content_h = frame_h - 2 * frame_pad - 2 * border
	local gap = Screen:scaleBySize(10)

	-- Created first (still empty) because the scrolling content keeps a
	-- reference to it to repaint itself while scrolling.
	local dialog
	local function closeDialog()
		if dialog then
			UIManager:close(dialog)
		end
	end

	-- Footer: Close button (always visible, never scrolls).
	local close_button = Button:new({
		text = _("Close"),
		width = content_w,
		callback = closeDialog,
	})
	local footer = VerticalGroup:new({ align = "center" })
	footer[#footer + 1] = VerticalSpan:new({ width = gap })
	footer[#footer + 1] = close_button
	local avail_h = content_h - footer:getSize().h

	-- Logo: lines left-aligned inside their own block, so the bars line up;
	-- the block itself is centered. It is a letter: an interface that runs from
	-- right to left does not turn it round.
	local logo_block = VerticalGroup:new({ align = "left", allow_mirroring = false })
	for _i, line in ipairs(LOGO_LINES) do
		logo_block[#logo_block + 1] = TextWidget:new({
			text = line,
			face = Font:getFace("cfont", 30),
			bold = true,
			max_width = content_w,
			para_direction_rtl = false,
		})
	end

	-- The scrollable part is the logo plus the text, one single column.
	local ok_sc, ScrollableContainer = pcall(require, "ui/widget/container/scrollablecontainer")
	-- When it scrolls, the container crops its view to (width - scroll bar
	-- room) on the right. The content is made exactly that wide (with the same
	-- room added on its left) so it neither scrolls sideways nor looks shifted.
	local inner_w = content_w
	local bar_room = 0
	if ok_sc and ScrollableContainer then
		bar_room = ScrollableContainer:getScrollbarWidth()
		inner_w = content_w - 2 * bar_room
	end

	local scroll_content = VerticalGroup:new({ align = "center" })
	scroll_content[#scroll_content + 1] = CenterContainer:new({
		dimen = Geom:new({ w = inner_w, h = logo_block:getSize().h }),
		logo_block,
	})

	if version_text then
		scroll_content[#scroll_content + 1] = VerticalSpan:new({ width = gap })
		scroll_content[#scroll_content + 1] = TextBoxWidget:new({
			text = version_text,
			face = Font:getFace("cfont", 16),
			width = inner_w,
			alignment = "center",
			auto_para_direction = true,
		})
	end

	local about_text = readAboutText()
	local text_widget
	if about_text then
		scroll_content[#scroll_content + 1] = VerticalSpan:new({ width = gap * 2 })
		if ok_sc and ScrollableContainer then
			scroll_content[#scroll_content + 1] = TextBoxWidget:new({
				text = about_text,
				face = Font:getFace("cfont", 20),
				width = inner_w,
				alignment = "center",
				auto_para_direction = true,
			})
		end
	end

	local frame
	local dialog_def = {
		align = "center",
		dimen = Geom:new({ x = 0, y = 0, w = sw, h = sh }),
	}
	if Device:isTouchDevice() then
		dialog_def.ges_events = {
			TapClose = { GestureRange:new({ ges = "tap", range = Geom:new({ x = 0, y = 0, w = sw, h = sh }) }) },
		}
		dialog_def.onTapClose = function(self_d, _arg, ges)
			if not frame or not frame.dimen or ges.pos:notIntersectWith(frame.dimen) then
				UIManager:close(self_d)
			end
			return true
		end
	end
	if Device:hasKeys() then
		dialog_def.key_events = { Close = { { Device.input.group.Back } } }
		dialog_def.onClose = function(self_d)
			UIManager:close(self_d)
			return true
		end
	end
	-- Refresh on show and on close, as InfoMessage does: without an explicit
	-- refresh, nothing is painted on e-ink until something else triggers one.
	dialog_def.onShow = function(self_d)
		UIManager:setDirty(self_d, function()
			return "ui", frame and frame.dimen
		end)
		return true
	end
	dialog_def.onCloseWidget = function()
		UIManager:setDirty(nil, function()
			return "ui", frame and frame.dimen
		end)
	end
	dialog = InputContainer:new(dialog_def)

	local column = VerticalGroup:new({ align = "center" })
	if ok_sc and ScrollableContainer then
		-- Logo + text scroll together when they are taller than the card.
		local padded = HorizontalGroup:new({ align = "top" })
		padded[#padded + 1] = HorizontalSpan:new({ width = bar_room })
		padded[#padded + 1] = scroll_content
		local view_h = math.min(padded:getSize().h, avail_h)
		local scroll_container = ScrollableContainer:new({
			dimen = Geom:new({ w = content_w, h = view_h }),
			show_parent = dialog,
			padded,
		})
		-- KOReader needs to know the cropping widget to repaint it properly.
		dialog.cropping_widget = scroll_container
		column[#column + 1] = scroll_container
	else
		-- Older KOReader without ScrollableContainer: the logo stays on top
		-- and only the text scrolls.
		local ScrollTextWidget = require("ui/widget/scrolltextwidget")
		column[#column + 1] = scroll_content
		if about_text then
			local text_h = math.max(avail_h - scroll_content:getSize().h, Screen:scaleBySize(60))
			text_widget = ScrollTextWidget:new({
				text = about_text,
				face = Font:getFace("cfont", 20),
				width = content_w,
				height = text_h,
				alignment = "center",
				dialog = dialog,
			})
			column[#column + 1] = text_widget
		end
	end
	column[#column + 1] = footer

	frame = FrameContainer:new({
		radius = Size.radius.window,
		padding = frame_pad,
		margin = 0,
		bordersize = border,
		background = Blitbuffer.COLOR_WHITE,
		column,
	})
	dialog[1] = CenterContainer:new({
		dimen = Geom:new({ w = sw, h = sh }),
		frame,
	})

	UIManager:show(dialog)
	return dialog
end

return About
