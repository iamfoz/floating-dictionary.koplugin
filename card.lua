--[[--
card.lua -- the dictionary card, and the small menu beside a selected word: how they look, where they stand on the
screen, and what touches and keys do to them. What they show, and what their buttons do, is decided in main.lua.
--]]--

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
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local CardHtml = require("cardhtml")
local _ = require("l10n").gettext

local Screen = Device.screen

local UI_FONT_FACE = "Noto Sans"
local UI_FONT_SIZE = 20
local PANEL_MAX_HEIGHT_RATIO = 0.38
local MIN_CONTENT_WIDTH = Screen:scaleBySize(120)
local KOREADER_ICON_SIZE = Screen:scaleBySize(24)
local BUTTON_HEIGHT = Screen:scaleBySize(12)
local POPUP_BORDER_THICKNESS_DEFAULT = Size.border.thin
local POPUP_BORDER_DARKNESS_DEFAULT = 1.0
-- The trail of look-ups at the top of the card ("... -> Patas -> Pelo -> ADN").
local BREADCRUMB_ARROW_TEXT = " \xE2\x86\x92 " -- " -> " (U+2192 RIGHTWARDS ARROW)
local BREADCRUMB_ELLIPSIS_TEXT = "..."
local ICON_SEARCH = "appbar.search"

local POPUP_STYLE_CLASSIC = "classic"
local POPUP_STYLE_KOBO = "kobo"
-- "Kindle": word on top, definition body, dictionary source citation last
-- (italic, flush left, hairline rule above it) -- same word/definition/meta
-- *ordering* as Kobo (see the html_body branch in buildPreviewPayload),
-- just with the reference screenshot's own typography instead of Kobo's.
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
	},
	[POPUP_STYLE_KINDLE] = {
		-- Roomier top padding than Classic/Kobo: the reference screenshot
		-- gives the headword its own clear band before the definition
		-- starts, with no visible rule directly under it (the separator
		-- between word and body is effectively invisible -- see
		-- getPopupStyleHeaderCss below -- only the one above the source
		-- citation at the very bottom is actually drawn).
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
	},
}

local function getPopupStyleLayout(style_id)
	return POPUP_STYLE_LAYOUT[style_id] or POPUP_STYLE_LAYOUT[POPUP_STYLE_DEFAULT]
end

-- CSS ------------------------------------------------------------------------

-- Mirrors the approach used by xray_ui.lua: prefer the font family of the
-- book currently open (as tracked by ReaderFont), then fall back to the
-- user's global CRE font setting, and finally to our own UI default.
local function getDocFontFamily(plugin)
	if G_reader_settings then
		local override = G_reader_settings:readSetting("floatingdictionary_font_family")
		if override and override ~= "" then
			return override
		end
	end
	if plugin and plugin.ui and plugin.ui.font then
		local family = plugin.ui.font.font_face
		if family and family ~= "" then
			return family
		end
	end
	if G_reader_settings then
		local family = G_reader_settings:readSetting("cre_font_family")
		if family and family ~= "" then
			return family
		end
	end
	return nil
end

-- Resolves the book's font family to an actual Font face object, for widgets
-- that need a real bitmap face (e.g. TextWidget-based buttons) rather than a
-- CSS font-family string. Mirrors the getFontSafe() approach in xray_ui.lua.
local function getDocFontFace(plugin, size)
	local font_family = getDocFontFamily(plugin)

	if font_family and font_family ~= "" then
		local ok, credoc = pcall(require, "document/credocument")
		if ok and credoc and credoc.engineInit then
			local ok2, cre = pcall(credoc.engineInit, credoc)
			if ok2 and cre and cre.getFontFaceFilenameAndFaceIndex then
				local filename, faceindex = cre.getFontFaceFilenameAndFaceIndex(font_family)
				if not filename then
					filename, faceindex = cre.getFontFaceFilenameAndFaceIndex(font_family, nil, true)
				end
				if filename then
					local face_ok, face = pcall(Font.getFace, Font, filename, size, faceindex)
					if face_ok and face then
						return face
					end
				end
			end
		end
	end

	return Font:getFace("cfont", size)
end

-- MuPDF (which renders our HTML popup body) silently ignores a plain
-- `font-family: 'Some Font'` CSS rule unless that exact name happens to be
-- one MuPDF already knows internally — this is a documented MuPDF
-- limitation (naming a system font by name in CSS doesn't work), confirmed
-- against KOReader's own HtmlBoxWidget behaviour. The only reliable way to
-- get an arbitrary CRE-known font to actually render is to declare it via
-- @font-face with `src: url(...)` pointing straight at its file on disk,
-- then reference that alias instead of the real font name. Same technique
-- the community's 2-custom-ui-fonts.lua patch uses for dictionary popups.
local FONT_FACE_ALIAS = "FloatingDictionaryFace"

local function buildFontFaceCss(font_family)
	if not font_family or font_family == "" then
		return nil
	end

	local ok, credoc = pcall(require, "document/credocument")
	if not ok or not credoc or not credoc.engineInit then
		return nil
	end
	local ok2, cre = pcall(credoc.engineInit, credoc)
	if not ok2 or not cre or not cre.getFontFaceFilenameAndFaceIndex then
		return nil
	end

	local ok3, base_filename = pcall(cre.getFontFaceFilenameAndFaceIndex, font_family)
	if not ok3 or not base_filename then
		ok3, base_filename = pcall(cre.getFontFaceFilenameAndFaceIndex, font_family, nil, true)
	end
	if not ok3 or not base_filename then
		return nil
	end

	local seen = { [base_filename] = true }
	local css = "@font-face { font-family: '" .. FONT_FACE_ALIAS .. "'; src: url('" .. base_filename .. "') }\n"

	-- Also register the bold/italic/bold-italic variants under the same
	-- alias when CRE actually has separate files for them, so the popup's
	-- bold word title and any <em>/<strong> in the definition still look
	-- right instead of only ever using the regular weight.
	local variants = {
		{ bold = false, italic = true, style = "; font-style: italic" },
		{ bold = true, italic = false, style = "; font-weight: bold" },
		{ bold = true, italic = true, style = "; font-weight: bold; font-style: italic" },
	}
	for _, v in ipairs(variants) do
		local ok4, path = pcall(cre.getFontFaceFilenameAndFaceIndex, font_family, v.bold, v.italic)
		if ok4 and path and not seen[path] then
			seen[path] = true
			css = css .. "@font-face { font-family: '" .. FONT_FACE_ALIAS .. "'; src: url('" .. path .. "')" .. v.style .. " }\n"
		end
	end

	return css
end

-- Resolves a font family name to what should actually be written into CSS
-- `font-family` rules: the @font-face block (or "" if none could be built)
-- plus the name to reference (the alias if the block was built, otherwise
-- the original name/fallback, which at least keeps prior behaviour for
-- whatever cases buildFontFaceCss can't resolve).
local function resolveCssFont(font_family)
	local face_css = buildFontFaceCss(font_family)
	if face_css then
		return face_css, FONT_FACE_ALIAS
	end
	return "", font_family or UI_FONT_FACE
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
	height = Screen:scaleBySize(48),
	icon_width = KOREADER_ICON_SIZE,
	icon_height = KOREADER_ICON_SIZE,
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
			max_width = (not self.no_truncate) and inner_w or nil,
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
	callback = nil,
})

