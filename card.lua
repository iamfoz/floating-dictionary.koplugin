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
local SMALLEST_BUTTON_SIZE = 12 -- of the texts on them, the smallest one that the definition can have
local BUTTON_TEXT_MARGIN = Screen:scaleBySize(4) -- between a text and the lines beside its button
local LINE_HEIGHT = 1.3 -- of the definition, see cardhtml.lua
local LOW_CARD = 14 -- so many times the height of the letters: a card with less room, as on a screen held sideways, saves lines
local POPUP_BORDER_THICKNESS_DEFAULT = Size.border.thin
local POPUP_BORDER_DARKNESS_DEFAULT = 1.0
-- The trail of look-ups at the top of the card ("... -> Patas -> Pelo -> ADN").
local BREADCRUMB_ELLIPSIS_TEXT = "..."
local ICON_SEARCH = "appbar.search"

local POPUP_STYLE_CLASSIC = "classic"
local POPUP_STYLE_KOBO = "kobo"
-- "Kindle": word on top, definition body, dictionary source citation last
-- (flush left, hairline rule above it) -- the same order as Kobo, just with
-- the reference screenshot's own typography instead of Kobo's.
local POPUP_STYLE_KINDLE = "kindle"
local POPUP_STYLE_DEFAULT = POPUP_STYLE_CLASSIC

-- Order here is also the order styles are listed in the settings menu.
local POPUP_STYLES = {
	{ id = POPUP_STYLE_CLASSIC, text = _("Classic") },
	{ id = POPUP_STYLE_KOBO, text = _("Kobo") },
	{ id = POPUP_STYLE_KINDLE, text = _("Kindle") },
}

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
		-- Horizontal gap between compact buttons (Classic instead uses a
		-- full-height hairline separator between every button; Kobo has no
		-- separators at all in the reference image, just even spacing).
		button_compact_gap = Screen:scaleBySize(14),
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

-- Button helpers -------------------------------------------------------------
-- ButtonTable only supports icons from KOReader's global icon search path.
-- This small button keeps the same visual structure but can also render an
-- SVG/PNG from this plugin's own icons/ folder via IconWidget's file field.

