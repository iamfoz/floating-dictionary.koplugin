--[[--
card.lua -- the dictionary card, and the small menu beside a selected word: how they look, where they stand on the
screen, and what touches and keys do to them. What they show, and what their buttons do, is decided in main.lua.
--]]--

local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Event = require("ui/event")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local IconWidget = require("ui/widget/iconwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local ScrollHtmlWidget = require("ui/widget/scrollhtmlwidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local _ = require("l10n").gettext

local Screen = Device.screen

local UI_FONT_FACE = "Noto Sans"
local UI_FONT_SIZE = 20
local PANEL_MAX_HEIGHT_RATIO = 0.38
local MIN_CONTENT_WIDTH = Screen:scaleBySize(120)
local ICON_SIZE = 24 -- of the buttons of the card, with text of size UI_FONT_SIZE
local BUTTON_ROW_HEIGHT = 46
local LINE_HEIGHT = 1.3 -- of the definition, see cardhtml.lua
local LOW_CARD = 14 -- so many times the height of the letters: a card with less room, as on a screen held sideways, saves lines
local SMALL_TEXT_SIZE = 0.78 -- of a note in the heading, beside the text of the definition
local POPUP_BORDER_THICKNESS_DEFAULT = Size.border.thin
local POPUP_BORDER_DARKNESS_DEFAULT = 1.0

local POPUP_STYLE_CLASSIC = "classic"
local POPUP_STYLE_KOBO = "kobo"
-- "Kindle": word on top, definition body, dictionary source citation last
-- (flush left, hairline rule above it) -- the same order as Kobo, just with
-- the reference screenshot's own typography instead of Kobo's.
local POPUP_STYLE_KINDLE = "kindle"
local POPUP_STYLE_DEFAULT = POPUP_STYLE_CLASSIC

-- Per-style native-widget layout constants. "classic" reproduces the
-- previous fixed module-level constants exactly (same numbers, just moved
-- into this table), so existing users see zero visual change unless they
-- explicitly switch to Kobo.
local POPUP_STYLE_LAYOUT = {
	[POPUP_STYLE_CLASSIC] = {
		panel_padding_top = Screen:scaleBySize(10),
		panel_padding_bottom = Screen:scaleBySize(6),
		text_button_gap = Screen:scaleBySize(6),
		button_row_separator_width = math.max(1, Screen:scaleBySize(1.5)),
		button_row_separator_gap = 0,
		content_padding_left = Screen:scaleBySize(18),
		content_padding_right = Screen:scaleBySize(14),
		card_outer_side_margin = Screen:scaleBySize(10),
		card_outer_bottom_margin = Screen:scaleBySize(10),
		card_radius = Screen:scaleBySize(14),
		breadcrumb_font_size = 15,
		breadcrumb_gap = Screen:scaleBySize(4),
		breadcrumb_bottom_margin = Screen:scaleBySize(4),
		breadcrumb_separator_color = Blitbuffer.COLOR_GRAY,
		body_separator_color = Blitbuffer.COLOR_GRAY,
		-- Classic footer: buttons stretch to justify/fill the whole row
		-- width, exactly as before.
		button_layout_mode = "justify",
		-- The heading. Sizes and gaps are relative to the text of the definition.
		word_size = 1.18,
		dictionary_size = 0.78,
		dictionary_italic = true,
		heading_rule_color = Blitbuffer.COLOR_GRAY_D,
		heading_gap = 0.2, -- above the rule
		definition_gap = 0.35, -- below it
	},
	[POPUP_STYLE_KOBO] = {
		-- Kobo's reference layout: tight/flush margins, a hairline rule
		-- directly under the headword block, a fully square (radius 0) card,
		-- and a rule sitting flush against the icon toolbar so the vertical
		-- button separators visually continue it (same "flush divider"
		-- technique the classic style already uses, just with Kobo's own
		-- metrics).
		panel_padding_top = Screen:scaleBySize(8),
		panel_padding_bottom = Screen:scaleBySize(2),
		text_button_gap = Screen:scaleBySize(8),
		button_row_separator_width = math.max(1, Screen:scaleBySize(1)),
		button_row_separator_gap = 0,
		content_padding_left = Screen:scaleBySize(20),
		content_padding_right = Screen:scaleBySize(18),
		card_outer_side_margin = Screen:scaleBySize(6),
		card_outer_bottom_margin = Screen:scaleBySize(6),
		-- Fully rectangular card: no rounded corners at all.
		card_radius = 0,
		breadcrumb_font_size = 14,
		breadcrumb_gap = Screen:scaleBySize(6),
		breadcrumb_bottom_margin = Screen:scaleBySize(2),
		breadcrumb_separator_color = Blitbuffer.COLOR_LIGHT_GRAY,
		body_separator_color = Blitbuffer.COLOR_LIGHT_GRAY,
		-- Kobo's reference footer: small, natural-sized icon buttons packed
		-- together and left-aligned, with empty space left over on the
		-- right, instead of stretching to fill the row (see
		-- button_layout_mode == "compact_left" in makeButtons).
		button_layout_mode = "compact_left",
		-- Kobo's buttons read noticeably smaller/tighter than Classic's.
		button_height_scale = 0.72,
		button_icon_scale = 0.8,
		word_size = 1.55,
		word_italic = true,
		counter_size = 0.93, -- beside the word, not beside the name of the dictionary
		dictionary_at_end = true, -- that name stands below the definition
		dictionary_size = 0.68,
		dictionary_italic = true,
		dictionary_gap = 0.5,
		heading_rule_color = Blitbuffer.COLOR_GRAY_B,
		heading_gap = 0.1,
		definition_gap = 0.4,
	},
	[POPUP_STYLE_KINDLE] = {
		-- Roomier top padding than Classic/Kobo: the reference screenshot
		-- gives the headword its own clear band before the definition
		-- starts, with no rule directly under it: only the one above the
		-- name of the dictionary at the very bottom is drawn.
		panel_padding_top = Screen:scaleBySize(12),
		panel_padding_bottom = Screen:scaleBySize(6),
		text_button_gap = Screen:scaleBySize(8),
		button_row_separator_width = math.max(1, Screen:scaleBySize(1.5)),
		button_row_separator_gap = 0,
		content_padding_left = Screen:scaleBySize(20),
		content_padding_right = Screen:scaleBySize(18),
		-- Full-bleed, screen-edge-docked panel (see the reference
		-- screenshot): no side/bottom inset at all, unlike Classic/Kobo's
		-- floating card. Combined with getPopupPositionMode() forcing
		-- "screen_edge" for this style, and top_border_only below (a single
		-- rule along the top edge instead of a border on all four sides),
		-- this reads as a bottom-docked sheet spanning the full screen
		-- width rather than a card floating near the selection.
		card_outer_side_margin = 0,
		card_outer_bottom_margin = 0,
		-- Square corners, like the reference screenshot's card.
		card_radius = 0,
		-- Draw only a single rule along the very top edge instead of a
		-- border on all four sides (see the FrameContainer construction in
		-- Card:init, which reads this flag).
		top_border_only = true,
		breadcrumb_font_size = 14,
		breadcrumb_gap = Screen:scaleBySize(4),
		breadcrumb_bottom_margin = Screen:scaleBySize(2),
		breadcrumb_separator_color = Blitbuffer.COLOR_LIGHT_GRAY,
		body_separator_color = Blitbuffer.COLOR_LIGHT_GRAY,
		-- Footer buttons kept exactly as configured by the user (icons,
		-- order, external-plugin buttons, ...); the reference image's own
		-- footer is a fixed tab bar with no equivalent in this plugin's
		-- button system, so this style only changes typography/ordering,
		-- never the footer's behavior. Classic's stretch-to-fill layout
		-- reads closest to the reference's flush-left/flush-right feel.
		button_layout_mode = "justify",
		word_size = 1,
		pronunciation_size = 0.85,
		counter_size = 0.6,
		dictionary_at_end = true,
		dictionary_size = 0.72,
		dictionary_gap = 0.5,
		dictionary_rule_color = Blitbuffer.COLOR_LIGHT_GRAY, -- the only rule beside that of the edge
		heading_gap = 0,
		definition_gap = 0.4,
	},
}

local function getPopupStyleLayout(style_id)
	return POPUP_STYLE_LAYOUT[style_id] or POPUP_STYLE_LAYOUT[POPUP_STYLE_DEFAULT]
end

-- The typeface ---------------------------------------------------------------

-- The font family of the card: the one chosen for it, else that of the book, else the one set for all books (a PDF has
-- none of its own).
local function getFontFamily(plugin)
	local font = plugin and plugin.ui and plugin.ui.font
	for _, family in ipairs({
		plugin and plugin:getFontFamilyOverride() or "",
		font and font.font_face or "",
		G_reader_settings:readSetting("cre_font") or "",
	}) do
		if family ~= "" then
			return family
		end
	end
	return UI_FONT_FACE
end

-- The file that holds a font family in this weight and slant, as KOReader's book engine knows it: path and index, or
-- nil. Where there is no such file, the engine names the nearest one.
local function getFontFile(family, bold, italic)
	local ok, path, index = pcall(function()
		local find = require("document/credocument"):engineInit().getFontFaceFilenameAndFaceIndex
		local path, index = find(family, bold, italic)
		if not path then
			path, index = find(family, bold, true) -- the family may have slanted letters only
		end
		return path, index
	end)
	if ok then
		return path, index
	end
end

-- The font for a text widget: its face, and whether KOReader has to embolden it, for want of a file with bold letters.
local function getFont(family, size, bold, italic)
	local path, index = getFontFile(family, bold, italic)
	local face = path and Font:getFace(path, size, index)
	if not face then
		return Font:getFace("cfont", size), bold
	end
	local light_path, light_index = getFontFile(family, false, italic)
	return face, bold and path == light_path and index == light_index
end

-- MuPDF, which draws the definition, does not find fonts by their name. It has to be told the files, under a name of
-- our own. Returns these rules and that name.
local function getFontCss(family)
	local css, seen = {}, {}
	for _, style in ipairs({ "", "italic", "bold", "bold italic" }) do
		local bold, italic = style:find("bold") ~= nil, style:find("italic") ~= nil
		local path = getFontFile(family, bold, italic)
		if path and not seen[path] then
			seen[path] = true
			css[#css + 1] = ("@font-face { font-family: 'FloatingDictionaryFace'; src: url('%s')%s%s }"):format(path,
				bold and "; font-weight: bold" or "", italic and "; font-style: italic" or "")
		end
	end
	if #css == 0 then
		return "", family
	end
	return table.concat(css, "\n"), "FloatingDictionaryFace"
end

-- How far a list has to be indented for numbers with two digits, as a multiple of the size of the font.
local function getListIndent(family)
	local number = TextWidget:new({ text = "00. ", face = getFont(family, UI_FONT_SIZE) })
	local indent = number:getSize().w / number.face.size
	number:free()
	return indent
end

-- Buttons --------------------------------------------------------------------

-- A word or an icon without a frame, in the middle of the area that takes the tap.
local CardButton = InputContainer:extend({
	text = nil, -- or
	icon = nil, -- the name of one of KOReader's icons, or
	icon_file = nil,
	icon_size = nil,
	face = nil,
	bold = nil,
	fgcolor = nil,
	max_width = nil, -- of the text
	width = nil, -- as wide as the text if not given
	height = nil, -- as high as the text if not given
	reach = 0, -- how far beside this area a tap still counts
	disabled = false, -- pale, and a tap does nothing
	callback = nil,
})

function CardButton:init()
	local label
	if self.icon or self.icon_file then
		label = IconWidget:new({
			icon = self.icon,
			file = self.icon_file,
			width = self.icon_size,
			height = self.icon_size,
			alpha = true,
			is_icon = true,
			dim = self.disabled,
		})
	else
		label = TextWidget:new({
			text = self.text,
			face = self.face,
			bold = self.bold,
			max_width = self.max_width,
			fgcolor = self.disabled and Blitbuffer.COLOR_LIGHT_GRAY or self.fgcolor,
		})
	end
	local size = label:getSize()
	self.dimen = Geom:new({ x = 0, y = 0, w = self.width or size.w, h = self.height or size.h })
	self[1] = CenterContainer:new({ dimen = self.dimen, label })
	if self.callback then
		self.ges_events = {
			TapSelectButton = {
				GestureRange:new({
					ges = "tap",
					range = function()
						local area, reach = self.dimen, self.reach
						return Geom:new({ x = area.x - reach, y = area.y - reach, w = area.w + 2 * reach, h = area.h + 2 * reach })
					end,
				}),
			},
		}
	end
end

function CardButton:setText(text)
	self.text, self.icon, self.icon_file = text, nil, nil
	self[1]:free()
	self:init()
end

function CardButton:onTapSelectButton()
	if not self.disabled then
		self.callback()
	end
	return true
end

-- How to show the labels of buttons that share a line, with `room` for all labels together: the words at `size`, or a
-- little smaller, down to `small_size`; or the second choice of each button, which is its short label or an icon, down to
-- `min_size`; and if nothing else helps, the longest words lose their ends. Icons shrink with the words.
-- items: { label =, short_label =, icon =, icon_file =, icon_first = true if the icon is no second choice, other_state =
-- the same button after a tap on it: it has room for both, so that the row stays as it is }
-- measure(text, item, size) returns the width of a word.
-- Returns for each item { width =, and text =, icon = or icon_file = }, their width together, and the sizes of the words
-- and of the icons.
local function fitLabels(items, room, size, small_size, min_size, icon_size, measure)
	local labels, width, icons, now
	local function newLabel(item, second_choice)
		if (item.icon or item.icon_file) and (item.icon_first or second_choice) then
			return { icon = item.icon, icon_file = item.icon_file, width = icons }
		end
		local text = second_choice and item.short_label or item.label
		return { text = text, width = measure(text, item, now) }
	end
	local function try(second_choice)
		labels, width, icons = {}, 0, math.floor(icon_size * now / size)
		for i, item in ipairs(items) do
			local label = newLabel(item, second_choice)
			if item.other_state then
				label.width = math.max(label.width, newLabel(item.other_state, second_choice).width)
			end
			labels[i] = label
			width = width + label.width
		end
	end

	for _, second_choice in ipairs({ false, true }) do
		local smallest = second_choice and min_size or small_size
		now = size
		try(second_choice)
		while width > room and now > smallest do
			now = math.max(smallest, math.min(now - 1, math.floor(now * room / width)))
			try(second_choice)
		end
		if width <= room then
			return labels, width, now, icons
		end
	end

	local limit = room
	repeat
		limit = limit - 1
		width = 0
		for _, label in ipairs(labels) do
			width = width + (label.text and math.min(label.width, limit) or label.width)
		end
	until width <= room or limit <= 1
	for _, label in ipairs(labels) do
		label.width = label.text and math.min(label.width, limit) or label.width
	end
	return labels, width, now, icons
end

-- Card -------------------------------------------------------------------------

-- Rows that can be tapped as one.
local TapArea = InputContainer:extend({
	width = nil,
	callback = nil, -- function(area)
})

function TapArea:init()
	self.dimen = Geom:new({ x = 0, y = 0, w = self.width, h = self[1]:getSize().h })
	self[1] = LeftContainer:new({ dimen = self.dimen:copy(), self[1] })
	self.ges_events = {
		TapRows = {
			GestureRange:new({
				ges = "tap",
				range = function()
					return self.dimen
				end,
			}),
		},
	}
end

function TapArea:onTapRows()
	self.callback(self.dimen)
	return true
end

local Card = InputContainer:extend({
	-- The entry
	word = "", -- the headword
	asked_word = nil, -- the word that was asked for, if the headword is another one
	is_similar_word = false, -- the headword is only spelt like it, and may have nothing to do with it
	note = nil, -- a line above the headword
	saved_note = nil, -- another one, about the last time the word was saved
	pronunciation = nil, -- stands beside it, if the style takes it out of the definition
	counter = nil, -- "2/3", if there are several entries
	dictionary_name = nil,
	html_body = "", -- the definition
	css = nil,
	html_resource_directory = nil, -- where the dictionary keeps its pictures
	result_number = 1, -- the "2" of the counter
	result_count = 1, -- and its "3"
	start_at = 0, -- the page of the definition to begin with, as a part of the whole (0 to 1)

	-- How it looks
	style_id = nil, -- see POPUP_STYLE_LAYOUT
	font_family = UI_FONT_FACE,
	font_size = UI_FONT_SIZE,
	border_thickness = nil,
	border_color = nil,

	-- Where it stands, and how tall it may be (its definition decides how tall it is)
	card_height_ratio = PANEL_MAX_HEIGHT_RATIO, -- of the height of the screen
	boxes = nil, -- of the selected text, which it leaves visible
	anchor_top = false, -- above the selected text, not below it
	popup_position_mode = nil, -- "screen_edge": at the edge of the screen, not beside the text
	center_on_screen = false, -- in the middle, whatever the above say

	-- Rows above the heading
	breadcrumb_labels = nil, -- the words looked up one from the other, if there are at least two
	custom_title = nil, -- a title, instead of these
	kindle_tabs = nil, -- the buttons of the Kindle style: as fitLabels() takes them, with id =, callback = and active =

	-- What it does
	actions = nil, -- the buttons at the bottom: as fitLabels() takes them, with id =, callback = and disabled =
	extra_actions = nil, -- a row of buttons above these
	prev_callback = nil, -- function(start_at), see above
	next_callback = nil,
	heading_callback = nil, -- function(area) of a tapped heading, which stands in this area of the screen
	close_preview_callback = nil,
	breadcrumb_callback = nil, -- function(index) of a tapped word
	lookup_word_callback = nil, -- function(text) of the text selected in the definition
	link_tapped_callback = nil, -- function(link) of a tapped cross-reference
	hold_outside_callback = nil, -- function(ges) of a long-press on the page behind the card
})

-- The part of the page that the selected text takes: its top, bottom, left and right, or nil.
local function getSelectedArea(boxes)
	local top, bottom, left, right
	for _, box in ipairs(boxes or {}) do
		if box.x and box.y and box.w and box.h then
			top, bottom = math.min(top or box.y, box.y), math.max(bottom or 0, box.y + box.h)
			left, right = math.min(left or box.x, box.x), math.max(right or 0, box.x + box.w)
		end
	end
	return top, bottom, left, right
end

-- Which side of the selected text has more room for the card?
function Card.hasMoreRoomAbove(boxes)
	local top, bottom = getSelectedArea(boxes)
	return top ~= nil and top > Screen:getHeight() - bottom
end

-- A frame that cannot be seen, but knows where on the screen its content stands.
local function newArea(content)
	return FrameContainer:new({ bordersize = 0, margin = 0, padding = 0, content })
end

function Card:init()
	self.dialog = self -- what KOReader's HTML widget repaints when it turns a page

	local layout = getPopupStyleLayout(self.style_id)
	self._layout = layout
	local screen_width, screen_height = Screen:getWidth(), Screen:getHeight()
	local side_margin, edge_margin = layout.card_outer_side_margin, layout.card_outer_bottom_margin

	if Device:isTouchDevice() then
		local range = Geom:new({ x = 0, y = 0, w = screen_width, h = screen_height })
		self.ges_events = {
			TapClose = { GestureRange:new({ ges = "tap", range = range }) },
			SwipeFollow = { GestureRange:new({ ges = "swipe", range = range }) },
			-- With other names than in KOReader's text widgets, which would keep these events for themselves.
			HoldOnCard = { GestureRange:new({ ges = "hold", range = range }) },
			HoldPanOnCard = { GestureRange:new({ ges = "hold_pan", range = range }) },
			HoldReleaseOnCard = { GestureRange:new({ ges = "hold_release", range = range }) },
		}
	end
	if Device:hasKeys() then
		self.key_events = {
			Close = { { Device.input.group.Back } },
			NextPage = { { Device.input.group.PgFwd } },
			PrevPage = { { Device.input.group.PgBack } },
			TapHeading = self.heading_callback and { { { "Menu", "Press" } } } or nil,
		}
	end

	self.width = screen_width - 2 * side_margin
	local border = self.border_thickness or POPUP_BORDER_THICKNESS_DEFAULT
	local border_color = self.border_color or Blitbuffer.Color8(math.floor((1 - POPUP_BORDER_DARKNESS_DEFAULT) * 255 + 0.5))
	local frame_border = layout.top_border_only and 0 or border
	-- The frame draws its border around the rows, so they leave room for it.
	local inner_width = self.width - 2 * frame_border
	local content_width = math.max(MIN_CONTENT_WIDTH, inner_width - layout.content_padding_left - layout.content_padding_right)
	local em = Screen:scaleBySize(self.font_size) -- the height of the letters of the definition

	-- As tall as the reader allows, but not over the selected text, unless more than half of the screen is asked for: that
	-- cannot leave a word in the middle free.
	local gap = Screen:scaleBySize(8) -- between the card and the text
	local text_top, text_bottom = getSelectedArea(self.boxes)
	local max_height = math.floor(screen_height * self.card_height_ratio) - edge_margin
	if text_top and not self.center_on_screen and self.card_height_ratio <= 0.5 then
		max_height = math.min(max_height,
			(self.anchor_top and text_top or screen_height - text_bottom) - gap - edge_margin)
	end
	self.is_low = max_height < LOW_CARD * em

	-- The rows above the definition and those below it. The definition gets the height that they leave, but never less than
	-- two lines.
	local above, below = VerticalGroup:new({ align = "left" }), VerticalGroup:new({ align = "left" })
	local function addGap(rows, height)
		table.insert(rows, VerticalSpan:new({ width = math.floor(height + 0.5) }))
	end
	local function addRow(rows, widget)
		table.insert(rows, HorizontalGroup:new({ HorizontalSpan:new({ width = layout.content_padding_left }), widget }))
	end
	self.buttons = {} -- [id of a button] = its widget
	self.button_rows = {} -- see updateButton
	local function addButtonRow(rows, buttons, make)
		table.insert(self.button_rows, { rows = rows, index = #rows, buttons = buttons, make = make })
	end
	local function newRule(width, thickness, color)
		return LineWidget:new({ background = color, dimen = Geom:new({ w = width, h = math.max(1, thickness) }) })
	end

	-- The Kindle style has no frame, only a rule along the edge that borders on the page.
	if layout.top_border_only and (self.center_on_screen or not self.anchor_top) then
		table.insert(above, newRule(inner_width, border, border_color))
	end
	addGap(above, layout.panel_padding_top)

	-- The words that led here, or a title; and the buttons of the Kindle style.
	local top_rows, tab_row = {}, nil
	if self.custom_title then
		table.insert(top_rows, TextWidget:new({
			text = self.custom_title,
			face = Font:getFace("cfont", layout.breadcrumb_font_size),
			bold = true,
		}))
	else
		self.trail = self:makeBreadcrumb(content_width)
		table.insert(top_rows, self.trail)
		if self.kindle_tabs and #self.kindle_tabs > 0 then
			table.insert(top_rows, self:makeKindleTabsRow(content_width))
			tab_row = #top_rows
		end
	end
	for index, widget in ipairs(top_rows) do
		if index > 1 then
			addGap(above, Screen:scaleBySize(6))
		end
		addRow(above, widget)
		if index == tab_row then
			addButtonRow(above[#above], self.kindle_tabs, function()
				return self:makeKindleTabsRow(content_width)
			end)
		end
	end
	if #top_rows > 0 then
		addGap(above, layout.breadcrumb_gap)
		table.insert(above, newRule(inner_width, layout.button_row_separator_width, layout.breadcrumb_separator_color))
		addGap(above, layout.breadcrumb_bottom_margin)
	end

	self.heading = self:makeHeading(content_width)
	if self.dictionary_name and not layout.dictionary_at_end then
		table.insert(self.heading, self:makeDictionaryName(content_width))
	end
	if self.heading_callback then
		self.heading = TapArea:new({ width = content_width, callback = self.heading_callback, self.heading })
	else
		self.heading = newArea(self.heading)
	end
	addRow(above, self.heading)
	addGap(above, layout.heading_gap * em)
	if layout.heading_rule_color then
		addRow(above, newRule(content_width, Screen:scaleBySize(1), layout.heading_rule_color))
	end
	addGap(above, layout.definition_gap * em)

	local name_below
	if self.dictionary_name and layout.dictionary_at_end and not self.is_name_in_heading then
		addGap(below, layout.dictionary_gap * em)
		if layout.dictionary_rule_color then
			addRow(below, newRule(content_width, Screen:scaleBySize(1), layout.dictionary_rule_color))
			addGap(below, Screen:scaleBySize(4))
		end
		name_below = newArea(self:makeDictionaryName(content_width))
		addRow(below, name_below)
	end
	addGap(below, layout.text_button_gap)
	for _, buttons in ipairs({ self.extra_actions or {}, self.actions or {} }) do
		if #buttons > 0 then
			if not layout.top_border_only then
				table.insert(below, newRule(inner_width, layout.button_row_separator_width, layout.body_separator_color))
			end
			table.insert(below, self:makeButtons(inner_width, buttons))
			addButtonRow(below, buttons, function()
				return self:makeButtons(inner_width, buttons)
			end)
		end
	end
	addGap(below, layout.panel_padding_bottom)
	if layout.top_border_only and (self.center_on_screen or self.anchor_top) then
		table.insert(below, newRule(inner_width, border, border_color))
	end

	local fixed_height = above:getSize().h + below:getSize().h + 2 * frame_border
	self.htmlwidget = Card.newPage({
		html_body = self.html_body,
		css = self.css,
		html_resource_directory = self.html_resource_directory,
		font_size = self.font_size,
		width = content_width,
		height = math.max(max_height - fixed_height, math.ceil(2 * LINE_HEIGHT * em) + Screen:scaleBySize(4)),
		dialog = self,
		link_tapped_callback = self.link_tapped_callback,
	})
	if self.start_at > 0 then
		self.htmlwidget:scrollToRatio(self.start_at)
	end
	self.last_text = name_below or self.htmlwidget
	self.height = fixed_height + self.htmlwidget:getSize().h

	local rows = VerticalGroup:new({ align = "left", above })
	addRow(rows, self.htmlwidget)
	table.insert(rows, below)
	table.insert(rows, HorizontalSpan:new({ width = inner_width })) -- nothing else reaches the edge if there is no button
	self.container = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = frame_border,
		color = border_color,
		radius = layout.card_radius,
		margin = 0,
		padding = 0,
		rows,
	})
	local card_row = HorizontalGroup:new({
		HorizontalSpan:new({ width = side_margin }),
		self.container,
		HorizontalSpan:new({ width = side_margin }),
	})

	if self.center_on_screen then
		self[1] = CenterContainer:new({
			dimen = Screen:getSize(),
			card_row,
		})
		return
	end
	local y
	if text_top and self.popup_position_mode ~= "screen_edge" then
		y = self.anchor_top and text_top - gap - self.height or text_bottom + gap
	else
		y = self.anchor_top and edge_margin or screen_height
	end
	y = math.floor(math.max(edge_margin, math.min(y, screen_height - edge_margin - self.height)))
	self.area = Geom:new({ x = side_margin, y = y, w = self.width, h = self.height }) -- known before it is painted
	self[1] = VerticalGroup:new({
		VerticalSpan:new({ width = y }),
		card_row,
	})
end

-- A piece of text in the card's font. size: relative to the definition. beside: a text whose line it shares.
function Card:makeText(text, size, fields)
	local face, bold = getFont(self.font_family, self.font_size * size, fields.bold, fields.italic)
	local beside = fields.beside
	return TextWidget:new({
		text = text,
		face = face,
		bold = bold,
		fgcolor = fields.color,
		padding = 0,
		max_width = fields.max_width,
		auto_para_direction = true,
		forced_baseline = beside and beside:getBaseline(),
		forced_height = beside and (beside.getLineHeight and beside:getLineHeight() or beside:getSize().h),
	})
end

-- Whether this place is on the text of the card: on the heading, the definition or the name of the dictionary.
function Card:isOnText(pos)
	local first, last = self.heading.dimen, self.last_text.dimen
	return first ~= nil and last ~= nil and pos.x >= first.x and pos.x < last.x + self.htmlwidget.dimen.w
		and pos.y >= first.y and pos.y < last.y + last.h
end

-- The word of the entry, with what belongs on its line. The word that was asked for goes in front of it, if it is another
-- one, or on a line of its own above.
function Card:makeHeading(width)
	local layout = self._layout
	local gap = Screen:scaleBySize(self.font_size * 0.3)
	local function getWidth(text, size)
		local probe = self:makeText(text, size, {})
		local text_width = probe:getSize().w
		probe:free()
		return text_width
	end

	local at_end, room = {}, width
	if layout.dictionary_at_end and self.counter then
		table.insert(at_end, { text = self.counter, size = layout.counter_size })
	end
	if self.heading_callback then
		table.insert(at_end, { text = "▾", size = 1 })
	end
	for _, item in ipairs(at_end) do
		room = room - gap - getWidth(item.text, item.size)
	end

	local size, word = layout.word_size
	while true do
		word = self:makeText(self.word, size, { bold = true, italic = layout.word_italic })
		local word_width = word:getSize().w
		if word_width <= room then
			break
		end
		word:free()
		if size == 1 then
			word = self:makeLines(self.word, 1, room, 3, { bold = true, italic = layout.word_italic })
			break
		end
		size = math.max(1, math.min(size - 0.02, size * room / word_width))
	end
	room = room - word:getSize().w
	self.headword, self.headword_size = newArea(word), size

	local line = HorizontalGroup:new({ align = "top" })
	local rows = VerticalGroup:new({ align = "left" })
	for _, note in pairs({ self.saved_note, self.note }) do
		table.insert(rows, self:makeLines(note, SMALL_TEXT_SIZE, width, 2, { color = Blitbuffer.COLOR_GRAY_4 }))
	end
	if self.asked_word then
		local sign = self.is_similar_word and "≈" or BD.mirroredUILayout() and "←" or "→"
		local asked_size = layout.word_size * 0.8
		local sign_width = gap + getWidth(sign, asked_size)
		local asked_width = getWidth(self.asked_word, asked_size)
		local needed = asked_width + sign_width + gap
		local fits = needed <= room
		local fields = { color = Blitbuffer.COLOR_GRAY_4, beside = fits and word or nil, max_width = width - sign_width }
		if asked_width > fields.max_width then
			asked_size = math.max(0.5, asked_size * 0.98 * fields.max_width / asked_width)
		end
		local asked = HorizontalGroup:new({
			align = "top",
			self:makeText(self.asked_word, asked_size, fields),
			HorizontalSpan:new({ width = gap }),
			self:makeText(sign, asked_size, fields),
		})
		if fits then
			room = room - needed
			table.insert(line, asked)
			table.insert(line, HorizontalSpan:new({ width = gap }))
		else
			table.insert(rows, asked)
		end
	end
	table.insert(line, self.headword)
	table.insert(rows, line)
	if self.pronunciation then
		local fields = { color = Blitbuffer.COLOR_GRAY_4, beside = word }
		local pronunciation = self:makeText(self.pronunciation, layout.pronunciation_size, fields)
		if gap + pronunciation:getSize().w <= room then
			room = room - gap - pronunciation:getSize().w
			table.insert(line, HorizontalSpan:new({ width = gap }))
			table.insert(line, pronunciation)
		else
			pronunciation:free()
			table.insert(rows, self:makeLines(self.pronunciation, layout.pronunciation_size, width, 3, fields))
		end
	end
	if self.is_low and self.dictionary_name and layout.dictionary_at_end
		and room - 2 * gap > 5 * Screen:scaleBySize(self.font_size) then -- otherwise it gets its line below the definition
		table.insert(at_end, self.counter and 2 or 1, {
			text = self.dictionary_name,
			size = layout.dictionary_size,
			italic = layout.dictionary_italic,
			gap = 2 * gap,
			max_width = room - 2 * gap,
		})
		self.is_name_in_heading = true
	end
	for _, item in ipairs(at_end) do
		table.insert(line, HorizontalSpan:new({ width = item.gap or gap }))
		table.insert(line, self:makeText(item.text, item.size,
			{ italic = item.italic, color = Blitbuffer.COLOR_GRAY_6, beside = word, max_width = item.max_width }))
	end
	return rows
end

-- The word of the headword that is under the finger, or all from there to where it is lifted.
function Card:getHeldPart(from, to)
	local area, lines = self.headword.dimen, self.headword[1]
	if not lines.onHoldStartText then -- KOReader's texts with one line cannot tell, its texts with several lines can
		lines = self:makeLines(self.word, self.headword_size, area.w + Screen:scaleBySize(4), 1,
			{ bold = true, italic = self._layout.word_italic })
		lines.dimen = area
	end
	local function onText(pos)
		return { pos = Geom:new({
			x = math.max(area.x, math.min(pos.x, area.x + area.w - 1)),
			y = math.max(area.y, math.min(pos.y, area.y + area.h - 1)),
		}) }
	end
	local part
	lines:onHoldStartText(nil, onText(from))
	lines:onHoldReleaseText(function(text)
		part = text
	end, onText(to))
	if lines ~= self.headword[1] then
		lines:free()
	end
	return part
end

-- A text that may need more than one line.
function Card:makeLines(text, size, width, max_lines, options)
	local face, bold = getFont(self.font_family, self.font_size * size, options.bold, options.italic)
	local fields = { text = text, face = face, bold = bold, fgcolor = options.color, width = width, auto_para_direction = true }
	local lines = TextBoxWidget:new(fields)
	if lines:getAllLineCount() > max_lines then
		fields.height = max_lines * lines:getLineHeight()
		fields.height_adjust = true
		fields.height_overflow_show_ellipsis = true
		lines:free()
		lines = TextBoxWidget:new(fields)
	end
	return lines
end

-- The dictionary that the entry is from. In the Classic style, the counter stands beside it.
function Card:makeDictionaryName(width)
	local layout = self._layout
	local text = self.dictionary_name
	if self.counter and not layout.dictionary_at_end then
		text = text .. " · " .. self.counter
	end
	local fields = { italic = layout.dictionary_italic, color = layout.dictionary_rule_color and Blitbuffer.COLOR_GRAY_3 }
	local name = self:makeText(text, layout.dictionary_size, fields)
	if name:getSize().w > width then
		name:free()
		name = self:makeLines(text, layout.dictionary_size, width, 3, fields)
	end
	return name
end

--- The text of an entry, as high as it needs to be. If it needs more than the height it may have, it has pages.
-- @param page html_body, css, html_resource_directory and font_size; width and height, the most that it may have; dialog,
--  the window that it stands in; and link_tapped_callback, if links are to do something
-- @return the widget, and whether it has more than one page
function Card.newPage(page)
	-- MuPDF has one parser for pages without mistakes, which does not know tags in capitals, and falls back to the other
	-- one by itself. That one would decode "&amp;lt;" twice.
	local has_capital_tags = page.html_body:find("</?%u") ~= nil
	local widget = ScrollHtmlWidget:new({
		html_body = has_capital_tags and page.html_body:gsub("<BR", "<br") or page.html_body, -- KOReader has a fix for "<br>"
		is_xhtml = not has_capital_tags,
		css = page.css,
		html_resource_directory = page.html_resource_directory,
		default_font_size = Screen:scaleBySize(page.font_size),
		width = page.width,
		height = page.height,
		scroll_bar_width = Screen:scaleBySize(6),
		text_scroll_span = Screen:scaleBySize(8),
		dialog = page.dialog,
		highlight_text_selection = true,
		html_link_tapped_callback = page.link_tapped_callback,
	})
	local text_height = widget:getSinglePageHeight() -- nil if there is more than one page
	if not text_height then
		return widget, true
	end
	-- Cut off below the last line. Laying it out anew at that height would not do: what fits on one page as measured can
	-- need a second one then.
	local height = math.max(text_height, Screen:scaleBySize(page.font_size)) + Screen:scaleBySize(4)
	if height < widget.dimen.h then
		widget.htmlbox_widget.dimen.h = height
		widget.v_scroll_bar.height = height
		widget[1]:resetLayout()
		widget.dimen.h = height
	end
	widget.ges_events.ScrollText = nil -- nothing to scroll: a swipe is for the window
	return widget, false
end

-- The words looked up one from the other, the last one in bold: as many of them as there is room for, and "…" for those
-- before them. A tap on a word goes back to it, a tap on "…" to the last one that it stands for.
function Card:makeBreadcrumb(width)
	local words = self.breadcrumb_labels
	if not words or #words < 2 then
		return nil
	end

	local face = Font:getFace("cfont", self._layout.breadcrumb_font_size)
	local function newWord(index, max_width, text)
		return CardButton:new({
			text = text or words[index],
			face = face,
			bold = index == #words,
			max_width = max_width,
			reach = Screen:scaleBySize(8),
			callback = index < #words and self.breadcrumb_callback and function()
				self.breadcrumb_callback(index)
			end or nil,
		})
	end
	local function newArrow()
		return TextWidget:new({ text = BD.mirroredUILayout() and " ← " or " → ", face = face })
	end
	local start = newWord(0, nil, "…") -- 0: any but the last
	local arrow = newArrow()
	local arrow_width, start_width = arrow:getSize().w, start:getSize().w + arrow:getSize().w
	arrow:free()
	start:free()

	local row = { newWord(#words, math.floor(width * 0.6)) } -- it is in the heading as well, in full
	local room = width - row[1]:getSize().w
	local index = #words - 1
	while index >= 1 do
		local word = newWord(index, math.floor(width / 2))
		local needed = word:getSize().w + arrow_width
		if needed + (index > 1 and start_width or 0) > room then
			word:free()
			break
		end
		table.insert(row, 1, newArrow())
		table.insert(row, 1, word)
		room = room - needed
		index = index - 1
	end
	if index >= 1 then
		table.insert(row, 1, newArrow())
		table.insert(row, 1, newWord(index, nil, "…"))
	end
	return HorizontalGroup:new(row)
end

-- The buttons of the Kindle style, on one line above the heading. The active one stands for the card itself.
function Card:makeKindleTabsRow(width)
	local size = self._layout.breadcrumb_font_size + 2
	local min_gap, max_gap = Screen:scaleBySize(8), Screen:scaleBySize(20)
	local bar_height = Screen:scaleBySize(3)
	local gaps = #self.kindle_tabs - 1

	local function newText(text, tab, text_size)
		return TextWidget:new({ text = text, face = Font:getFace("cfont", text_size), bold = tab.active })
	end
	local probe = newText("X", {}, size)
	local height = probe:getSize().h
	probe:free()
	local labels, labels_width
	local icon_size
	labels, labels_width, size, icon_size = fitLabels(self.kindle_tabs, width - gaps * min_gap, size, size - 2, 8, height, function(...)
		local word = newText(...)
		local word_width = word:getSize().w
		word:free()
		return word_width
	end)
	local gap = gaps > 0 and math.max(min_gap, math.min(max_gap, math.floor((width - labels_width) / gaps))) or 0

	local row = HorizontalGroup:new({})
	for index, tab in ipairs(self.kindle_tabs) do
		local label = labels[index]
		if index > 1 then
			table.insert(row, HorizontalSpan:new({ width = gap }))
		end
		self.buttons[tab.id] = CardButton:new({
			text = label.text,
			icon = label.icon,
			icon_file = label.icon_file,
			icon_size = icon_size,
			face = Font:getFace("cfont", size),
			bold = tab.active,
			fgcolor = not tab.active and Blitbuffer.COLOR_GRAY_4 or nil,
			max_width = label.width,
			width = label.width,
			height = height,
			reach = math.floor(min_gap / 2),
			disabled = tab.disabled,
			callback = tab.callback,
		})
		table.insert(row, VerticalGroup:new({
			self.buttons[tab.id],
			VerticalSpan:new({ width = bar_height }),
			LineWidget:new({
				background = tab.active and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE,
				dimen = Geom:new({ w = label.width, h = bar_height }),
			}),
		}))
	end
	return row
end

-- A row of buttons at the bottom: over the whole width, or side by side at the edge of the text (Kobo).
function Card:makeButtons(width, buttons)
	local layout = self._layout
	local scale = self.font_size / UI_FONT_SIZE
	local height = Screen:scaleBySize(BUTTON_ROW_HEIGHT * scale * (layout.button_height_scale or 1))
	local packed = layout.button_layout_mode == "compact_left"
	local separator_width = packed and 0 or layout.button_row_separator_width
	local padding = Screen:scaleBySize(packed and 8 or 5) -- on both sides of a label
	local margin = packed and layout.content_padding_left - padding or 0

	local room = width - 2 * margin - (#buttons - 1) * separator_width - #buttons * 2 * padding
	local labels, labels_width, size, icon_size = fitLabels(buttons, room,
		math.floor(self.font_size * 0.9), math.ceil(self.font_size * 0.65), 12,
		Screen:scaleBySize(ICON_SIZE * scale * (layout.button_icon_scale or 1)), function(text, _button, text_size)
			local word = self:makeText(text, text_size / self.font_size, { bold = true })
			local word_width = word:getSize().w
			word:free()
			return word_width
		end)
	local face, bold = getFont(self.font_family, size, true)
	local spare = packed and 0 or math.max(0, room - labels_width)

	local row = HorizontalGroup:new({ HorizontalSpan:new({ width = margin }) })
	for index, button in ipairs(buttons) do
		if index > 1 and separator_width > 0 then
			table.insert(row, LineWidget:new({
				background = layout.body_separator_color,
				dimen = Geom:new({ w = separator_width, h = height }),
			}))
		end
		local label = labels[index]
		local widget = CardButton:new({
			text = label.text,
			icon = label.icon,
			icon_file = label.icon_file,
			icon_size = icon_size,
			face = face,
			bold = bold,
			max_width = label.width,
			width = label.width + 2 * padding + math.floor(spare * index / #buttons) - math.floor(spare * (index - 1) / #buttons),
			height = height,
			disabled = button.disabled,
			callback = button.callback,
		})
		self.buttons[button.id] = widget
		table.insert(row, widget)
	end
	return row
end

function Card:onShow()
	UIManager:setDirty(self, function()
		return "ui", self.container.dimen
	end)
end

function Card:onCloseWidget()
	UIManager:setDirty(nil, function()
		return "partial", self.container.dimen
	end)
end

function Card:onClose()
	if self.close_preview_callback then
		return self.close_preview_callback()
	end
	UIManager:close(self)
	return true
end

function Card:onClosePreview()
	return self:onClose()
end

-- The screen was turned, and the word is somewhere else now.
function Card:onScreenResize()
	self:onClose()
end

-- The page of the definition that is shown, in the form of start_at.
function Card:getPosition()
	local pages = self.htmlwidget.htmlbox_widget
	return (pages.page_number - 0.5) / pages.page_count
end

-- Gives the button with the same id, if there is one, another label, or greys it out (disabled = true). The row may have
-- to be laid out anew for it, but the card keeps its size.
function Card:updateButton(new)
	for _, row in ipairs(self.button_rows) do
		for i, old in ipairs(row.buttons) do
			local is_changed = old.label ~= new.label or old.icon_file ~= new.icon_file or new.disabled and not old.disabled
			if old.id == new.id and is_changed then
				new.callback, new.disabled = old.callback, new.disabled or old.disabled
				row.buttons[i] = new
				row.rows[row.index]:free()
				row.rows[row.index] = row.make()
				row.rows:resetLayout()
				UIManager:setDirty(self, function()
					local area, button = self.container.dimen, self.buttons[new.id].dimen
					return "ui", Geom:new({ x = area.x, y = button.y, w = area.w, h = button.h })
				end)
			end
		end
	end
end

function Card:onPrevDictionary()
	if self.prev_callback then
		self.prev_callback()
	end
	return true
end

function Card:onNextDictionary()
	if self.next_callback then
		self.next_callback()
	end
	return true
end

function Card:onTapClose(_arg, ges)
	if
		ges
		and ges.pos
		and self.container
		and self.container.dimen
		and ges.pos:notIntersectWith(self.container.dimen)
	then
		return self:onClosePreview()
	elseif ges and ges.pos and self:isOnText(ges.pos) then
		return self.htmlwidget:onTapScrollText(nil, ges) -- a heading without a menu turns the pages like the definition
	end

	return false
end

function Card:onHoldOnCard(_arg, ges)
	if self.container and self.container.dimen and ges and ges.pos
		and ges.pos:notIntersectWith(self.container.dimen) then
		-- Hold started on the book text behind the card. Returning false is
		-- not enough to select a word there: UIManager only offers gestures
		-- to the topmost window and to always-active ones, never to the
		-- reader underneath, so it has to be handed over.
		return self.hold_outside_callback and self.hold_outside_callback(ges) or false
	end

	self.held_headword = nil
	if ges and ges.pos and self.headword.dimen and not ges.pos:notIntersectWith(self.headword.dimen) then
		self.held_headword = ges.pos:copy()
		return true
	end

	local box = self.htmlwidget and self.htmlwidget.htmlbox_widget
	if not box or not box.onHoldStartText then
		return false
	end
	return box:onHoldStartText(_arg, ges)
end

-- Dragging and releasing belong to the press that started inside the card,
-- even once the finger has slipped past its edge.
function Card:onHoldPanOnCard(_arg, ges)
	if self.held_headword then
		return true
	end
	local box = self.htmlwidget and self.htmlwidget.htmlbox_widget
	if not box or not box.onHoldPanText then
		return false
	end
	return box:onHoldPanText(_arg, ges)
end

function Card:onHoldReleaseOnCard(_arg, ges)
	local box = self.htmlwidget and self.htmlwidget.htmlbox_widget
	if not box or not box.onHoldReleaseText then
		return false
	end

	local selected_text
	local ok = true
	if self.held_headword then
		selected_text = self:getHeldPart(self.held_headword, ges.pos)
		self.held_headword = nil
	else
		ok = box:onHoldReleaseText(function(text)
			selected_text = text
		end, ges)
	end

	if selected_text and selected_text ~= "" and self.lookup_word_callback then
		self.lookup_word_callback(selected_text)
	end

	return ok
end

-- For readers with keys.
function Card:onTapHeading()
	self.heading_callback(self.heading.dimen)
	return true
end

-- The page-turn buttons get here when the definition has no more pages that way: they go on to the next entry, or back
-- to the end of the previous one.
function Card:onNextPage()
	if self.next_callback then
		self.next_callback()
	end
	return true
end

function Card:onPrevPage()
	if self.prev_callback then
		self.prev_callback(1)
	end
	return true
end

function Card:onSwipeFollow(_arg, ges)
	if not ges or not ges.direction then
		return false
	end

	local direction = BD.flipDirectionIfMirroredUILayout(ges.direction)
	if direction == "west" then
		return self:onNextDictionary()
	elseif direction == "east" then
		return self:onPrevDictionary()
	elseif (ges.direction == "north" or ges.direction == "south") and self.htmlwidget.ges_events.ScrollText
		and ges.pos and self:isOnText(ges.pos) then
		return self.htmlwidget:onScrollText(nil, ges)
	elseif self.center_on_screen and (ges.direction == "north" or ges.direction == "south") then
		-- Centered card: either vertical swipe direction dismisses it, since
		-- there's no bottom/top edge it's anchored to.
		return self:onClosePreview()
	elseif ges.direction == (self.anchor_top and "north" or "south") then
		-- Swipe away from wherever the card is currently anchored: down to
		-- dismiss a bottom card, up to dismiss a top card.
		return self:onClosePreview()
	end

	return false
end

-- SmallMenu -----------------------------------------------------
-- The menu beside the selected text (Highlight, Note, Save, ...), on the side
-- that the card leaves free. It looks like a small card: the same font, border
-- and corners. As narrow as its longest label, and centred on the text as far
-- as the screen allows.
local SmallMenu = InputContainer:extend({
	actions = nil, -- its buttons: { id =, text =, other_text = see updateButton, disabled =, callback = }
	lookup = nil, -- the look-up that it belongs to, for main.lua
	boxes = nil, -- of the selected text
	neighbour = nil, -- the area of the card or of KOReader's own dictionary window, see moveAside
	close_callback = nil,
	plugin = nil,

	-- It looks like the card.
	style_id = nil,
	border_thickness = nil,
	border_color = nil,
	font_size = nil,
})

function SmallMenu:init()
	local layout = getPopupStyleLayout(self.style_id)
	local screen_width = Screen:getWidth()

	if Device:isTouchDevice() then
		local range = Geom:new({ x = 0, y = 0, w = screen_width, h = Screen:getHeight() })
		self.ges_events = {
			TapClose = { GestureRange:new({ ges = "tap", range = range }) },
			-- This menu never itself responds to swipe/hold: they are only
			-- registered to hand them to the window behind it (see passOn).
			SwipeFollow = { GestureRange:new({ ges = "swipe", range = range }) },
			HoldStartText = { GestureRange:new({ ges = "hold", range = range }) },
			HoldPanText = { GestureRange:new({ ges = "hold_pan", range = range }) },
			HoldReleaseText = { GestureRange:new({ ges = "hold_release", range = range }) },
		}
	end

	if Device:hasKeys() then
		self.key_events = {
			Close = { { Device.input.group.Back } },
		}
	end

	local border_thickness = self.border_thickness or POPUP_BORDER_THICKNESS_DEFAULT
	local border_color = self.border_color or Blitbuffer.Color8(math.floor((1 - POPUP_BORDER_DARKNESS_DEFAULT) * 255 + 0.5))
	local font_size = self.font_size or UI_FONT_SIZE
	local face = getFont(getFontFamily(self.plugin), font_size)
	local row_height = Screen:scaleBySize(BUTTON_ROW_HEIGHT * (font_size / UI_FONT_SIZE) * (layout.button_height_scale or 1))
	local row_padding = Screen:scaleBySize(4) -- on both sides of a button
	self.margin = layout.card_outer_side_margin -- to the edges of the screen

	-- As wide as its longest label, if the screen is.
	local label_width = 0
	for _, action in ipairs(self.actions) do
		for _, text in ipairs({ action.text, action.other_text }) do
			local probe = TextWidget:new({ text = text, face = face })
			label_width = math.max(label_width, probe:getSize().w)
			probe:free()
		end
	end
	local button_width = math.min(
		math.max(Screen:scaleBySize(56), label_width + 2 * Size.padding.large),
		screen_width - 2 * (self.margin + border_thickness + row_padding))

	local rows = {}
	self.buttons = {} -- their widgets, in the order of the actions
	for index, action in ipairs(self.actions) do
		if index > 1 then
			table.insert(rows, LineWidget:new({
				background = border_color,
				dimen = Geom:new({ w = button_width + 2 * row_padding, h = border_thickness }),
			}))
		end
		local button = CardButton:new({
			text = action.text,
			face = face,
			max_width = button_width - 2 * Size.padding.button,
			width = button_width,
			height = row_height,
			disabled = action.disabled,
			callback = action.callback,
		})
		self.buttons[index] = button
		table.insert(rows, HorizontalGroup:new({
			HorizontalSpan:new({ width = row_padding }),
			button,
			HorizontalSpan:new({ width = row_padding }),
		}))
	end

	self.card = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = border_thickness,
		color = border_color,
		radius = layout.card_radius,
		padding = 0,
		VerticalGroup:new(rows),
	})
	self:moveAside(self.neighbour)
end

-- Goes to a place beside the selected text where it leaves the text visible and, if there is any room for that, the area
-- of the other window as well: on the other side of the text, or on the same side, this or that side of the window.
-- It stays where it is as long as it is not in the way there. Returns whether it has moved.
function SmallMenu:moveAside(neighbour)
	local width, height = self.card:getSize().w, self.card:getSize().h
	local function leavesFree(y, top, bottom)
		return y + height <= top or y >= bottom
	end
	local function leavesWindowFree(y)
		return not neighbour or leavesFree(y, neighbour.y, neighbour.y + neighbour.h)
	end
	if self.y and leavesWindowFree(self.y) then
		return false
	end
	local min, max_x, max_y = self.margin, Screen:getWidth() - self.margin - width, Screen:getHeight() - self.margin - height
	local top, bottom, left, right = getSelectedArea(self.boxes)
	if not top then -- a word that was typed: right beside the window
		local area = neighbour or { x = 0, y = min, w = Screen:getWidth(), h = 0 }
		top, bottom, left, right = area.y, area.y + area.h, area.x, area.x + area.w
	end

	local gap = Screen:scaleBySize(8) -- less if it does not fit otherwise
	local function getPlaceAbove(area_top)
		return math.max(min, area_top - gap - height)
	end
	local function getPlaceBelow(area_bottom)
		return math.min(max_y, area_bottom + gap)
	end
	local is_above = neighbour ~= nil and neighbour.y < top -- is the other window?
	local places = is_above and { getPlaceBelow(bottom), getPlaceAbove(top), getPlaceAbove(neighbour.y) }
		or { getPlaceAbove(top), getPlaceBelow(bottom), neighbour and getPlaceBelow(neighbour.y + neighbour.h) }
	local x, y = math.max(min, math.min((left + right - width) / 2, max_x)), nil
	for _, place in ipairs(places) do
		if not y and leavesFree(place, top, bottom) and leavesWindowFree(place) then
			y = place
		end
	end
	if not y then
		-- To the right or to the left of the text, at the edge of the screen where the window leaves more room.
		y = neighbour and neighbour.y < Screen:getHeight() - neighbour.y - neighbour.h and max_y or min
		if right + gap <= max_x then
			x = right + gap
		elseif left - gap - width >= min then
			x = left - gap - width
		end
	end

	x, y = math.floor(x), math.floor(y)
	if self.x == x and self.y == y then
		return false
	end
	self.x, self.y = x, y
	self[1] = VerticalGroup:new({
		VerticalSpan:new({ width = y }),
		HorizontalGroup:new({
			allow_mirroring = false, -- in a right-to-left interface
			HorizontalSpan:new({ width = x }),
			self.card,
		}),
	})
	return true
end

function SmallMenu:onShow()
	UIManager:setDirty(self, function()
		return "ui", self.card.dimen
	end)
end

function SmallMenu:onCloseWidget()
	if self.card.dimen then -- it has been painted
		UIManager:setDirty(nil, "partial", self.card.dimen:copy()) -- it may be shown again somewhere else, see moveAside
	end
end

-- key: "Back", if that has closed it. One press closes the card as well, and leads back to the book.
function SmallMenu:onClose(_arg, key)
	UIManager:close(self)
	if self.close_callback then
		self.close_callback()
	end
	local card = key and self.plugin.current_popup
	if card and UIManager:isWidgetShown(card) then
		card:onClose()
	end
	return true
end

function SmallMenu:onScreenResize()
	self:onClose()
end

-- Shows the other text of a button, or the usual one again.
function SmallMenu:updateButton(id, shows_other)
	for i, action in ipairs(self.actions) do
		local button, text = self.buttons[i], shows_other and action.other_text or action.text
		if action.id == id and button.text ~= text then
			button:setText(text)
			UIManager:setDirty(self, function()
				return "ui", button.dimen
			end)
		end
	end
end

function SmallMenu:getWindowBehind()
	local windows = UIManager._window_stack or {}
	for i = #windows, 2, -1 do
		if windows[i].widget == self then
			return windows[i - 1].widget
		end
	end
end

-- This menu has no use for swipes, long-presses and most keys, nor for taps beside it. They are meant for the window
-- right behind it: the card, or KOReader's own dictionary window while the card is turned off. UIManager only offers them
-- to the window on top, so they are handed on from here.
function SmallMenu:passOn(event_name, input)
	local below = self:getWindowBehind()
	if below and below ~= self.plugin.ui then
		below:handleEvent(Event:new(event_name, input))
		if below.dict_frame and not UIManager:isWidgetShown(below) then
			self:onClose() -- KOReader's window has closed, as it does for Shift and Back
		end
	elseif event_name == "Gesture" and input.ges == "hold" then
		return self.plugin:restartSelection(input) -- only the book is behind it
	end
	return true
end

function SmallMenu:onKeyPress(key)
	return InputContainer.onKeyPress(self, key) or self:passOn("KeyPress", key)
end

function SmallMenu:onKeyRepeat(key)
	return InputContainer.onKeyRepeat(self, key) or self:passOn("KeyRepeat", key)
end

function SmallMenu:onSwipeFollow(_arg, ges)
	return self:passOn("Gesture", ges)
end

-- A long-press on the menu itself is not meant for anything behind it. Where
-- the finger went down decides that for the whole gesture, so a selection
-- being dragged in the card is not cut off when it passes over the menu.
function SmallMenu:onHoldStartText(_arg, ges)
	self.held_on_menu = not ges.pos:notIntersectWith(self.card.dimen)
	return self.held_on_menu or self:passOn("Gesture", ges)
end

function SmallMenu:onHoldPanText(_arg, ges)
	return self.held_on_menu or self:passOn("Gesture", ges)
end

function SmallMenu:onHoldReleaseText(_arg, ges)
	return self.held_on_menu or self:passOn("Gesture", ges)
end

-- A tap beside this menu closes it, unless it is on the card, which goes on beside it.
function SmallMenu:onTapClose(_arg, ges)
	if not ges.pos:notIntersectWith(self.card.dimen) then
		return true -- between two buttons
	end
	local card = self.plugin.current_popup
	local card_area = card and card.container and card.container.dimen
	if card_area and not ges.pos:notIntersectWith(card_area) then
		return self:passOn("Gesture", ges)
	end
	local below = self:getWindowBehind()
	self:onClose()
	if below and below ~= self.plugin.ui then
		below:handleEvent(Event:new("Gesture", ges))
	end
	return true
end

Card.SmallMenu = SmallMenu
-- The styles with their names, in the order of the settings menu.
function Card.getStyles()
	return {
		{ id = POPUP_STYLE_CLASSIC, text = _("Classic") },
		{ id = POPUP_STYLE_KOBO, text = _("Kobo") },
		{ id = POPUP_STYLE_KINDLE, text = _("Kindle") },
	}
end
function Card.hasStyle(style_id)
	return POPUP_STYLE_LAYOUT[style_id] ~= nil
end
Card.STYLE_DEFAULT = POPUP_STYLE_DEFAULT
Card.STYLE_KOBO = POPUP_STYLE_KOBO
Card.STYLE_KINDLE = POPUP_STYLE_KINDLE
Card.FONT_SIZE = UI_FONT_SIZE
Card.getFontFamily = getFontFamily
Card.getFontCss = getFontCss
Card.getListIndent = getListIndent

return Card