function BreadcrumbWord:init()
	local label = TextWidget:new({
		text = self.text or "",
		face = self.face,
		bold = self.bold,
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

-- Preview popup --------------------------------------------------------------

local Card = InputContainer:extend({
	-- KOReader's UIManager:sendEvent only ever delivers a gesture event to
	-- the single topmost window in the stack, PLUS any widget flagged
	-- is_always_active (checked next, top to bottom) -- everything else
	-- never sees the event at all, no matter what the topmost widget's own
	-- handler returns. Since SmallMenu (the small "Highlight / Add
	-- Note" style menu) is shown as its own separate top-level window
	-- *above* this one whenever it's visible, this dictionary card would
	-- otherwise never receive swipe-to-change-dictionary or
	-- hold-to-select-text gestures while that menu is open. Flagging this
	-- is_always_active is the mechanism KOReader itself provides for
	-- exactly this ("listen for events even when not on top"; see e.g.
	-- VirtualKeyboard) and has no effect at all in the common case where
	-- this popup already IS the topmost window (it's handled on the first,
	-- normal pass then, before this flag would ever come into play).
	is_always_active = true,
	html_body = nil,
	css = nil,
	html_resource_directory = nil,
	dialog = nil,
	doc_font_size = Screen:scaleBySize(18),
	button_face = nil, -- resolved Font face matching the book's typeface, used for text-fallback buttons
	button_icon_size = nil, -- scaled with A+/A-; falls back to KOREADER_ICON_SIZE
	button_row_height = nil, -- scaled with A+/A-; falls back to BUTTON_HEIGHT
	open_callback = nil,
	actions = nil, -- ordered list of { spec = {icon|icon_file|text}, callback = function() ... end }
	prev_callback = nil,
	next_callback = nil,
	close_preview_callback = nil,
	result_count = 1,
	anchor_top = false, -- true when the selection sits low on screen and the
	                    -- panel would otherwise cover it; anchors to the top instead.
	boxes = nil, -- selection boxes (screen-space, same shape showDict/onLookupWord
	                    -- receive) -- lets the card hug the selection itself, the
	                    -- same way SmallMenu (the small menu) already does,
	                    -- instead of anchoring flush to the screen edge.
	popup_position_mode = nil, -- "near_word" (default, hug the selection -- see
	                    -- boxes above) or "screen_edge" (always anchor flush to
	                    -- the top/bottom screen edge instead, ignoring boxes);
	                    -- user-configurable, see FloatingDictionary
	                    -- :getPopupPositionMode. Only meaningful when
	                    -- center_on_screen is false.
	center_on_screen = false, -- true to center the card both horizontally and
	                    -- vertically instead of anchoring to top/bottom (used
	                    -- by the word-review popup); takes priority over
	                    -- anchor_top, since the two are mutually exclusive
	                    -- positioning modes.
	card_height_ratio = nil, -- fraction of screen height for the card's max
	                         -- height, as chosen by the user in the KOReader
	                         -- settings menu; falls back to PANEL_MAX_HEIGHT_RATIO.
	border_thickness = nil, -- popup border thickness in pixels, as chosen by
	                         -- the user in the settings menu; falls back to
	                         -- POPUP_BORDER_THICKNESS_DEFAULT.
	border_color = nil, -- popup border color (Blitbuffer color), derived from
	                     -- the user's configured border darkness; falls back
	                     -- to POPUP_BORDER_DARKNESS_DEFAULT's color.
	breadcrumb_labels = nil, -- ordered list of strings for the cascade trail; nil/short = hidden
	breadcrumb_callback = nil, -- function(index) called when a non-last breadcrumb word is tapped
	lookup_word_callback = nil, -- function(text) called when the user holds/selects a word in the definition body
	hold_outside_callback = nil, -- function(ges) called when the user long-presses the page behind the card
	link_tapped_callback = nil, -- function(link) called when the user taps a cross-reference in the definition
	custom_title = nil, -- string; when set, replaces the breadcrumb strip with a
	                    -- plain left-aligned title (used by the word-review
	                    -- popup instead of the cascade breadcrumb/navigation).
	kindle_tabs = nil, -- Kindle style only: ordered list of
	                   -- { label = string, active = boolean, callback = function|nil }
	                   -- rendered as a full-width row of text tabs ("Dictionary
	                   -- / Wikipedia / Translate / Search", matching the
	                   -- reference screenshot) in place of the cascade
	                   -- breadcrumb strip. Built by showResult (see
	                   -- FloatingDictionary:showDict) only when the active
	                   -- style is Kindle; nil under every other style, or
	                   -- whenever a real cascade trail (2+ deep) needs to be
	                   -- shown instead, so back-navigation isn't lost.
	style_id = nil, -- popup presentation style id (POPUP_STYLE_CLASSIC/
	                -- POPUP_STYLE_KOBO/...), as chosen by the user in the
	                -- settings menu; falls back to POPUP_STYLE_DEFAULT. Only
	                -- ever affects layout constants and header CSS (see
	                -- getPopupStyleLayout/getPopupStyleHeaderCss) -- never
	                -- plugin logic or data.
})

function Card:init()
	-- ScrollHtmlWidget/HtmlBoxWidget (built below via makeHtmlWidget) keeps
	-- its own reference to `dialog` and uses it internally on every
	-- swipe-to-change-dictionary and scroll/pan-a-long-definition gesture
	-- (to trigger its own redraw/dirty handling). The real, normal-lookup
	-- popup always supplies a live widget here (dialog = dict_self.dialog);
	-- the word-review popup, which has no real dict_self/lookup context
	-- behind it, was being built with dialog = nil, and those exact two
	-- gestures crashing the whole reader traced back to that nil reference.
	-- Falling back to the popup itself -- it's the actual top-level widget
	-- that ends up shown via UIManager:show(), so it's just as live and
	-- valid a reference as dict_self.dialog is for the normal popup -- fixes
	-- this at the source, for every construction site, current and future.
	self.dialog = self.dialog or self

	-- Resolve this popup's presentation style once, up front: every layout
	-- constant below reads from this table instead of a fixed module-level
	-- constant, so switching styles never requires touching any of the
	-- logic that follows (dynamic height math, cascade breadcrumb, button
	-- row construction, ...). See the "Popup style" block near the top of
	-- this file for what each style actually configures.
	local layout = getPopupStyleLayout(self.style_id)
	self._layout = layout

	local screen_width = Screen:getWidth()
	local screen_height = Screen:getHeight()

	-- All cascade cards now share the exact same position and size (no
	-- per-depth inset/peek-behind effect); a new card fully replaces the
	-- previous one visually instead of nesting inside it.
	local side_margin = layout.card_outer_side_margin
	local edge_margin = layout.card_outer_bottom_margin

	-- Inset the card from the screen edges so the rounded corners read as a
	-- floating card rather than a full-bleed bar.
	self.width = screen_width - 2 * side_margin

	local height_ratio = self.card_height_ratio or PANEL_MAX_HEIGHT_RATIO
	local max_popup_height = math.floor(screen_height * height_ratio) - edge_margin

	if Device:isTouchDevice() then
		local range = Geom:new({ x = 0, y = 0, w = screen_width, h = screen_height })
		self.ges_events = {
			TapClose = { GestureRange:new({ ges = "tap", range = range }) },
			SwipeFollow = { GestureRange:new({ ges = "swipe", range = range }) },
			HoldStartText = { GestureRange:new({ ges = "hold", range = range }) },
			HoldPanText = { GestureRange:new({ ges = "hold_pan", range = range }) },
			HoldReleaseText = { GestureRange:new({ ges = "hold_release", range = range }) },
		}
	end

	if Device:hasKeys() then
		self.key_events = {
			Close = { { Device.input.group.Back } },
			Follow = { { "Press" } },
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

	-- Width available inside the frame. FrameContainer draws its border around
	-- the content, so every row has to leave room for it or the card ends up
	-- wider than self.width (Kindle has no side borders).
	local border_thickness = self.border_thickness or POPUP_BORDER_THICKNESS_DEFAULT
	local inner_width = self.width - (layout.top_border_only and 0 or 2 * border_thickness)
	local content_width = math.max(MIN_CONTENT_WIDTH, inner_width - layout.content_padding_left - layout.content_padding_right)
	local buttons = self:makeButtons(inner_width)
	local buttons_height = self:getWidgetHeight(buttons, self.button_row_height or BUTTON_HEIGHT)

	-- Breadcrumb strip: only built (and only takes up space) when there's an
	-- actual cascade trail (2+ steps) to show. Sits glued to the top of the
	-- card, above the word/definition area, with its own thin separator line.
	--
	-- custom_title (used by the word-review popup) reuses this exact same
	-- slot -- same height accounting, same separator line below it -- but
	-- renders a plain left-aligned label instead of the tappable cascade
	-- trail, and is never combined with an actual breadcrumb (a review card
	-- never has cascade history of its own).
	--
	-- Kindle's own tab row (self.kindle_tabs, see the field comment above)
	-- reuses this exact same slot too, and only when there's no real
	-- cascade trail to show instead -- a genuine 2+-deep breadcrumb (the
	-- user tapped a cross-reference link) still takes priority, so
	-- back-navigation through the chain is never lost under Kindle style.
	local breadcrumb = not self.custom_title and self:makeBreadcrumb(content_width) or nil
	local title_widget = self.custom_title and TextWidget:new({
		text = self.custom_title,
		face = Font:getFace("cfont", layout.breadcrumb_font_size),
		bold = true,
	}) or nil
	local kindle_tabs_widget
	if not self.custom_title and type(self.kindle_tabs) == "table" and #self.kindle_tabs > 0 then
		kindle_tabs_widget = self:makeKindleTabsRow(content_width)
	end
	local breadcrumb_rows = {}
	local breadcrumb_extra_height = 0
	local top_widgets = {}
	-- The cascade breadcrumb (or custom title) sits on top; Kindle's button
	-- row (Dictionary | buttons...) always stays, right under the breadcrumb
	-- when there is one, so navigating through links never drops the buttons.
	if breadcrumb or title_widget then
		table.insert(top_widgets, breadcrumb or title_widget)
	end
	if kindle_tabs_widget then
		table.insert(top_widgets, kindle_tabs_widget)
	end
	if #top_widgets > 0 then
		local top_height = 0
		local row_gap = Screen:scaleBySize(6)
		for top_index, top_widget in ipairs(top_widgets) do
			local widget_height = self:getWidgetHeight(top_widget, Screen:scaleBySize(layout.breadcrumb_font_size + 6))
			-- Pad each row out to the exact same total width as the other rows
			-- in the card (html body, separator, buttons) with a trailing
			-- filler span, so it stays flush left instead of being re-centered.
			local top_widget_width = (top_widget:getSize() and top_widget:getSize().w) or 0
			local top_filler = math.max(0, content_width - top_widget_width)
			if top_index > 1 then
				table.insert(breadcrumb_rows, VerticalSpan:new({ width = row_gap }))
				top_height = top_height + row_gap
			end
			table.insert(breadcrumb_rows, HorizontalGroup:new({
				HorizontalSpan:new({ width = layout.content_padding_left }),
				top_widget,
				HorizontalSpan:new({ width = top_filler }),
				HorizontalSpan:new({ width = layout.content_padding_right }),
			}))
			top_height = top_height + widget_height
		end
		table.insert(breadcrumb_rows, VerticalSpan:new({ width = layout.breadcrumb_gap }))
		table.insert(breadcrumb_rows, LineWidget:new({
			background = layout.breadcrumb_separator_color,
			dimen = Geom:new({ w = inner_width, h = layout.button_row_separator_width }),
		}))
		table.insert(breadcrumb_rows, VerticalSpan:new({ width = layout.breadcrumb_bottom_margin }))
		breadcrumb_extra_height = top_height + layout.breadcrumb_gap + layout.button_row_separator_width + layout.breadcrumb_bottom_margin
	end

	local border_color = self.border_color or Blitbuffer.Color8(math.floor((1 - POPUP_BORDER_DARKNESS_DEFAULT) * 255 + 0.5))
	-- top_border_only (Kindle): only the top edge gets a border-thickness
	-- worth of extra height (a single rule); Classic/Kobo reserve
	-- border_thickness on both the top and bottom edge, since their
	-- FrameContainer draws a real border on all four sides.
	local border_height_allowance = layout.top_border_only and border_thickness or (2 * border_thickness)
	-- Kindle with the card docked at the TOP of the screen: its top rule
	-- would sit at the screen edge and is useless, so that same black rule
	-- (same color/thickness/renderer as the one shown when the card is at
	-- the bottom) is used as the separator under the dictionary name instead
	-- of the gray hairline. The card never shows both at once.
	local kindle_top_docked = (layout.top_border_only and self.anchor_top) and true or false
	local body_sep_h = layout.button_row_separator_width
	local body_sep_color = layout.body_separator_color
	local kindle_end_line_h = 0
	if layout.top_border_only then
		-- Kindle: the gray hairline above the footer is not drawn at all
		-- (it showed up as an unwanted gray line at the screen's bottom).
		body_sep_h = 0
	end
	if kindle_top_docked then
		-- Card at the top: one clean black line as the very last row of the
		-- card, so nothing white sits below it -- just the book page.
		border_height_allowance = 0
		kindle_end_line_h = math.max(1, border_thickness)
	end

	local fixed_height = layout.panel_padding_top + breadcrumb_extra_height + layout.text_button_gap
		+ body_sep_h + layout.button_row_separator_gap + buttons_height
		+ layout.panel_padding_bottom + border_height_allowance + kindle_end_line_h
	local min_html_height = Screen:scaleBySize(40)
	local max_html_height = math.max(max_popup_height - fixed_height, min_html_height)

	-- Dynamic height: `max_html_height` (derived from the user's configured
	-- max-height setting, card_height_ratio) is now a ceiling, not a fixed
	-- size. We first build the html widget at that ceiling -- this is also
	-- the final widget used whenever we can't safely tell how tall the
	-- content actually is -- and then, when possible, measure the content's
	-- own natural height and shrink down to it so short
	-- definitions/translations/synonyms/error messages ("No hay
	-- coincidencias", etc.) don't leave a big empty gap under the text.
	-- Content taller than the ceiling is left exactly as before: clamped to
	-- max_html_height with the html widget's own scrolling (swipe/tap or the
	-- scroll bar), unchanged.
	self.htmlwidget = self:makeHtmlWidget(content_width, max_html_height, self.html_body)
	local html_height = max_html_height

	local natural_height = self:getHtmlContentHeight(self.htmlwidget)
		or self:estimateHtmlContentHeight(content_width, self.html_body)
	if natural_height and natural_height < max_html_height then
		html_height = math.max(min_html_height, math.ceil(natural_height) + Screen:scaleBySize(4))
		html_height = math.min(html_height, max_html_height)
		if html_height < max_html_height then
			-- Rebuild at the tighter height so the frame and the
			-- scrollable viewport actually match the shorter content,
			-- instead of just visually cropping a taller widget.
			self.htmlwidget = self:makeHtmlWidget(content_width, html_height, self.html_body)
		end
	end

	self.height = fixed_height + html_height

	local body_rows = {}
	-- top_border_only (Kindle style): a single rule along the very top
	-- edge instead of a border on all four sides -- see the layout comment
	-- above. The FrameContainer itself gets bordersize 0 below, so this is
	-- the *only* border drawn.
	local frame_bordersize = border_thickness
	if layout.top_border_only then
		frame_bordersize = 0
	end
	if layout.top_border_only and not kindle_top_docked then
		table.insert(body_rows, LineWidget:new({
			background = border_color,
			dimen = Geom:new({ w = self.width, h = math.max(1, border_thickness) }),
		}))
	end
	table.insert(body_rows, VerticalSpan:new({ width = layout.panel_padding_top }))
	for _, row in ipairs(breadcrumb_rows) do
		table.insert(body_rows, row)
	end
	table.insert(body_rows, HorizontalGroup:new({
		HorizontalSpan:new({ width = layout.content_padding_left }),
		self.htmlwidget,
		HorizontalSpan:new({ width = layout.content_padding_right }),
	}))
	table.insert(body_rows, VerticalSpan:new({ width = layout.text_button_gap }))
	if body_sep_h > 0 then
		table.insert(body_rows, LineWidget:new({
			background = body_sep_color,
			dimen = Geom:new({ w = inner_width, h = body_sep_h }),
		}))
	end
	table.insert(body_rows, VerticalSpan:new({ width = layout.button_row_separator_gap }))
	table.insert(body_rows, buttons)
	table.insert(body_rows, VerticalSpan:new({ width = layout.panel_padding_bottom }))
	if kindle_end_line_h > 0 then
		table.insert(body_rows, LineWidget:new({
			background = border_color,
			dimen = Geom:new({ w = self.width, h = kindle_end_line_h }),
		}))
	end

	self.container = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = frame_bordersize,
		color = border_color,
		radius = layout.card_radius,
		margin = 0,
		padding = 0,
		VerticalGroup:new(body_rows),
	})

	local card_row = HorizontalGroup:new({
		HorizontalSpan:new({ width = side_margin }),
		self.container,
		HorizontalSpan:new({ width = side_margin }),
	})

	if self.center_on_screen then
		-- Word-review popup: centered exactly in the middle of the screen,
		-- both horizontally and vertically, instead of anchored to an edge.
		self[1] = CenterContainer:new({
			dimen = Screen:getSize(),
			card_row,
		})
	else
		-- Hug the card as close as possible to the actual selection, the
		-- same way the small "Highlight / Add Note" menu (SmallMenu)
		-- already does: just above or just below the selection's own
		-- bounding box, rather than flush against the top/bottom screen
		-- edge. anchor_top (from shouldAnchorTop) still decides which side
		-- is preferred; if that preferred side doesn't actually have room,
		-- fall back to whichever side does, and only fall back to the plain
		-- edge-anchored position when no selection boxes are available at
		-- all (shouldn't normally happen), OR when the user has explicitly
		-- chosen "screen_edge" positioning mode (see
		-- FloatingDictionary:getPopupPositionMode) -- in which case this
		-- skips straight to that same edge-anchored fallback on purpose,
		-- ignoring self.boxes entirely, for a fixed/predictable spot.
		local gap = Screen:scaleBySize(8)
		local sel_top, sel_bottom
		if self.popup_position_mode ~= "screen_edge" then
			for _, box in ipairs(self.boxes or {}) do
				if type(box) == "table" and box.y and box.h then
					local y0, y1 = box.y, box.y + box.h
					sel_top = sel_top and math.min(sel_top, y0) or y0
					sel_bottom = sel_bottom and math.max(sel_bottom, y1) or y1
				end
			end
		end

		local target_y
		if sel_top and sel_bottom then
			local top_candidate = sel_top - gap - self.height
			local bottom_candidate = sel_bottom + gap
			local fits_top = top_candidate >= edge_margin
			local fits_bottom = (bottom_candidate + self.height) <= (screen_height - edge_margin)

			if self.anchor_top and fits_top then
				target_y = top_candidate
			elseif not self.anchor_top and fits_bottom then
				target_y = bottom_candidate
			elseif fits_top then
				target_y = top_candidate
			elseif fits_bottom then
				target_y = bottom_candidate
			else
				-- Neither side has room without running off screen: clamp
				-- fully on screen, closest to the preferred side, rather
				-- than letting the card fall off the edge.
				target_y = self.anchor_top and top_candidate or bottom_candidate
				target_y = math.max(edge_margin, math.min(target_y, screen_height - self.height - edge_margin))
			end
		else
			-- No usable selection boxes: fall back to the old plain
			-- edge-anchored behavior.
			target_y = self.anchor_top and edge_margin or (screen_height - self.height - edge_margin)
		end

		self[1] = VerticalGroup:new({
			VerticalSpan:new({ width = math.max(0, math.floor(target_y)) }),
			card_row,
		})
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

	local layout = self._layout or getPopupStyleLayout(self.style_id)
	local face = Font:getFace("cfont", layout.breadcrumb_font_size)
	local count = #labels

	local function measure(text, bold)
		local probe = TextWidget:new({ text = text, face = face, bold = bold })
		local w = probe:getSize().w
		probe:free()
		return w
	end

	local arrow_w = measure(BREADCRUMB_ARROW_TEXT, false)
	local ellipsis_w = measure(BREADCRUMB_ELLIPSIS_TEXT, false)

	-- Walk backwards from the last (current, bold) word, greedily including
	-- older steps while they still fit alongside their arrow.
	local included_from = count + 1 -- lowest index included so far (exclusive bound)
	local used_width = 0

	for i = count, 1, -1 do
		local is_last = (i == count)
		local word_w = measure(labels[i], is_last)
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

	-- Degenerate case: even the single last word doesn't fit the width on its
	-- own. Show just the word (unbounded), rather than nothing at all.
	if included_from > count then
		included_from = count
	end

	local widgets = {}
	local truncated = included_from > 1

	if truncated then
		table.insert(widgets, TextWidget:new({ text = BREADCRUMB_ELLIPSIS_TEXT, face = face }))
		table.insert(widgets, TextWidget:new({ text = BREADCRUMB_ARROW_TEXT, face = face }))
	end

	for i = included_from, count do
		local is_last = (i == count)
		if is_last then
			table.insert(widgets, TextWidget:new({ text = labels[i], face = face, bold = true }))
		else
			table.insert(widgets, BreadcrumbWord:new({
				text = labels[i],
				face = face,
				bold = false,
				callback = self.breadcrumb_callback and function()
					self.breadcrumb_callback(i)
				end,
			}))
			table.insert(widgets, TextWidget:new({ text = BREADCRUMB_ARROW_TEXT, face = face }))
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
-- Labels are NEVER truncated: every tab is exactly as wide as its own full
-- text (there is no max_width / ellipsis anywhere in this row). If the whole
-- row would be wider than the popup, the gap between tabs shrinks first and,
-- only if that still isn't enough, the font size is reduced a step at a time
-- until every full label fits on the one row.
function Card:makeKindleTabsRow(width)
	local tabs = self.kindle_tabs
	if type(tabs) ~= "table" or #tabs == 0 then
		return HorizontalGroup:new({})
	end

	local layout = self._layout or getPopupStyleLayout(self.style_id)
	local base_font_size = layout.breadcrumb_font_size + 2
	local min_font_size = math.max(8, base_font_size - 8)
	local base_gap = Screen:scaleBySize(20)
	local min_gap = Screen:scaleBySize(8)
	local bar_thickness = Screen:scaleBySize(3)
	local bar_gap = Screen:scaleBySize(3)
	local gap_count = #tabs - 1

	-- Total width of all the (full, untruncated) labels at a given font size.
	local function measureLabels(font_size)
		local face = Font:getFace("cfont", font_size)
		local total = 0
		for _, tab in ipairs(tabs) do
			local probe = TextWidget:new({
				text = tab.label or "",
				face = face,
				bold = tab.active and true or false,
			})
			local size = probe:getSize()
			total = total + (size and size.w or 0)
			probe:free()
		end
		return face, total
	end

	local function computeGap(labels_total)
		if gap_count <= 0 then
			return 0
		end
		local free = math.floor((width - labels_total) / gap_count)
		return math.max(min_gap, math.min(base_gap, free))
	end

	local font_size = base_font_size
	local face, labels_total = measureLabels(font_size)
	local gap = computeGap(labels_total)
	while font_size > min_font_size and labels_total + gap * gap_count > width do
		font_size = font_size - 1
		face, labels_total = measureLabels(font_size)
		gap = computeGap(labels_total)
	end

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

-- Builds the footer row of buttons.
--
-- IMPORTANT (issue: custom Button Text getting truncated like "Traduc..."):
-- in the "justify" layout mode (Classic/Kindle) each button now measures
-- the natural width its own label needs -- using the exact same face/bold
-- settings the button will render with -- and only then distributes any
-- leftover horizontal space evenly between the buttons. When the sum of
-- the natural widths already exceeds the available row width, the buttons
-- are shrunk proportionally but never below their own measured minimum, so
-- a fully visible (non-truncated) label is the preferred outcome in every
-- case. TextWidget's own max_width/ellipsis path is only ever hit as a last
-- resort when the sum genuinely cannot fit even at minimum size.
function Card:makeButtons(width)
	local layout = self._layout or getPopupStyleLayout(self.style_id)
	local button_height = self.button_row_height or BUTTON_HEIGHT
	local icon_size = self.button_icon_size or KOREADER_ICON_SIZE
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

	-- Kobo's reference footer: small, natural-width icon buttons packed
	-- together and pinned to the left, with the rest of the row left empty
	-- -- never stretched/justified to fill the full width like Classic.
	if layout.button_layout_mode == "compact_left" then
		local compact_height = math.floor(button_height * (layout.button_height_scale or 1))
		local compact_icon_size = math.floor(icon_size * (layout.button_icon_scale or 1))
		local gap = layout.button_compact_gap or 0

		local function makeCompactButton(spec, callback)
			spec = spec or {}
			return PreviewButton:new({
				text = spec.text,
				icon = spec.icon,
				icon_file = spec.icon_file,
				face = self.button_face,
				disabled = spec.disabled,
				width = nil,
				auto_width = true, -- natural width, not stretched to fill a slot
				no_truncate = true,
				height = compact_height,
				icon_width = compact_icon_size,
				icon_height = compact_icon_size,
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
	-- distribute. Only when the row genuinely can't fit everything at
	-- minimum size do we compress; in that (rare) case TextWidget still
	-- truncates as a last resort.
	local separator_count = math.max(0, button_count - 1)
	local available_button_width = math.max(1, width - separator_width * separator_count)

	local text_probe_face = self.button_face or Font:getFace("cfont", UI_FONT_SIZE)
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
				face = text_probe_face,
				bold = true,
			})
			local sz = probe:getSize()
			probe:free()
			min_w = (sz and sz.w or 0) + 2 * Size.padding.button + Screen:scaleBySize(4)
		end
		min_widths[index] = min_w
		total_min = total_min + min_w
	end

	local use_min_widths = total_min <= available_button_width
	local per_button_extra, extra_remainder, fallback_button_width, fallback_remainder
	if use_min_widths then
		local extra = available_button_width - total_min
		per_button_extra = math.floor(extra / button_count)
		extra_remainder = extra - per_button_extra * button_count
	else
		-- Ni siquiera cabe el texto mínimo: reparto proporcional al ancho
		-- disponible, nunca por debajo del mínimo calculado para cada
		-- botón (así el texto personalizado nunca queda cortado "de
		-- gratis", y en el peor caso el widget aún tiene margen para
		-- mostrar el texto completo).
		fallback_button_width = math.floor(available_button_width / button_count)
		fallback_remainder = available_button_width - (fallback_button_width * button_count)
	end

	local function getButtonWidth(index)
		if use_min_widths then
			local w = min_widths[index] + per_button_extra
			if index <= extra_remainder then
				w = w + 1
			end
			return w
		end
		local w = fallback_button_width + (index <= fallback_remainder and 1 or 0)
		return math.max(w, min_widths[index] or 0)
	end

	local function makeButton(spec, callback, index)
		spec = spec or {}
		return PreviewButton:new({
			text = spec.text,
			icon = spec.icon,
			icon_file = spec.icon_file,
			face = self.button_face,
			disabled = spec.disabled,
			width = getButtonWidth(index),
			no_truncate = true,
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

function Card:getWidgetHeight(widget, fallback)
	local ok, size = pcall(function()
		return widget:getSize()
	end)

	if ok and size and size.h then
		return size.h
	end

	return fallback
end

-- Attempts to read the natural (unclamped) rendered height of an already
-- constructed ScrollHtmlWidget -- i.e. how tall its html content actually is,
-- regardless of the `height` it was given to fit inside. This is what lets
-- the popup shrink to short content (a brief definition, "No hay
-- coincidencias", a one-line error, ...) instead of always reserving the
-- user-configured maximum height.
--
-- KOReader's ScrollHtmlWidget/HtmlBoxWidget (frontend/ui/widget/htmlboxwidget.lua)
-- exposes exactly one public API for this: `getSinglePageHeight()`. It lays
-- out the html at the widget's current width/height, and returns the actual
-- used (ink) height of the content *only* when everything fits on a single
-- MuPDF "page" inside the box we gave it (i.e. page_count == 1); it returns
-- nil when the content needs more than one page, meaning it's taller than
-- the box we built it with and would need to scroll. That nil case is
-- exactly the signal we want too: "don't shrink, this content needs the
-- full ceiling (or more, via scrolling)".
--
-- Every access is still pcall-guarded and falls back to returning nil
-- (meaning "unknown, use the estimator or the ceiling instead") on any
-- error, so a KOReader version where this internal differs simply keeps the
-- previous fixed-max-height behaviour instead of breaking.
function Card:getHtmlContentHeight(widget)
	if not widget or not widget.getSinglePageHeight then
		return nil
	end

	local ok, h = pcall(function()
		return widget:getSinglePageHeight()
	end)

	if ok and type(h) == "number" and h > 0 then
		return h
	end

	return nil
end

-- Rough but entirely self-contained estimate of how tall `html_body` will
-- render at `content_width` with this plugin's own font size, expressed in
-- the same scaled-pixel units as `self.height`.
--
-- Unlike `getHtmlContentHeight` above, this never depends on any
-- KOReader-internal widget field (those vary across versions/devices, and
-- when absent silently leave the popup always at the full max height). It
-- only strips the html down to plain text and does simple line-wrapping
-- arithmetic using metrics that mirror the CSS this plugin itself renders
-- with (body { line-height: 1.3 }, no extra body/paragraph padding or
-- margin -- see getBaseCss()). It deliberately errs toward a slightly
-- *taller* estimate rather than a shorter one: an estimate that's a bit too
-- tall just leaves a little unused space, while one that's too short would
-- clip the last line of text.
function Card:estimateHtmlContentHeight(content_width, html_body)
	if not html_body or html_body == "" or not content_width or content_width <= 0 then
		return nil
	end

	local text = html_body

	-- Block-level tags force a line break; turn each into "\n" *before*
	-- stripping tags, so paragraph/list-item/heading boundaries aren't lost.
	text = text:gsub("<%s*br%s*/?%s*>", "\n")
	text = text:gsub("<%s*/?%s*p[^>]*>", "\n")
	text = text:gsub("<%s*/?%s*div[^>]*>", "\n")
	text = text:gsub("<%s*/?%s*li[^>]*>", "\n")
	text = text:gsub("<%s*/?%s*h[1-6][^>]*>", "\n")
	-- Strip every remaining tag (inline formatting, spans, links, etc.).
	text = text:gsub("<[^>]+>", "")
	-- Decode the handful of entities that actually show up in this plugin's
	-- own generated markup.
	text = text:gsub("&nbsp;", " ")
	text = text:gsub("&amp;", "&")
	text = text:gsub("&lt;", "<")
	text = text:gsub("&gt;", ">")
	text = text:gsub("&quot;", '"')
	text = text:gsub("&#39;", "'")
	-- Trim leading/trailing blank lines so a single paragraph/list item at
	-- the very start or end of the markup doesn't add a spurious extra
	-- blank line to the count.
	text = text:gsub("^%s*\n+", "")
	text = text:gsub("\n+%s*$", "")

	local font_size = self.doc_font_size or Screen:scaleBySize(18)
	-- Average glyph advance width for a proportional latin font, as a
	-- fraction of the font size. Deliberately generous (assumes slightly
	-- *wider* characters than typical) so the estimated line count -- and
	-- therefore height -- errs tall rather than short.
	local avg_char_width = font_size * 0.62
	local chars_per_line = math.max(1, math.floor(content_width / avg_char_width))
	local line_height = font_size * 1.3 -- matches this plugin's own body { line-height: 1.3 }

	local total_lines = 0
	local saw_content = false
	local prev_blank = false
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
		if trimmed == "" then
			-- Collapse runs of consecutive blank lines down to a single
			-- blank line's worth of height (normal whitespace-collapsing
			-- behaviour), and ignore leading blank lines entirely.
			if saw_content and not prev_blank then
				total_lines = total_lines + 1
				prev_blank = true
			end
		else
			local wrapped = math.max(1, math.ceil(#trimmed / chars_per_line))
			total_lines = total_lines + wrapped
			saw_content = true
			prev_blank = false
		end
	end

	if not saw_content or total_lines <= 0 then
		return nil
	end

	-- Small safety buffer for rounding/descenders/inline images.
	return math.ceil(total_lines * line_height) + Screen:scaleBySize(6)
end

function Card:makeHtmlWidget(content_width, height, html_body)
	return ScrollHtmlWidget:new({
		html_body = html_body or self.html_body,
		is_xhtml = true,
		css = self.css or CardHtml.getBaseCss("", UI_FONT_FACE, POPUP_STYLE_DEFAULT),
		html_resource_directory = self.html_resource_directory,
		default_font_size = self.doc_font_size,
		width = content_width,
		height = height,
		scroll_bar_width = Screen:scaleBySize(6),
		text_scroll_span = Screen:scaleBySize(8),
		dialog = self.dialog,
		highlight_text_selection = true,
		html_link_tapped_callback = self.link_tapped_callback,
	})
end

function Card:onShow()
	UIManager:setDirty(self.dialog, function()
		return "ui", self.container.dimen
	end)
end

function Card:onCloseWidget()
	UIManager:setDirty(self.dialog, function()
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
	end

	return false
end

function Card:onHoldStartText(_arg, ges)
	if self.container and self.container.dimen and ges and ges.pos
		and ges.pos:notIntersectWith(self.container.dimen) then
		-- Hold started on the book text behind the card. Returning false is
		-- not enough to select a word there: UIManager only offers gestures
		-- to the topmost window and to always-active ones, never to the
		-- reader underneath, so it has to be handed over.
		return self.hold_outside_callback and self.hold_outside_callback(ges) or false
	end

	local box = self.htmlwidget and self.htmlwidget.htmlbox_widget
	if not box or not box.onHoldStartText then
		return false
	end
	return box:onHoldStartText(_arg, ges)
end

-- Dragging and releasing belong to the press that started inside the card,
-- even once the finger has slipped past its edge.
function Card:onHoldPanText(_arg, ges)
	local box = self.htmlwidget and self.htmlwidget.htmlbox_widget
	if not box or not box.onHoldPanText then
		return false
	end
	return box:onHoldPanText(_arg, ges)
end

function Card:onHoldReleaseText(_arg, ges)
	local box = self.htmlwidget and self.htmlwidget.htmlbox_widget
	if not box or not box.onHoldReleaseText then
		return false
	end

	local selected_text
	local ok = box:onHoldReleaseText(function(text)
		selected_text = text
	end, ges)

	if selected_text and selected_text ~= "" and self.lookup_word_callback then
		self.lookup_word_callback(selected_text)
	end

	return ok
end

function Card:onSwipeFollow(_arg, ges)
	if not ges or not ges.direction then
		return false
	end

	if ges.direction == "west" then
		return self:onNextDictionary()
	elseif ges.direction == "east" then
		return self:onPrevDictionary()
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
-- Kobo-style "Highlight / Add Note" card shown alongside the dictionary
-- definition popup for a selection. Positioned right against the selection
-- itself -- just above it or just below it (see anchor_top, decided as the
-- edge *opposite* wherever the dictionary card ends up, via shouldAnchorTop)
-- -- horizontally centered on the selection's own bounding box (clamped to
-- stay fully on screen), rather than floating at the screen edge like the
-- full-width dictionary card does. This matches the look of KOReader's own
-- native "Highlight / Add Note / Search" prompt (ReaderHighlight
-- :showHighlightPrompt): a compact box that hugs the selected text, italic
-- centered labels, a thin separator line between rows.
--
-- Still reuses this file's shared style tokens rather than hardcoding new
-- ones -- the same getPopupStyleLayout() constants (border thickness/color,
-- radius, separator color, outer screen margin), the same FrameContainer
-- card shape, the same FloatingDictAnim.animateShow/animateClose wipe
-- transition, and the same PreviewButton widget every other button row in
-- this file already uses -- so it still reads as part of the same coherent
-- UI, just positioned the way the native prompt is instead of as an
-- edge-to-edge bar.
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
	local row_height = Screen:scaleBySize(46 * (font_size / UI_FONT_SIZE) * (layout.button_height_scale or 1))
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

	-- Same font (family + size) the dictionary card itself uses -- see
	-- getDocFontFace, used identically by buildPreviewPayload for the
	-- dictionary's own text -- so the two cards always stay visually in
	-- sync with no separate font setting of their own.
	local face = getDocFontFace(self.plugin, font_size)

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
	local sel_left, sel_right, sel_top, sel_bottom
	for _, box in ipairs(self.boxes or {}) do
		if type(box) == "table" and box.x and box.y and box.w and box.h then
			local x0, x1 = box.x, box.x + box.w
			local y0, y1 = box.y, box.y + box.h
			sel_left = sel_left and math.min(sel_left, x0) or x0
			sel_right = sel_right and math.max(sel_right, x1) or x1
			sel_top = sel_top and math.min(sel_top, y0) or y0
			sel_bottom = sel_bottom and math.max(sel_bottom, y1) or y1
		end
	end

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

function SmallMenu:getWindowBehind()
	local windows = UIManager._window_stack or {}
	for i = #windows, 2, -1 do
		if windows[i].widget == self then
			return windows[i - 1].widget
		end
	end
end

-- This menu has no use for swipes and long-presses: they are meant for the
-- window right behind it (the dictionary card, or KOReader's own dictionary
-- window while the card is turned off), so they are handed to it. Just
-- returning false would not do: UIManager only offers gestures to the topmost
-- window and to always-active ones.
function SmallMenu:passOn(ges)
	local below = self:getWindowBehind()
	if below and self.plugin and below ~= self.plugin.ui then
		below:handleEvent(Event:new("Gesture", ges))
	elseif self.plugin and ges and ges.ges == "hold" then
		return self.plugin:restartSelection(ges) -- only the book behind it
	end
	return true
end

function SmallMenu:onSwipeFollow(_arg, ges)
	return self:passOn(ges)
end

-- A long-press on the menu itself is not meant for anything behind it. Where
-- the finger went down decides that for the whole gesture, so a selection
-- being dragged in the card is not cut off when it passes over the menu.
function SmallMenu:onHoldStartText(_arg, ges)
	self.held_on_menu = ges and ges.pos and self.card and self.card.dimen
		and not ges.pos:notIntersectWith(self.card.dimen)
	return self.held_on_menu or self:passOn(ges)
end

function SmallMenu:onHoldPanText(_arg, ges)
	return self.held_on_menu or self:passOn(ges)
end

function SmallMenu:onHoldReleaseText(_arg, ges)
	return self.held_on_menu or self:passOn(ges)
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
	-- that here. Returning false lets it propagate down to the dictionary
	-- popup underneath, which handles it itself -- this is what keeps the
	-- dictionary fully interactive while this menu is still open, instead
	-- of this menu's full-screen catch-all eating every tap not meant for
	-- it.
	local dict_popup = self.plugin and self.plugin.current_popup
	local dict_dimen = dict_popup and dict_popup.container and dict_popup.container.dimen
	if dict_dimen and not ges.pos:notIntersectWith(dict_dimen) then
		return false
	end

	-- 3. Outside both boxes: close this menu, and let the tap go on to the
	-- dictionary behind it, which closes as well. The card gets it from
	-- UIManager; KOReader's own dictionary window, which is open while the card
	-- is turned off, only gets it from here (also a tap on one of its buttons).
	local below = self:getWindowBehind()
	self:onClose()
	if below and below.dict_frame then
		below:handleEvent(Event:new("Gesture", ges))
		return true
	end
	return false
end

Card.SmallMenu = SmallMenu
Card.STYLES = POPUP_STYLES -- in the order of the settings menu
Card.STYLE_DEFAULT = POPUP_STYLE_DEFAULT
Card.STYLE_KOBO = POPUP_STYLE_KOBO
Card.STYLE_KINDLE = POPUP_STYLE_KINDLE
Card.FONT_SIZE = UI_FONT_SIZE
Card.getFontFamily = getDocFontFamily
Card.getFontFace = getDocFontFace
Card.getFontCss = resolveCssFont

return Card