local PreviewButton = InputContainer:extend({
	text = nil,
	icon = nil,
	icon_file = nil,
	face = nil, -- optional Font face for the text fallback label; defaults to cfont
	disabled = false, -- greys the icon out and makes the tap a no-op
	width = nil,
	-- When true (and width is nil), the button sizes itself to its actual
	-- icon/label size plus padding instead of falling back to the fixed
	-- 80px slot width below. Used by the Kobo footer's compact, naturally-
	-- sized, left-packed buttons.
	auto_width = false,
	-- When true, a text label is NEVER truncated with "...": if the label is
	-- wider than the slot it was given (width), the button simply grows to
	-- fit the whole text instead of clipping it.
	no_truncate = false,
	max_text_width = nil, -- a longer label loses its end, even with no_truncate
	height = Screen:scaleBySize(48),
	icon_width = nil,
	icon_height = nil,
	align = "center", -- "center" (default, used for footer icons) or "left" (text rows)
	bold = true, -- text-label buttons are bold by default; pass false for a plain-weight label
	fgcolor = nil, -- optional explicit text color for a text-fallback label (e.g. the Kindle
	              -- style's inactive tabs); falls back to the disabled/normal default below
	callback = nil,
	show_parent = nil,
})

function PreviewButton:init()
	-- Borderless buttons: keep the touch area, but remove the visible
	-- button frame so the footer looks like a native icon toolbar.
	local bordersize = 0
	local padding_h = Size.padding.button
	local padding_v = Size.padding.button
	local auto_width = self.width == nil and self.auto_width
	-- With auto_width there is deliberately NO outer width yet: the label's
	-- own natural size decides it below. (The previous expression
	-- `self.width or (auto_width and nil) or 80px` always evaluated to the
	-- fixed 80px fallback when auto_width was true, because `x and nil` is
	-- always nil -- which capped the label's max_width at ~80px and is the
	-- real cause of custom Button Text showing up as "Tradu...".)
	local outer_w
	if not auto_width then
		outer_w = self.width or Screen:scaleBySize(80)
	end
	local outer_h = self.height or Screen:scaleBySize(48)
	-- With an explicit/fallback width, size the label to fit inside it as
	-- before. With auto_width, there's no outer_w yet -- the label's own
	-- natural size *is* inner_w, computed just below once the label exists.
	local inner_w = outer_w and math.max(1, outer_w - 2 * bordersize - 2 * padding_h) or nil
	local inner_h = math.max(1, outer_h - 2 * bordersize - 2 * padding_v)
	local label
	local is_text_label = not self.icon_file and not self.icon

	if self.icon_file then
		label = IconWidget:new({
			file = self.icon_file,
			width = self.icon_width,
			height = self.icon_height,
			alpha = true,
			is_icon = true,
			-- Very light gray when there's nothing to do, full black/solid
			-- once the action becomes available again.
			dim = self.disabled,
		})
	elseif self.icon then
		label = IconWidget:new({
			icon = self.icon,
			width = self.icon_width,
			height = self.icon_height,
			alpha = true,
			dim = self.disabled,
		})
	else
		label = TextWidget:new({
			text = self.text or "",
			face = self.face or Font:getFace("cfont", UI_FONT_SIZE),
			bold = self.bold,
			max_width = self.max_text_width or (not self.no_truncate) and inner_w or nil,
			fgcolor = self.fgcolor or (self.disabled and Blitbuffer.COLOR_LIGHT_GRAY or nil),
		})
	end

	-- no_truncate: the label was built without any max_width, so if it turns
	-- out wider than the slot, grow the slot to the label instead of ever
	-- clipping the end of the text.
	if self.no_truncate and is_text_label and not auto_width and inner_w then
		local natural = label:getSize()
		if natural and natural.w and natural.w > inner_w then
			inner_w = natural.w
			outer_w = inner_w + 2 * bordersize + 2 * padding_h
		end
	end

	if auto_width then
		-- Natural size: whatever the icon/text label actually measures at,
		-- no stretching to a fixed slot width.
		local label_size = label:getSize()
		inner_w = math.max(1, (label_size and label_size.w or 0))
		outer_w = inner_w + 2 * bordersize + 2 * padding_h
	end

	self.label_widget = label

	local content
	if self.align == "left" and is_text_label then
		-- Pad the label out to the full row width with an invisible span
		-- instead of centering it, so text (like a row's name/checkbox)
		-- hugs the left edge while the row itself still reserves the same
		-- fixed width as any other chip next to it.
		local label_size = label:getSize()
		local spacer_width = math.max(0, inner_w - (label_size and label_size.w or 0))
		content = CenterContainer:new({
			dimen = Geom:new({ w = inner_w, h = inner_h }),
			HorizontalGroup:new({
				label,
				HorizontalSpan:new({ width = spacer_width }),
			}),
		})
	else
		content = CenterContainer:new({
			dimen = Geom:new({ w = inner_w, h = inner_h }),
			label,
		})
	end

	-- No background of its own: the card behind it is already white, and a
	-- white box here would paint over the card's rounded corners.
	self.frame = FrameContainer:new({
		show_parent = self.show_parent,
		bordersize = bordersize,
		padding_left = padding_h,
		padding_right = padding_h,
		padding_top = padding_v,
		padding_bottom = padding_v,
		content,
	})

	self.dimen = self.frame:getSize()
	self[1] = self.frame
	self.ges_events = {
		TapSelectButton = {
			GestureRange:new({
				ges = "tap",
				range = self.dimen,
			}),
		},
	}
end

function PreviewButton:onTapSelectButton()
	if self.disabled then
		return true
	end
	if self.callback then
		self.callback()
	end
	return true
end

-- Breadcrumb word: a bare tappable label (no border/background/padding),
-- used for each clickable step of the cascade breadcrumb trail. The last
-- word in the trail is rendered bold and passed no callback (it's the
-- current lookup, not a place to go "back" to).
local BreadcrumbWord = InputContainer:extend({
	text = nil,
	face = nil,
	bold = false,
	fgcolor = nil, -- optional explicit text color; used by the Kindle style's tab
	              -- row (see makeKindleTabsRow) to gray out the inactive tabs
	max_width = nil, -- a longer text loses its end
	callback = nil,
})

function BreadcrumbWord:init()
	local label = TextWidget:new({
		text = self.text or "",
		face = self.face,
		bold = self.bold,
		max_width = self.max_width,
		fgcolor = self.fgcolor,
	})
	self.label_widget = label
	self.dimen = label:getSize()
	self[1] = label

	if self.callback then
		self.ges_events = {
			TapBreadcrumbWord = {
				GestureRange:new({ ges = "tap", range = self.dimen }),
			},
		}
	end
end

function BreadcrumbWord:onTapBreadcrumbWord()
	if self.callback then
		self.callback()
	end
	return true
end

-- The most that a text may be wide for texts of these widths to fit into `room` together, so that only the longest ones
-- lose their ends; or nil if all of them fit.
local function getTextLimit(widths, room)
	table.sort(widths)
	for i, width in ipairs(widths) do
		local share = math.floor(room / (#widths - i + 1))
		if width > share then
			return math.max(1, share)
		end
		room = room - width
	end
end

-- Card -------------------------------------------------------------------------

-- A frame that cannot be seen, but knows where on the screen its content stands.
local function newArea(content)
	return FrameContainer:new({ bordersize = 0, margin = 0, padding = 0, content })
end

local Card = InputContainer:extend({
	-- The entry
	word = "", -- the headword
	pronunciation = nil, -- stands beside it, if the style takes it out of the definition
	counter = nil, -- "2/3", if there are several entries
	dictionary_name = nil,
	html_body = "", -- the definition
	css = nil,
	html_resource_directory = nil, -- where the dictionary keeps its pictures
	result_count = 1,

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
	kindle_tabs = nil, -- the buttons of the Kindle style: { label =, active =, callback = }

	-- What it does
	actions = nil, -- the buttons at the bottom: { spec = { icon | icon_file | text, disabled }, callback = }
	prev_callback = nil,
	next_callback = nil,
	open_callback = nil,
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
			-- Physical page-turn keys. The inner ScrollHtmlWidget already maps
			-- PgFwd/PgBack to scroll down/up inside the current definition and
			-- (as a child) sees the key first; it only lets the key bubble up
			-- to this popup once it can't scroll any further. These two
			-- entries catch exactly that case and move to the next/previous
			-- dictionary, mirroring west/east swipes (and KOReader's own
			-- DictQuickLookup). Without them the key fell through to the
			-- reader underneath and never reached the next dictionary.
			ReadPrevResult = { { Device.input.group.PgBack } },
			ReadNextResult = { { Device.input.group.PgFwd } },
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

	-- As tall as the reader allows, but not over the selected text.
	local gap = Screen:scaleBySize(8) -- between the card and the text
	local text_top, text_bottom = getSelectedArea(self.boxes)
	local max_height = math.floor(screen_height * self.card_height_ratio) - edge_margin
	if text_top and not self.center_on_screen then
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
	local function newRule(width, thickness, color)
		return LineWidget:new({ background = color, dimen = Geom:new({ w = width, h = math.max(1, thickness) }) })
	end

	-- The Kindle style has no frame, only a rule along the edge that borders on the page.
	if layout.top_border_only and (self.center_on_screen or not self.anchor_top) then
		table.insert(above, newRule(inner_width, border, border_color))
	end
	addGap(above, layout.panel_padding_top)

	-- The words that led here, or a title; and the buttons of the Kindle style.
	local top_rows = {}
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
		end
	end
	for index, widget in ipairs(top_rows) do
		if index > 1 then
			addGap(above, Screen:scaleBySize(6))
		end
		addRow(above, widget)
	end
	if #top_rows > 0 then
		addGap(above, layout.breadcrumb_gap)
		table.insert(above, newRule(inner_width, layout.button_row_separator_width, layout.breadcrumb_separator_color))
		addGap(above, layout.breadcrumb_bottom_margin)
	end

	self.heading = newArea(self:makeHeading(content_width))
	addRow(above, self.heading)
	if self.dictionary_name and not layout.dictionary_at_end then
		addRow(above, self:makeDictionaryName(content_width))
	end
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
	if not layout.top_border_only then
		table.insert(below, newRule(inner_width, layout.button_row_separator_width, layout.body_separator_color))
	end
	table.insert(below, self:makeButtons(inner_width))
	addGap(below, layout.panel_padding_bottom)
	if layout.top_border_only and (self.center_on_screen or self.anchor_top) then
		table.insert(below, newRule(inner_width, border, border_color))
	end

	local fixed_height = above:getSize().h + below:getSize().h + 2 * frame_border
	self.htmlwidget = self:makeHtmlWidget(content_width,
		math.max(max_height - fixed_height, math.ceil(2 * LINE_HEIGHT * em) + Screen:scaleBySize(4)))
	self:cropToText()
	self.last_text = name_below or self.htmlwidget
	self.height = fixed_height + self.htmlwidget:getSize().h

	local rows = VerticalGroup:new({ align = "left", above })
	addRow(rows, self.htmlwidget)
	table.insert(rows, below)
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
	y = math.max(edge_margin, math.min(y, screen_height - edge_margin - self.height))
	self[1] = VerticalGroup:new({
		VerticalSpan:new({ width = math.floor(y) }),
		card_row,
	})
end

-- Whether this place is on the text of the card: on the heading, the definition or the name of the dictionary.
function Card:isOnText(pos)
	local first, last = self.heading.dimen, self.last_text.dimen
	return first ~= nil and last ~= nil and pos.x >= first.x and pos.x < last.x + self.htmlwidget.dimen.w
		and pos.y >= first.y and pos.y < last.y + last.h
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

-- The headword, as large as the style wants it, or a little smaller to keep it on one line, or else on several lines.
-- Beside it the counter, and the pronunciation if there is room for it.
function Card:makeHeading(width)
	local layout = self._layout
	local gap = Screen:scaleBySize(self.font_size * 0.3)
	local room, counter = width, layout.dictionary_at_end and self.counter
	if counter then
		local probe = self:makeText(counter, layout.counter_size, {})
		room = width - gap - probe:getSize().w
		probe:free()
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

	self.headword, self.headword_size = newArea(word), size
	local line = HorizontalGroup:new({ align = "top", self.headword })
	local rows = VerticalGroup:new({ align = "left", line })
	if self.pronunciation then
		local fields = { color = Blitbuffer.COLOR_GRAY_4, beside = word }
		local pronunciation = self:makeText(self.pronunciation, layout.pronunciation_size, fields)
		if word:getSize().w + gap + pronunciation:getSize().w <= room then
			table.insert(line, HorizontalSpan:new({ width = gap }))
			table.insert(line, pronunciation)
		else
			pronunciation:free()
			table.insert(rows, self:makeLines(self.pronunciation, layout.pronunciation_size, width, 3, fields))
		end
	end
	if counter then
		table.insert(line, HorizontalSpan:new({ width = gap }))
		table.insert(line, self:makeText(counter, layout.counter_size, { color = Blitbuffer.COLOR_GRAY_6, beside = word }))
	end
	if self.dictionary_name and layout.dictionary_at_end and self.is_low then
		local rest = width - line:getSize().w - 2 * gap
		line:resetLayout()
		if rest > 5 * Screen:scaleBySize(self.font_size) then -- otherwise it gets its line below the definition after all
			table.insert(line, HorizontalSpan:new({ width = 2 * gap }))
			table.insert(line, self:makeText(self.dictionary_name, layout.dictionary_size,
				{ italic = layout.dictionary_italic, color = Blitbuffer.COLOR_GRAY_6, beside = word, max_width = rest }))
			self.is_name_in_heading = true
		end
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

function Card:makeHtmlWidget(width, height)
	-- MuPDF has one parser for pages without mistakes, which does not know tags in capitals, and falls back to the other
	-- one by itself. That one would decode "&amp;lt;" twice.
	local has_capital_tags = self.html_body:find("</?%u") ~= nil
	return ScrollHtmlWidget:new({
		html_body = has_capital_tags and self.html_body:gsub("<BR", "<br") or self.html_body, -- KOReader has a fix for "<br>"
		is_xhtml = not has_capital_tags,
		css = self.css,
		html_resource_directory = self.html_resource_directory,
		default_font_size = Screen:scaleBySize(self.font_size),
		width = width,
		height = height,
		scroll_bar_width = Screen:scaleBySize(6),
		text_scroll_span = Screen:scaleBySize(8),
		dialog = self,
		highlight_text_selection = true,
		html_link_tapped_callback = self.link_tapped_callback,
	})
end

-- Cuts the page with the definition off below its last line. Laying it out anew at that height would not do: what fits
-- on one page as measured can need a second one then.
function Card:cropToText()
	local widget = self.htmlwidget
	local text_height = widget:getSinglePageHeight() -- nil if there is more than one page
	local height = text_height and math.max(text_height, Screen:scaleBySize(self.font_size)) + Screen:scaleBySize(4)
	if height and height < widget.dimen.h then
		widget.htmlbox_widget.dimen.h = height
		widget.v_scroll_bar.height = height
		widget[1]:resetLayout()
		widget.dimen.h = height
	end
end

-- Builds the cascade breadcrumb strip (e.g. "... -> Patas -> Pelo -> ADN ->
-- Vivo -> Hidrocarburo"), or returns nil when there's nothing to show (fewer
-- than 2 steps in the trail). Words are built from the *end* backwards so the
-- most recent lookup (always kept, always bold) is guaranteed to fit; older
-- words are added while there's still room, and a leading "..." replaces
-- whatever didn't fit. The whole thing never exceeds `width`.
function Card:makeBreadcrumb(width)
	local labels = self.breadcrumb_labels
	if type(labels) ~= "table" or #labels <= 1 then
		return nil
	end

	local layout = self._layout
	local face = Font:getFace("cfont", layout.breadcrumb_font_size)
	local count = #labels
	local arrow_text = BD.mirroredUILayout() and " ← " or " → "

	local function measure(text, bold, max_width)
		local probe = TextWidget:new({ text = text, face = face, bold = bold, max_width = max_width })
		local w = probe:getSize().w
		probe:free()
		return w
	end

	local arrow_w = measure(arrow_text, false)
	local ellipsis_w = measure(BREADCRUMB_ELLIPSIS_TEXT, false)

	-- The current word and the one to go back to are always there. If one of them is a sentence, it loses its end.
	local room = width - arrow_w - (count > 2 and ellipsis_w + arrow_w or 0)
	local max_widths = { [count] = room - math.min(measure(labels[count - 1], false), math.floor(width / 3)) }
	max_widths[count - 1] = room - measure(labels[count], true, max_widths[count])

	-- Walk backwards from the last (current, bold) word, greedily including
	-- older steps while they still fit alongside their arrow.
	local included_from = count -- lowest index included so far
	local used_width = 0

	for i = count, 1, -1 do
		local is_last = (i == count)
		local word_w = measure(labels[i], is_last, max_widths[i])
		local arrow_cost = is_last and 0 or arrow_w
		local candidate_width = used_width + word_w + arrow_cost

		-- Reserve room for a leading "... -> " unless this is already word 1
		-- (in which case there's nothing left to truncate, so no ellipsis
		-- needed and the full trail is used as-is).
		local reserve = (i > 1) and (ellipsis_w + arrow_w) or 0

		if i < count and candidate_width + reserve > width then
			break
		end

		used_width = candidate_width
		included_from = i
	end

	local widgets = {}
	local truncated = included_from > 1

	if truncated then
		table.insert(widgets, TextWidget:new({ text = BREADCRUMB_ELLIPSIS_TEXT, face = face }))
		table.insert(widgets, TextWidget:new({ text = arrow_text, face = face }))
	end

	for i = included_from, count do
		local is_last = (i == count)
		if is_last then
			table.insert(widgets, BreadcrumbWord:new({ text = labels[i], face = face, bold = true, max_width = max_widths[i] }))
		else
			table.insert(widgets, BreadcrumbWord:new({
				text = labels[i],
				face = face,
				bold = false,
				max_width = max_widths[i],
				callback = self.breadcrumb_callback and function()
					self.breadcrumb_callback(i)
				end,
			}))
			table.insert(widgets, TextWidget:new({ text = arrow_text, face = face }))
		end
	end

	return HorizontalGroup:new(widgets)
end

-- Kindle style only: renders self.kindle_tabs (see the field comment above)
-- as a left-packed row of plain text tabs, one after another (never
-- stretched to fill the row like the footer's "justify" buttons), matching
-- the reference screenshot's "Dictionary  Wikipedia  Translate  Search"
-- line. "Dictionary" is always first; every other entry is a button the
-- user configured (text buttons AND buttons from other plugins), in exactly
-- the order the user set. Reuses BreadcrumbWord (a bare tappable label, no
-- border/background/padding of its own) instead of PreviewButton
-- specifically so the first tab's text lines up exactly flush with the
-- definition body's own left margin. The active tab (always "Dictionary")
-- is bold/black, carries a relatively thick bar underneath it, and is not
-- tappable; the others are plain-weight, gray, sit flush with the active
-- tab's baseline, and each tap directly runs that action.
--
-- Every tab is as wide as its own full text. If the whole row would be wider
-- than the popup, the gap between tabs shrinks first and, if that still isn't
-- enough, the font size is reduced a step at a time until every full label
-- fits on the one row. Only if even the smallest size is too large do the
-- longest labels lose their ends.
function Card:makeKindleTabsRow(width)
	local tabs = self.kindle_tabs
	if type(tabs) ~= "table" or #tabs == 0 then
		return HorizontalGroup:new({})
	end

	local layout = self._layout
	local base_font_size = layout.breadcrumb_font_size + 2
	local min_font_size = math.max(8, base_font_size - 8)
	local base_gap = Screen:scaleBySize(20)
	local min_gap = Screen:scaleBySize(8)
	local bar_thickness = Screen:scaleBySize(3)
	local bar_gap = Screen:scaleBySize(3)
	local gap_count = #tabs - 1

	-- Total width of all the (full, untruncated) labels at a given font size,
	-- and the width of each.
	local function measureLabels(font_size)
		local face = Font:getFace("cfont", font_size)
		local total, widths = 0, {}
		for _, tab in ipairs(tabs) do
			local probe = TextWidget:new({
				text = tab.label or "",
				face = face,
				bold = tab.active and true or false,
			})
			local size = probe:getSize()
			total = total + (size and size.w or 0)
			table.insert(widths, size and size.w or 0)
			probe:free()
		end
		return face, total, widths
	end

	local function computeGap(labels_total)
		if gap_count <= 0 then
			return 0
		end
		local free = math.floor((width - labels_total) / gap_count)
		return math.max(min_gap, math.min(base_gap, free))
	end

	local font_size = base_font_size
	local face, labels_total, label_widths = measureLabels(font_size)
	local gap = computeGap(labels_total)
	while font_size > min_font_size and labels_total + gap * gap_count > width do
		font_size = font_size - 1
		face, labels_total, label_widths = measureLabels(font_size)
		gap = computeGap(labels_total)
	end
	local max_label_width = getTextLimit(label_widths, width - gap * gap_count)

	local widgets = {}
	for index, tab in ipairs(tabs) do
		if index > 1 then
			table.insert(widgets, HorizontalSpan:new({ width = gap }))
		end

		local label = BreadcrumbWord:new({
			text = tab.label,
			face = face,
			bold = tab.active and true or false,
			-- Explicit pure black for the active tab (rather than leaving
			-- fgcolor nil) so it never reads as a lighter default/gray on
			-- devices where "unset" isn't quite black.
			fgcolor = tab.active and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_GRAY,
			max_width = max_label_width,
			callback = tab.callback,
		})
		local label_width = label:getSize() and label:getSize().w or 0

		-- Underline indicator: a solid bar under the active tab only, the
		-- same width as its label. Inactive tabs get an invisible spacer of
		-- identical height so every tab's label still lines up on the same
		-- baseline regardless of which one is active.
		local indicator
		if tab.active then
			indicator = LineWidget:new({
				background = Blitbuffer.COLOR_BLACK,
				dimen = Geom:new({ w = label_width, h = bar_thickness }),
			})
		else
			indicator = VerticalSpan:new({ width = bar_thickness })
		end

		table.insert(widgets, VerticalGroup:new({
			align = "left",
			label,
			VerticalSpan:new({ width = bar_gap }),
			indicator,
		}))
	end

	return HorizontalGroup:new(widgets)
end

-- How large the buttons of the footer are: as large as the definition, unless they would make the card wider than the
-- screen. Then the gaps between them shrink first (Kobo), and the texts and icons next. If even the smallest size does
-- not help, the longest texts lose their ends.
-- Returns the font of the texts, the size of the icons, the gap, and the most that a text may be wide, or nil if there is
-- no such limit.
function Card:fitButtons(button_specs, width)
	local layout = self._layout
	local gap_count = #button_specs - 1
	local max_gap, text_margin = layout.button_row_separator_width, BUTTON_TEXT_MARGIN
	local room = width - #button_specs * 2 * Size.padding.button
	if layout.button_layout_mode == "compact_left" then
		max_gap, text_margin = layout.button_compact_gap, 0
		room = room - layout.content_padding_left - layout.content_padding_right
	end

	local size = self.font_size
	while true do
		local face = getFont(self.font_family, size)
		local icon_size = math.floor(Screen:scaleBySize(ICON_SIZE * size / UI_FONT_SIZE) * (layout.button_icon_scale or 1))
		local min_gap = math.min(max_gap, Screen:scaleBySize(size * 0.4)) -- with less, two names read like one
		local texts, texts_width, others_width = {}, 0, gap_count * min_gap
		for _, item in ipairs(button_specs) do
			if item.spec.icon_file or item.spec.icon then
				others_width = others_width + icon_size
			else
				local probe = TextWidget:new({ text = item.spec.text or "", face = face, bold = true })
				table.insert(texts, probe:getSize().w)
				probe:free()
				texts_width = texts_width + texts[#texts]
				others_width = others_width + text_margin
			end
		end
		local spare = room - texts_width - others_width
		if spare >= 0 then
			return face, icon_size, math.min(max_gap, min_gap + math.floor(spare / math.max(1, gap_count)))
		elseif size <= SMALLEST_BUTTON_SIZE then
			return face, icon_size, min_gap, getTextLimit(texts, room - others_width)
		end
		local ratio = room / (texts_width + others_width)
		size = math.max(SMALLEST_BUTTON_SIZE, math.min(size - 1, math.floor(size * ratio)))
	end
end

-- Builds the footer row of buttons.
--
-- IMPORTANT (issue: custom Button Text getting truncated like "Traduc..."):
-- in the "justify" layout mode (Classic/Kindle) each button now measures
-- the natural width its own label needs -- using the exact same face/bold
-- settings the button will render with -- and only then distributes any
-- leftover horizontal space evenly between the buttons. When the sum of
-- the natural widths already exceeds the available row width, fitButtons()
-- makes all labels smaller, so a fully visible (non-truncated) label is the
-- preferred outcome in every case. The ellipsis is only a last resort when
-- the sum genuinely cannot fit even at the smallest size.
function Card:makeButtons(width)
	local layout = self._layout
	local scale = self.font_size / UI_FONT_SIZE
	local button_height = Screen:scaleBySize(BUTTON_ROW_HEIGHT * scale)
	local separator_width = layout.button_row_separator_width
	local separator_color = layout.body_separator_color
	local button_specs = {}

	-- Dictionary-navigation (prev/next) and external-plugin buttons now
	-- arrive as ordinary entries inside self.actions, in whatever order and
	-- visibility the user picked from the KOReader settings menu, so they
	-- aren't hardcoded here anymore. The settings gear button has been
	-- removed from this popup; all configuration is managed exclusively
	-- from the KOReader menu.
	for index, action in ipairs(self.actions or {}) do
		table.insert(button_specs, {
			spec = action.spec or { icon = ICON_SEARCH },
			callback = function()
				return self:onActionButton(index)
			end,
		})
	end

	local button_count = #button_specs
	if button_count == 0 then
		-- No footer actions to show at all: render an empty, zero-height
		-- row instead of dividing by zero below.
		return HorizontalGroup:new({})
	end

	local button_face, icon_size, gap, max_text_width = self:fitButtons(button_specs, width)

	-- Kobo's reference footer: small, natural-width icon buttons packed
	-- together and pinned to the left, with the rest of the row left empty
	-- -- never stretched/justified to fill the full width like Classic.
	if layout.button_layout_mode == "compact_left" then
		local compact_height = math.floor(button_height * (layout.button_height_scale or 1))

		local function makeCompactButton(spec, callback)
			spec = spec or {}
			return PreviewButton:new({
				text = spec.text,
				icon = spec.icon,
				icon_file = spec.icon_file,
				face = button_face,
				disabled = spec.disabled,
				width = nil,
				auto_width = true, -- natural width, not stretched to fill a slot
				no_truncate = true,
				max_text_width = max_text_width,
				height = compact_height,
				icon_width = icon_size,
				icon_height = icon_size,
				show_parent = self,
				callback = callback,
			})
		end

		local widgets = {}
		for index, item in ipairs(button_specs) do
			if index > 1 and gap > 0 then
				table.insert(widgets, HorizontalSpan:new({ width = gap }))
			end
			table.insert(widgets, makeCompactButton(item.spec, item.callback))
		end

		-- Left-align the packed group within the full row width, but start
		-- it at the same left margin as the rest of the popup's content
		-- (content_padding_left) instead of flush against the card's inner
		-- edge -- otherwise the icon column reads as detached/misaligned
		-- from the headword, dictionary name and definition above it. The
		-- group itself stays at its natural (smaller) size, with an
		-- invisible spacer absorbing whatever width is left over on the
		-- right, so buttons never get stretched or redistributed across
		-- the row.
		local left_margin = layout.content_padding_left or 0
		local group = HorizontalGroup:new(widgets)
		local group_width = group:getSize().w or 0
		local leftover = math.max(0, width - left_margin - group_width)
		return HorizontalGroup:new({
			HorizontalSpan:new({ width = left_margin }),
			group,
			HorizontalSpan:new({ width = leftover }),
		})
	end

	-- "justify" layout mode (Classic/Kindle): the row fills the full width.
	-- Each button's *minimum* width is measured from its own label / icon
	-- first so a long custom Button Text ("Traducir palabra", ...) still
	-- gets a slot wide enough to render it whole whenever the row can
	-- afford it, and never gets ellipsised while there's still slack to
	-- distribute.
	local separator_count = math.max(0, button_count - 1)
	local available_button_width = math.max(1, width - separator_width * separator_count)

	local min_widths = {}
	local total_min = 0
	for index, item in ipairs(button_specs) do
		local spec = item.spec or {}
		local min_w
		if spec.icon_file or spec.icon then
			min_w = icon_size + 2 * Size.padding.button
		else
			local probe = TextWidget:new({
				text = spec.text or "",
				face = button_face,
				bold = true,
				max_width = max_text_width,
			})
			local sz = probe:getSize()
			probe:free()
			min_w = (sz and sz.w or 0) + 2 * Size.padding.button + BUTTON_TEXT_MARGIN
		end
		min_widths[index] = min_w
		total_min = total_min + min_w
	end

	local extra = available_button_width - total_min
	local per_button_extra = math.floor(extra / button_count)
	local extra_remainder = extra - per_button_extra * button_count

	local function getButtonWidth(index)
		local w = min_widths[index] + per_button_extra
		if index <= extra_remainder then
			w = w + 1
		end
		return w
	end

	local function makeButton(spec, callback, index)
		spec = spec or {}
		return PreviewButton:new({
			text = spec.text,
			icon = spec.icon,
			icon_file = spec.icon_file,
			face = button_face,
			disabled = spec.disabled,
			width = getButtonWidth(index),
			max_text_width = max_text_width,
			height = button_height,
			icon_width = icon_size,
			icon_height = icon_size,
			show_parent = self,
			callback = callback,
		})
	end

	local function makeSeparator()
		return LineWidget:new({
			background = separator_color,
			dimen = Geom:new({
				w = separator_width,
				h = button_height,
			}),
		})
	end

	local widgets = {}
	for index, item in ipairs(button_specs) do
		if index > 1 then
			table.insert(widgets, makeSeparator())
		end
		table.insert(widgets, makeButton(item.spec, item.callback, index))
	end

	return HorizontalGroup:new(widgets)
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

function Card:onActionButton(action_index)
	local entry = self.actions and self.actions[action_index]
	if not entry then
		return true
	end

	if entry.needs_network then
		-- Wikipedia/Translate: don't close this card yet -- wait for
		-- NetworkMgr:runWhenOnline to confirm we're actually online (it
		-- shows the "connect to wifi?" prompt itself when needed). If the
		-- user declines, this callback is simply never invoked and the card
		-- is left open exactly as it was, instead of closing while leaving
		-- the selected word with no dictionary popup to show for it.
		local NetworkMgr = require("ui/network/manager")
		NetworkMgr:runWhenOnline(function()
			UIManager:close(self)
			if entry.callback then
				entry.callback()
			end
		end)
		return true
	end

	UIManager:close(self)
	if entry.callback then
		return entry.callback()
	end
	return true
end


function Card:onPrevDictionary()
	if not self.result_count or self.result_count <= 1 then
		return true
	end

	UIManager:close(self)
	if self.prev_callback then
		return self.prev_callback()
	end
	return true
end

function Card:onNextDictionary()
	if not self.result_count or self.result_count <= 1 then
		return true
	end

	UIManager:close(self)
	if self.next_callback then
		return self.next_callback()
	end
	return true
end

-- Physical PgFwd/PgBack reaching the popup itself means the definition body
-- is already at its end (PgFwd) or start (PgBack): the inner scroll widget
-- consumes the key otherwise. Same code path as the swipe gestures.
-- With a single result there is nothing to switch to, so the key is left
-- unhandled and behaves exactly as before.
function Card:onReadNextResult()
	if not self.result_count or self.result_count <= 1 then
		return false
	end
	return self:onNextDictionary()
end

function Card:onReadPrevResult()
	if not self.result_count or self.result_count <= 1 then
		return false
	end
	return self:onPrevDictionary()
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
		return self.htmlwidget:onTapScrollText(nil, ges) -- the heading turns the pages like the definition itself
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
	if ges and ges.pos and self.headword and self.headword.dimen and not ges.pos:notIntersectWith(self.headword.dimen) then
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

function Card:onSwipeFollow(_arg, ges)
	if not ges or not ges.direction then
		return false
	end

	-- Where the interface runs from right to left, so do swipes, like those on a page.
	local direction = BD.flipDirectionIfMirroredUILayout(ges.direction)
	if direction == "west" then
		return self:onNextDictionary()
	elseif direction == "east" then
		return self:onPrevDictionary()
	elseif (ges.direction == "north" or ges.direction == "south") and ges.pos and self:isOnText(ges.pos) then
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
	actions = nil, -- ordered list of { text = "...", callback = function() ... end }
	anchor_top = false, -- true floats above the selection; false (default) floats below it
	boxes = nil, -- selection boxes (screen-space, same shape showDict/onLookupWord receive), used to hug the card to the actual selection instead of a screen edge
	popup_position_mode = nil, -- "near_word" (default) or "screen_edge" -- see the matching field on Card above; accepted for compatibility but NOT used by this menu: it always hugs the selection, even in "screen_edge" mode (only the dictionary card goes to the edge)
	close_callback = nil,
	plugin = nil, -- the owning FloatingDictionary instance; used to (a) read the dictionary's own font, and (b) find the dictionary card's current dimen so taps over it aren't swallowed and this menu never overlaps it unnecessarily
	style_id = nil, -- popup presentation style id; see getPopupStyleLayout
	border_thickness = nil, -- falls back to POPUP_BORDER_THICKNESS_DEFAULT
	border_color = nil, -- falls back to POPUP_BORDER_DARKNESS_DEFAULT's color
	font_size = nil, -- falls back to UI_FONT_SIZE; normally the dictionary's own getPopupFontSize()
})

function SmallMenu:init()
	local layout = getPopupStyleLayout(self.style_id)
	local screen_width = Screen:getWidth()
	local screen_height = Screen:getHeight()

	if Device:isTouchDevice() then
		local range = Geom:new({ x = 0, y = 0, w = screen_width, h = screen_height })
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

	local edge_margin = layout.card_outer_bottom_margin
	local border_thickness = self.border_thickness or POPUP_BORDER_THICKNESS_DEFAULT
	local border_color = self.border_color or Blitbuffer.Color8(math.floor((1 - POPUP_BORDER_DARKNESS_DEFAULT) * 255 + 0.5))
	local font_size = self.font_size or UI_FONT_SIZE
	local row_height = Screen:scaleBySize(BUTTON_ROW_HEIGHT * (font_size / UI_FONT_SIZE) * (layout.button_height_scale or 1))
	-- Small horizontal margin only, on top of the padding PreviewButton
	-- already bakes into label_width below -- this menu should hug the
	-- longest label (e.g. "Highlight") rather than pad it out with extra
	-- empty space on either side.
	local row_padding_h = Screen:scaleBySize(4) -- inside the card, left/right of each label
	-- Only a small safety floor (not a target width): this menu is meant to
	-- hug the longest button label, not pad every row out to some fixed
	-- minimum width -- a big min_row_width was exactly what left noticeable
	-- empty space on either side of short labels like "Note" or "Save".
	local min_row_width = Screen:scaleBySize(56)
	-- Only a screen-fit ceiling now (was 62% of the screen, which could clip a
	-- long custom Button Text with "..."): a label is always shown in full.
	local max_card_width = screen_width - 2 * layout.card_outer_side_margin

	-- The font of the card, so that the two look like one.
	local face = getFont(getFontFamily(self.plugin), font_size)

	-- Size the card to its own content (longest label) rather than
	-- stretching edge to edge: measure each label once, up front, so every
	-- row shares one common width and the separator lines line up exactly
	-- with the card's inner edges.
	--
	-- PreviewButton subtracts its OWN internal padding (Size.padding.button
	-- on each side) from whatever width it's given to compute the label's
	-- max_width -- so sizing the row to exactly label_width left no room
	-- for that padding, and the longest label's own button ended up
	-- clipping its own text with an ellipsis. Add that padding back (plus a
	-- little extra breathing room) here so the measured width and the
	-- button's actual available text width always agree.
	local label_width = 0
	for _, action in ipairs(self.actions or {}) do
		local probe = TextWidget:new({ text = action.text or "", face = face })
		local w = probe:getSize().w or 0
		probe:free()
		if w > label_width then
			label_width = w
		end
	end
	label_width = label_width + 2 * Size.padding.button + Screen:scaleBySize(2)

	local row_width = math.max(min_row_width, label_width)
	row_width = math.min(row_width, max_card_width - 2 * row_padding_h - 2 * border_thickness)

	-- Full inner width of the card (everything inside the border, including
	-- the horizontal margin around each button) -- separators span exactly
	-- this width, so they touch the left/right border on both ends instead
	-- of stopping short of it the way they would if they only spanned the
	-- narrower button width.
	local full_row_width = row_width + 2 * row_padding_h

	local rows = {}
	for index, action in ipairs(self.actions or {}) do
		if index > 1 then
			-- Same thickness as the card's own outer border (not the
			-- thinner shared button_row_separator_width the full-width
			-- dictionary popup uses) and spanning the full card width
			-- edge-to-edge, so the menu reads as one integrated piece
			-- rather than a border with shorter internal rules.
			table.insert(rows, LineWidget:new({
				background = border_color,
				dimen = Geom:new({ w = full_row_width, h = border_thickness }),
			}))
		end
		local button = PreviewButton:new({
			text = action.text,
			face = face,
			align = "center", -- centered label, like the native prompt's rows
			bold = false,
			width = row_width,
			no_truncate = true,
			height = row_height,
			show_parent = self,
			callback = action.callback,
		})
		-- The horizontal margin around the button now lives here, on the
		-- row itself, instead of as padding on the outer FrameContainer --
		-- that's what lets the separator LineWidget above span the full
		-- card width while the button underneath it still keeps its own
		-- small inset.
		table.insert(rows, HorizontalGroup:new({
			HorizontalSpan:new({ width = row_padding_h }),
			button,
			HorizontalSpan:new({ width = row_padding_h }),
		}))
	end

	self.card = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = border_thickness,
		color = border_color,
		radius = layout.card_radius,
		padding_left = 0,
		padding_right = 0,
		padding_top = 0,
		padding_bottom = 0,
		VerticalGroup:new(rows),
	})

	local card_size = self.card:getSize()
	local card_w = card_size.w or 0
	local card_h = card_size.h or 0
	local screen_margin = layout.card_outer_side_margin

	-- Bounding box of the actual selection, in screen coordinates (same
	-- boxes showDict/onLookupWord receive): lets the card hug the selection
	-- itself -- just above or just below it -- instead of floating all the
	-- way at the screen edge like the full-width dictionary card does.
	-- Always computed, regardless of popup_position_mode: the "screen_edge"
	-- mode only applies to the big dictionary card. This small menu keeps
	-- hugging the selection even then -- otherwise, with the dictionary
	-- card flush against one edge, the menu was pushed to the *opposite*
	-- screen edge, far away from the selected word (bug report).
	local sel_top, sel_bottom, sel_left, sel_right = getSelectedArea(self.boxes)

	-- The dictionary card's own current on-screen rectangle, when available,
	-- so tier 2/3 below can avoid actually overlapping it ("sin
	-- reemplazarlo"). Not always present (e.g. very first paint before the
	-- dictionary card has ever been drawn), in which case every dict-overlap
	-- check below simply treats it as "no dictionary to avoid".
	local dict_popup = self.plugin and self.plugin.current_popup
	local dict_dimen = dict_popup and dict_popup.container and dict_popup.container.dimen

	local function overlapsDict(y)
		if not dict_dimen then
			return false
		end
		local card_top, card_bottom = y, y + card_h
		local dict_top, dict_bottom = dict_dimen.y, dict_dimen.y + dict_dimen.h
		return card_top < dict_bottom and card_bottom > dict_top
	end

	local target_x, target_y
	if sel_left and sel_right and sel_top and sel_bottom then
		-- Hugging gap between the card and the selection -- small on
		-- purpose, so the card reads as pointing at the selection rather
		-- than floating independently of it.
		local gap = Screen:scaleBySize(8)

		target_x = sel_left + (sel_right - sel_left) / 2 - card_w / 2
		target_x = math.max(screen_margin, math.min(target_x, screen_width - card_w - screen_margin))

		-- Positioning priority (see feature request #4):
		--   1. Opposite side from the dictionary (the normal case).
		--   2. Same side as the dictionary, stacked next to its card
		--      instead of overlapping it.
		--   3. Overlap the selection itself, but stay fully on screen.
		--   4. Centered on the selection, as an absolute last resort.
		local top_candidate = sel_top - gap - card_h
		local bottom_candidate = sel_bottom + gap
		local fits_top = top_candidate >= screen_margin
		local fits_bottom = (bottom_candidate + card_h) <= (screen_height - screen_margin)

		if self.anchor_top and fits_top and not overlapsDict(top_candidate) then
			-- Tier 1, anchored top.
			target_y = top_candidate
		elseif not self.anchor_top and fits_bottom and not overlapsDict(bottom_candidate) then
			-- Tier 1, anchored bottom.
			target_y = bottom_candidate
		else
			-- Tier 2: try the dictionary's own side instead, stacked flush
			-- against its card rather than on top of it.
			local same_side_candidate = self.anchor_top and bottom_candidate or top_candidate

			if overlapsDict(same_side_candidate) then
				if same_side_candidate < dict_dimen.y then
					same_side_candidate = dict_dimen.y - gap - card_h
				else
					same_side_candidate = dict_dimen.y + dict_dimen.h + gap
				end
			end

			local same_side_fits = same_side_candidate >= screen_margin
				and (same_side_candidate + card_h) <= (screen_height - screen_margin)
				and not overlapsDict(same_side_candidate)

			if same_side_fits then
				target_y = same_side_candidate
			else
				-- Tier 3: no side has room without either running off
				-- screen or replacing the dictionary card -- allow
				-- overlapping the selection itself instead, clamped fully
				-- on screen (this is what "superponerse parcialmente" means
				-- here: the card stays whole and visible, just possibly
				-- over the highlighted text).
				target_y = self.anchor_top and top_candidate or bottom_candidate
				target_y = math.max(screen_margin, math.min(target_y, screen_height - card_h - screen_margin))

				-- Tier 4: even a fully on-screen position isn't enough room
				-- (card taller than the whole usable screen height, an
				-- extreme edge case) -- center directly on the selection.
				if card_h > (screen_height - 2 * screen_margin) then
					target_y = sel_top + (sel_bottom - sel_top) / 2 - card_h / 2
					target_y = math.max(screen_margin, math.min(target_y, screen_height - card_h - screen_margin))
				end
			end
		end
	else
		-- No usable selection boxes (shouldn't normally happen, but keep a
		-- safe fallback): behave like before, anchored near the screen edge
		-- opposite whichever edge_margin gives, centered horizontally.
		target_x = math.max(screen_margin, (screen_width - card_w) / 2)
		target_y = self.anchor_top and edge_margin or (screen_height - card_h - edge_margin)
	end

	self[1] = VerticalGroup:new({
		VerticalSpan:new({ width = math.floor(target_y) }),
		HorizontalGroup:new({
			HorizontalSpan:new({ width = math.floor(target_x) }),
			self.card,
		}),
	})
end

function SmallMenu:onShow()
	UIManager:setDirty(self, function()
		return "ui", self.card.dimen
	end)
end


function SmallMenu:onCloseWidget()
	UIManager:setDirty(self, function()
		return "partial", self.card.dimen
	end)
end

function SmallMenu:onClose()
	UIManager:close(self)
	if self.close_callback then
		return self.close_callback()
	end
	return true
end

function SmallMenu:onScreenResize()
	self:onClose()
end

function SmallMenu:getWindowBehind()
	local windows = UIManager._window_stack or {}
	for i = #windows, 2, -1 do
		if windows[i].widget == self then
			return windows[i - 1].widget
		end
	end
end

-- This menu has no use for swipes, long-presses and most keys, nor for taps
-- beside it: they are meant for the window right behind it (the dictionary
-- card, or KOReader's own dictionary window while the card is turned off), so
-- they are handed to it. Just returning false would not do: UIManager only
-- offers them to the topmost window.
function SmallMenu:passOn(event_name, input)
	local below = self:getWindowBehind()
	if below and self.plugin and below ~= self.plugin.ui then
		below:handleEvent(Event:new(event_name, input))
		if below.dict_frame and not UIManager:isWidgetShown(below) then
			self:onClose() -- KOReader's window has closed, as it does for Shift and Back
		end
	elseif self.plugin and event_name == "Gesture" and input.ges == "hold" then
		return self.plugin:restartSelection(input) -- only the book behind it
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
	self.held_on_menu = ges and ges.pos and self.card and self.card.dimen
		and not ges.pos:notIntersectWith(self.card.dimen)
	return self.held_on_menu or self:passOn("Gesture", ges)
end

function SmallMenu:onHoldPanText(_arg, ges)
	return self.held_on_menu or self:passOn("Gesture", ges)
end

function SmallMenu:onHoldReleaseText(_arg, ges)
	return self.held_on_menu or self:passOn("Gesture", ges)
end

-- Tap-outside-to-close, but careful never to swallow a tap meant for the
-- dictionary card shown alongside this menu (see feature request #2): a tap
-- lands in exactly one of three places, and only the third one is ours to
-- consume.
function SmallMenu:onTapClose(_arg, ges)
	if not (ges and ges.pos) then
		return false
	end

	-- 1. Tap landed on our own card (one of its buttons): let it fall
	-- through to the button's own tap handling.
	if self.card and self.card.dimen and not ges.pos:notIntersectWith(self.card.dimen) then
		return false
	end

	-- 2. Tap landed on the dictionary card shown alongside this menu (its
	-- own buttons, swipe-to-change-dictionary zone, etc.): never swallow
	-- that here. The dictionary popup underneath handles it itself -- this
	-- is what keeps the dictionary fully interactive while this menu is
	-- still open, instead of this menu's full-screen catch-all eating every
	-- tap not meant for it.
	local dict_popup = self.plugin and self.plugin.current_popup
	local dict_dimen = dict_popup and dict_popup.container and dict_popup.container.dimen
	if dict_dimen and not ges.pos:notIntersectWith(dict_dimen) then
		return self:passOn("Gesture", ges)
	end

	-- 3. Outside both boxes: close this menu, and let the tap go on to the
	-- dictionary behind it, which closes as well. That may be KOReader's own
	-- window, if the card is turned off, and the tap on one of its buttons.
	local below = self:getWindowBehind()
	self:onClose()
	if below and self.plugin and below ~= self.plugin.ui then
		below:handleEvent(Event:new("Gesture", ges))
	end
	return true
end

Card.SmallMenu = SmallMenu
Card.STYLES = POPUP_STYLES -- in the order of the settings menu
Card.STYLE_DEFAULT = POPUP_STYLE_DEFAULT
Card.STYLE_KOBO = POPUP_STYLE_KOBO
Card.STYLE_KINDLE = POPUP_STYLE_KINDLE
Card.FONT_SIZE = UI_FONT_SIZE
Card.getFontFamily = getFontFamily
Card.getFontCss = getFontCss
Card.getListIndent = getListIndent

return Card
