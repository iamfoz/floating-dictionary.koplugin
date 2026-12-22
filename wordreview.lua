--[[--
wordreview.lua -- the words saved for review: the card that shows one of them
when a book is opened or the device wakes up, the list of all words, and the
flashcards. The words themselves are kept by wordstore.lua.
--]]--

local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Event = require("ui/event")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local lfs = require("libs/libkoreader-lfs")
local LineWidget = require("ui/widget/linewidget")
local RenderText = require("ui/rendertext")
local ScrollableContainer = require("ui/widget/container/scrollablecontainer")
local ScrollTextWidget = require("ui/widget/scrolltextwidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local util = require("util")
local T = require("ffi/util").template
local TextUtil = require("textutil")
local WordStore = require("wordstore")
local _ = require("l10n").gettext

local Screen = Device.screen

-- Without this, the "random" words are the same ones in the same order every time that KOReader is started.
math.randomseed(os.time())

local WordReview = {}

-------------------------------------------------------------------------------
-- Kindle Vocabulary Builder-style UI kit
-------------------------------------------------------------------------------
--
-- Everything in this section is purely cosmetic plumbing for the "Word
-- Review" list screen and the "Flashcards" screen below (see
-- showManageWordsScreen / showFlashcardsScreen further down this file). No
-- data logic lives here: these helpers only ever take already-computed rows/
-- strings/callbacks and turn them into thin-bordered, sharp-cornered,
-- shadow-free widgets in the spirit of Kindle's Vocabulary Builder --
-- deliberately plain so the screen reads as a native KOReader tool rather
-- than an app-like overlay.
local UI_FONT_SIZE = 20
local HAIRLINE = Size.border.thin or math.max(1, Screen:scaleBySize(1))
local COLOR_LINE = Blitbuffer.COLOR_GRAY
local COLOR_MUTED = Blitbuffer.COLOR_GRAY
-- Shared color for the two nav/action labels that must always read as the
-- same visual weight ("Exit Flashcards" and "Mark as Mastered" -- see the
-- header of showFlashcardsScreen below). Kept as one explicit constant,
-- rather than each button separately defaulting to the widget's own
-- default color, so the two can never drift apart again.
local COLOR_NAV_TEXT = Blitbuffer.COLOR_BLACK

local SIDE_MARGIN = Screen:scaleBySize(18)
local TOP_BAR_HEIGHT = Screen:scaleBySize(44)
local SUBBAR_HEIGHT = Screen:scaleBySize(34)
local BOTTOM_BUTTON_HEIGHT = Screen:scaleBySize(54)
local SECTION_GAP = Screen:scaleBySize(8)

-- Kindle Vocabulary Builder-style word grid: fixed number of equal-width
-- columns, each word inside a short horizontal rectangle (barely taller
-- than the word itself) rather than a square -- word boxes never resize to
-- fit their content (see fitWordInBox below, which truncates instead).
local GRID_COLS = 3
local GRID_GAP = Screen:scaleBySize(10)

-- Wraps an already-built widget (anything with a getSize()) so it becomes
-- tappable/holdable, without pulling in a whole custom widget class per
-- button. Mirrors the same dimen-from-getSize()-only convention already used
-- by every other ad-hoc tappable widget in this plugin (see main.lua's
-- PreviewButton), so it behaves identically once placed by a parent
-- container/UIManager.
local function wrapTappable(widget, callback, hold_callback)
	if not callback and not hold_callback then
		return widget
	end
	local wrapper = InputContainer:new({
		dimen = widget:getSize(),
		widget,
	})
	wrapper.ges_events = {}
	if callback then
		wrapper.ges_events.Tap = {
			GestureRange:new({ ges = "tap", range = wrapper.dimen }),
		}
		wrapper.onTap = function()
			callback()
			return true
		end
	end
	if hold_callback then
		wrapper.ges_events.Hold = {
			GestureRange:new({ ges = "hold", range = wrapper.dimen }),
		}
		wrapper.onHold = function()
			hold_callback()
			return true
		end
	end
	return wrapper
end

-- Same idea as wrapTappable, but for a horizontal swipe gesture -- used to
-- flip between installed dictionaries in the Flashcards "See Definition"
-- view (see showFlashcardsScreen below), the same gesture KOReader's own
-- dictionary popup uses for the same purpose.
local function wrapSwipeable(widget, on_swipe_left, on_swipe_right)
	local wrapper = InputContainer:new({
		dimen = widget:getSize(),
		widget,
	})
	wrapper.ges_events = {
		Swipe = { GestureRange:new({ ges = "swipe", range = wrapper.dimen }) },
	}
	wrapper.onSwipe = function(_, _, ges)
		local direction = BD.flipDirectionIfMirroredUILayout(ges.direction)
		if direction == "west" and on_swipe_left then
			on_swipe_left()
		elseif direction == "east" and on_swipe_right then
			on_swipe_right()
		end
		return true
	end
	return wrapper
end

local function hairline(width, color)
	return LineWidget:new({
		background = color or COLOR_LINE,
		dimen = Geom:new({ w = width, h = HAIRLINE }),
	})
end

-- Lays `left` and `right` out at the opposite ends of a `width`-wide row,
-- vertically centered to `height` -- the building block for every header/
-- sub-bar row in both screens below (title + close, "Words" + filter,
-- "Exit Flashcards" + "Words mastered", card header, etc).
local function edgeRow(left, right, width, height)
	local left_size = left and left:getSize() or { w = 0, h = 0 }
	local right_size = right and right:getSize() or { w = 0, h = 0 }
	local gap_w = math.max(0, width - left_size.w - right_size.w)
	local widgets = {}
	if left then
		table.insert(widgets, CenterContainer:new({ dimen = Geom:new({ w = left_size.w, h = height }), left }))
	end
	table.insert(widgets, HorizontalSpan:new({ width = gap_w }))
	if right then
		table.insert(widgets, CenterContainer:new({ dimen = Geom:new({ w = right_size.w, h = height }), right }))
	end
	return HorizontalGroup:new(widgets)
end

-- Same idea as edgeRow, but with a third, horizontally-centered piece in the
-- middle (e.g. the "Word Review" title, flanked by the menu icon and the ✕
-- close button) -- the remaining width is split so the center widget is
-- always dead-center of the full `width`, regardless of how wide the two
-- side widgets are.
local function threeRow(left, center, right, width, height)
	local left_w = left and left:getSize().w or 0
	local right_w = right and right:getSize().w or 0
	local center_w = math.max(0, width - left_w - right_w)
	return HorizontalGroup:new({
		CenterContainer:new({ dimen = Geom:new({ w = left_w, h = height }), left or HorizontalSpan:new({ width = 0 }) }),
		CenterContainer:new({ dimen = Geom:new({ w = center_w, h = height }), center }),
		CenterContainer:new({ dimen = Geom:new({ w = right_w, h = height }), right or HorizontalSpan:new({ width = 0 }) }),
	})
end

-- A plain, borderless piece of tappable text (title-bar icons, "Words",
-- filter labels, "See Definition", "Mark as Mastered", arrows, ...). Kept
-- deliberately text-only -- no icon glyphs, no background chip -- to match
-- the flat, native-reader look the redesign asks for.
local function textButton(text, size, bold, color, callback, hold_callback)
	local widget = TextWidget:new({
		text = text,
		face = Font:getFace("cfont", size or UI_FONT_SIZE),
		bold = bold,
		fgcolor = color,
	})
	return wrapTappable(widget, callback, hold_callback)
end

-- Fits `word` inside `max_w` pixels at `face`, never growing the box to
-- accommodate it: if it doesn't fit as-is, it's cut down and a literal
-- "..." is appended (e.g. "automatic" -> "automati...", never the
-- single-glyph "…" RenderText would otherwise use), so every box in the
-- grid keeps exactly the same footprint no matter how long the word is.
local ELLIPSIS = "..."
local function fitWordInBox(word, face, max_w)
	if not word or word == "" then return word end
	local full_w = RenderText:sizeUtf8Text(0, nil, face, word).x
	if full_w <= max_w then
		return word
	end
	local dots_w = RenderText:sizeUtf8Text(0, nil, face, ELLIPSIS).x
	local budget = math.max(0, max_w - dots_w)
	local sub = RenderText:getSubTextByWidth(word, face, budget, false, false)
	return sub .. ELLIPSIS
end

-- The Flashcards card's headline word (see showFlashcardsScreen below), at the
-- largest font size (from max_size down to min_size) at which it stays on one
-- line of `width`: the card shows the complete word, unlike the boxes of the
-- list. What is too long even for min_size gets more lines, as far as max_h
-- allows.
local function buildHeadline(text, width, max_h, max_size, min_size)
	local size = max_size
	while true do
		local widget = TextBoxWidget:new({
			text = text,
			face = Font:getFace("cfont", size),
			bold = true,
			width = width,
			height = size == min_size and max_h or nil,
			height_adjust = true,
			height_overflow_show_ellipsis = true,
			alignment = "center",
			auto_para_direction = true,
		})
		if size == min_size or widget:getAllLineCount() == 1 then
			return widget
		end
		widget:free()
		size = size - 1
	end
end

-- Lays any number of items out as equal-width tabs across `width` (the last
-- tab absorbs any leftover pixel from integer division) -- used for the
-- Words / Random / Mastered pestañas below, so all three always look and
-- behave like one consistent set of navigation buttons.
local function tabRow(items, width, height)
	local seg_w = math.floor(width / #items)
	local widgets = {}
	for i, item in ipairs(items) do
		local w = (i == #items) and (width - seg_w * (#items - 1)) or seg_w
		table.insert(widgets, CenterContainer:new({ dimen = Geom:new({ w = w, h = height }), item }))
	end
	return HorizontalGroup:new(widgets)
end

-- A single word-list box: a thin-bordered, sharp-cornered horizontal
-- rectangle exactly `box_w` by `box_h` (box_h just tall enough for one line
-- of text -- see the caller, which derives it from the label's own font
-- metrics), the word centered inside, with a small muted checkmark in the
-- corner when the word has been marked as mastered (row.mastered) -- the
-- "discreet" mastered indicator asked for. The box itself never resizes for
-- long words -- see fitWordInBox above, which truncates the label instead
-- so every box in the grid stays identical. `dimmed` greys the row out
-- while it's selected in multi-select mode, the same visual convention
-- KOReader's own Menu uses for selected items.
local function buildWordRow(row, box_w, box_h, dimmed, callback, hold_callback)
	local inner_w = box_w - 2 * HAIRLINE
	local inner_h = box_h - 2 * HAIRLINE

	local label_face = Font:getFace("cfont", UI_FONT_SIZE - 1)
	local mark_w = 0
	local mark
	if row.mastered then
		mark = TextWidget:new({
			text = "✓",
			face = Font:getFace("cfont", UI_FONT_SIZE - 4),
			fgcolor = COLOR_MUTED,
		})
		mark_w = mark:getSize().w + Screen:scaleBySize(10)
	end

	local label_max_w = math.max(0, inner_w - mark_w - Screen:scaleBySize(8))
	local label = TextWidget:new({
		text = fitWordInBox(row.word, label_face, label_max_w),
		face = label_face,
		fgcolor = dimmed and COLOR_MUTED or Blitbuffer.COLOR_BLACK,
	})

	local content
	if mark then
		content = HorizontalGroup:new({
			CenterContainer:new({ dimen = Geom:new({ w = inner_w - mark_w, h = inner_h }), label }),
			CenterContainer:new({ dimen = Geom:new({ w = mark_w, h = inner_h }), mark }),
		})
	else
		content = CenterContainer:new({ dimen = Geom:new({ w = inner_w, h = inner_h }), label })
	end

	local frame = FrameContainer:new({
		background = dimmed and Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_WHITE,
		bordersize = HAIRLINE,
		color = COLOR_LINE,
		radius = 0,
		padding = 0,
		content,
	})

	return wrapTappable(frame, callback, hold_callback)
end

-- `text` with `target_word` in bold, for a TextBoxWidget: the looked-up word
-- stands out clearly from the rest of its sentence.
local function emphasize(text, target_word)
	if not TextUtil.splitAt(text, target_word) then
		-- Older versions saved "don't" also where the book has "don’t".
		target_word = target_word:gsub("'", "’")
	end
	return TextBoxWidget.PTF_HEADER .. TextUtil.mark(text, target_word, function(word)
		return TextBoxWidget.PTF_BOLD_START .. word .. TextBoxWidget.PTF_BOLD_END
	end)
end

-- KOReader's util.htmlToPlainText only knows <br> and <p>. Without this, the
-- meanings of a word would run together when they stand in a list.
local BLOCK_TAGS = {}
for tag in ("blockquote dd div dl dt h1 h2 h3 h4 h5 h6 hr li ol table tr ul"):gmatch("%w+") do
	BLOCK_TAGS[tag] = true
end

local function htmlToText(html)
	html = html:gsub("</?(%w+)[^>]*>%s*", function(tag)
		tag = tag:lower()
		return BLOCK_TAGS[tag] and "\1" or (tag == "td" or tag == "th") and " " or nil
	end)
	-- One line break for all that stand together, but no tab goes: it indents a paragraph.
	local text = util.htmlToPlainText(html):gsub("[%s\1]*\1[ \n\1]*", "\n")
	return util.trim(text)
end

-- Full-bleed, single-purpose screen container shared by both the word list
-- and the flashcards view: white background, no title bar of its own (each
-- caller builds its own header row as part of the body), closes on outside
-- tap/Back key, same convention as every other full-screen panel already in
-- this plugin.
local FullScreenPanel = InputContainer:extend({
	build_body = nil, -- function(panel) that returns what the panel shows
	close_callback = nil,
	-- Optional: the ScrollableContainer instance embedded in the body, if any
	-- (see the word grid in showManageWordsScreen below). ScrollableContainer
	-- looks this up via its show_parent to redraw only the scrolled region
	-- instead of the whole screen.
	cropping_widget = nil,
})

function FullScreenPanel:init()
	-- Deliberately no whole-screen "tap to close" gesture here: unlike a
	-- centered popup card, this panel covers the entire screen, so there is
	-- no "outside" region to tap -- and grabbing the whole area would steal
	-- taps meant for the rows/buttons inside `body`. Closing happens only
	-- through each screen's own explicit close target (the ✕/"Exit
	-- Flashcards" button built into `body`) or the Back key below.
	if Device:hasKeys() then
		self.key_events = { Close = { { Device.input.group.Back } } }
	end
	self.covers_fullscreen = true
	self:build()
end

function FullScreenPanel:build()
	local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
	self.dimen = Geom:new({ x = 0, y = 0, w = screen_w, h = screen_h })
	self.cropping_widget = nil
	self[1] = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = 0,
		padding = 0,
		width = screen_w,
		height = screen_h,
		self:build_body(),
	})
end

-- Shows what has changed. In the same window: another one would make the whole
-- screen flash, and would not stay behind the flashcards.
function FullScreenPanel:update()
	local old_body = self[1]
	self:build()
	old_body:handleEvent(Event:new("CloseWidget")) -- gives its memory back
	UIManager:setDirty(self, "ui")
end

-- The device was turned, or the window has got another size.
function FullScreenPanel:onScreenResize()
	self:update()
end

function FullScreenPanel:onShow()
	UIManager:setDirty(self, "full")
end

function FullScreenPanel:onCloseWidget()
	UIManager:setDirty(nil, "full")
end

function FullScreenPanel:onClose()
	UIManager:close(self)
	if self.close_callback then
		self.close_callback()
	end
	return true
end

-- Persisted, user-facing toggles: whether the review popup should be shown
-- automatically when a book is opened, and/or whenever KOReader wakes up
-- from suspend. Two fully independent settings -- either, both, or neither
-- can be on at once. Off by default would defeat the point of a discovery
-- feature, so both default to *on* (nilOrTrue), same convention as every
-- other boolean setting in this plugin.
WordReview.SETTING_ENABLED_ON_OPEN = "floatingdictionary_wordreview_on_open"
WordReview.SETTING_ENABLED_ON_RESUME = "floatingdictionary_wordreview_on_resume"

-- Where review words are allowed to come from. Three independent modes:
--   "saved"  -- only words the user explicitly added via the small
--              selection menu's "Save for review" button (see
--              main.lua:addSelectionToWordReview / recordLookup below).
--   "random" -- only random headwords pulled from the installed
--              dictionaries (pickFallbackWord), same as this feature's
--              original behavior.
--   "both"   -- try the user's saved words first, falling back to a random
--              headword when there's nothing saved yet for this book.
-- Defaults to "both" so the feature still shows something useful before the
-- user has manually saved any word.
WordReview.SETTING_REVIEW_SOURCE_MODE = "floatingdictionary_wordreview_source_mode"
WordReview.SOURCE_MODE_SAVED = "saved"
WordReview.SOURCE_MODE_RANDOM = "random"
WordReview.SOURCE_MODE_BOTH = "both"

local VALID_SOURCE_MODES = {
	[WordReview.SOURCE_MODE_SAVED] = true,
	[WordReview.SOURCE_MODE_RANDOM] = true,
	[WordReview.SOURCE_MODE_BOTH] = true,
}

function WordReview:getReviewSourceMode()
	local saved = G_reader_settings:readSetting(self.SETTING_REVIEW_SOURCE_MODE)
	if type(saved) == "string" and VALID_SOURCE_MODES[saved] then
		return saved
	end
	return self.SOURCE_MODE_BOTH
end

function WordReview:setReviewSourceMode(mode)
	if not VALID_SOURCE_MODES[mode] then
		mode = self.SOURCE_MODE_BOTH
	end
	G_reader_settings:saveSetting(self.SETTING_REVIEW_SOURCE_MODE, mode)
end

-- How many words to consider "first-run/no-history" fallback candidates in
-- one go when picking a random dictionary entry (see pickFallbackWord).
local FALLBACK_SAMPLE_ATTEMPTS = 6

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

function WordReview:isEnabledOnOpen()
	return G_reader_settings:nilOrTrue(self.SETTING_ENABLED_ON_OPEN)
end

function WordReview:setEnabledOnOpen(enabled)
	G_reader_settings:saveSetting(self.SETTING_ENABLED_ON_OPEN, enabled and true or false)
end

function WordReview:isEnabledOnResume()
	return G_reader_settings:nilOrTrue(self.SETTING_ENABLED_ON_RESUME)
end

function WordReview:setEnabledOnResume(enabled)
	G_reader_settings:saveSetting(self.SETTING_ENABLED_ON_RESUME, enabled and true or false)
end

-- Menu items for the "Word review" submenu, to be nested under the plugin's
-- existing "Floating Dictionary" menu (see main.lua:addToMainMenu). Two
-- independent checkboxes, one per trigger, so the user can enable either,
-- both, or neither.
--
-- `plugin` is the FloatingDictionary instance (same object every other
-- WordReview method expects), needed here so the "Manage saved words" entry
-- below can open its screen with access to plugin.ui (to resolve the
-- currently open book, if any -- see getKnownBookFiles).
function WordReview:genMenu(plugin)
	local items = {
		{
			text = _("Manage saved words"),
			keep_menu_open = true,
			callback = function()
				self:showManageWordsScreen(plugin)
			end,
			separator = true,
		},
	}

	-- Always shown, so the setting's existence isn't a mystery even before
	-- Vocabulary Builder is installed -- but dimmed and non-interactive
	-- (enabled_func) in that case, with a label explaining why, rather than
	-- offering choices that would silently do nothing. This is the only
	-- place this choice can be made -- never as an interactive prompt at
	-- save time -- so saving a word always stays a single, uninterrupted
	-- tap (see main.lua:addSelectionToWordReview).
	table.insert(items, {
		text_func = function()
			if not plugin:hasVocabBuilder() then
				return _("Save destination (requires Vocabulary Builder)")
			end
			local destination = plugin:getSaveDestination()
			local label = _("Both")
			if destination == "word_review" then
				label = _("Word Review only")
			elseif destination == "vocab_builder" then
				label = _("Vocabulary Builder only")
			end
			return T(_("Save destination: %1"), label)
		end,
		enabled_func = function()
			return plugin:hasVocabBuilder()
		end,
		sub_item_table = {
			{
				text = _("Word Review only"),
				radio = true,
				checked_func = function()
					return plugin:getSaveDestination() == "word_review"
				end,
				callback = function()
					plugin:setSaveDestination("word_review")
				end,
			},
			{
				text = _("Vocabulary Builder only"),
				radio = true,
				checked_func = function()
					return plugin:getSaveDestination() == "vocab_builder"
				end,
				callback = function()
					plugin:setSaveDestination("vocab_builder")
				end,
			},
			{
				text = _("Both"),
				radio = true,
				checked_func = function()
					return plugin:getSaveDestination() == "both"
				end,
				callback = function()
					plugin:setSaveDestination("both")
				end,
			},
		},
		separator = true,
	})

	table.insert(items, {
		text = _("Show review word when opening a book"),
		checked_func = function()
			return self:isEnabledOnOpen()
		end,
		callback = function()
			self:setEnabledOnOpen(not self:isEnabledOnOpen())
		end,
	})
	table.insert(items, {
		text = _("Show review word when waking from sleep"),
		checked_func = function()
			return self:isEnabledOnResume()
		end,
		callback = function()
			self:setEnabledOnResume(not self:isEnabledOnResume())
		end,
		separator = true,
	})
	table.insert(items, {
		text_func = function()
			local mode = self:getReviewSourceMode()
			local label = _("Both")
			if mode == self.SOURCE_MODE_SAVED then
				label = _("Only saved words")
			elseif mode == self.SOURCE_MODE_RANDOM then
				label = _("Only random words")
			end
			return T(_("Word source: %1"), label)
		end,
		sub_item_table = {
			{
				text = _("Only saved words"),
				radio = true,
				checked_func = function()
					return self:getReviewSourceMode() == self.SOURCE_MODE_SAVED
				end,
				callback = function()
					self:setReviewSourceMode(self.SOURCE_MODE_SAVED)
				end,
			},
			{
				text = _("Only random words"),
				radio = true,
				checked_func = function()
					return self:getReviewSourceMode() == self.SOURCE_MODE_RANDOM
				end,
				callback = function()
					self:setReviewSourceMode(self.SOURCE_MODE_RANDOM)
				end,
			},
			{
				text = _("Both"),
				radio = true,
				checked_func = function()
					return self:getReviewSourceMode() == self.SOURCE_MODE_BOTH
				end,
				callback = function()
					self:setReviewSourceMode(self.SOURCE_MODE_BOTH)
				end,
			},
		},
	})

	return items
end

-------------------------------------------------------------------------------
-- Word selection
-------------------------------------------------------------------------------

-- One of the words saved in this book that are still to be learnt. A word that was
-- saved more often comes up more often, but not in proportion: 12 times makes it
-- 3.5 times as likely.
function WordReview:pickSavedWord(plugin)
	local rows, total_weight = {}, 0
	for _, row in ipairs(WordStore.rows(plugin.ui, true)) do
		if not row.mastered then
			row.weight = 1 + math.log(math.max(1, row.count))
			total_weight = total_weight + row.weight
			rows[#rows + 1] = row
		end
	end
	local rest = math.random() * total_weight
	for _, row in ipairs(rows) do
		rest = rest - row.weight
		if rest <= 0 then
			return row
		end
	end
	return rows[#rows]
end

-- Locates the on-disk .ifo file for a given dictionary display name (the
-- same "bookname=" value getInstalledDictionaryNames reads), by scanning the
-- same data directories that function already knows about. Kept here as a
-- small, self-contained scan using only lfs/io, rather than reusing any
-- internal FastDict engine state this module has no visibility into.
local function findIfoFileForDictionary(data_dirs, wanted_bookname)
	local function scanDir(path)
		local ok, iter, dir_obj = pcall(lfs.dir, path)
		if not ok then
			return nil
		end
		for name in iter, dir_obj do
			if name ~= "." and name ~= ".." and name ~= "res" then
				local fullpath = path .. "/" .. name
				local attr = lfs.attributes(fullpath)
				if attr and attr.mode == "directory" then
					local found = scanDir(fullpath)
					if found then
						return found
					end
				elseif attr and attr.mode == "file" and fullpath:match("%.ifo$") then
					local f = io.open(fullpath, "r")
					if f then
						local content = f:read("*all")
						f:close()
						local bookname = content:match("\nbookname=(.-)\r?\n")
							or content:match("^bookname=(.-)\r?\n")
						if bookname == wanted_bookname then
							return fullpath
						end
					end
				end
			end
		end
		return nil
	end

	for _, dir in ipairs(data_dirs) do
		local found = scanDir(dir)
		if found then
			return found
		end
	end
	return nil
end

-- Reads a random headword straight out of an *uncompressed* StarDict .idx
-- file (format: repeated [word]\0[offset:4 bytes][size:4 bytes], per the
-- StarDict file format spec). Only handles this one, common, uncompressed
-- layout deliberately -- compressed .idx.gz indexes or 64-bit-offset
-- variants are simply skipped (return nil) rather than guessed at, since
-- getting the binary layout wrong would silently produce garbage "words".
-- This only ever needs to return *a* plausible word to look up through the
-- normal, already-robust startSdcv path below, so skipping unsupported
-- variants in favor of trying the next dictionary is perfectly safe.
local function randomWordFromIdx(ifo_path)
	local idx_path = ifo_path:gsub("%.ifo$", ".idx")
	if lfs.attributes(idx_path, "mode") ~= "file" then
		return nil -- likely a compressed .idx.gz variant; not handled here
	end

	local f = io.open(idx_path, "rb")
	if not f then
		return nil
	end
	local data = f:read("*all")
	f:close()
	if not data or #data == 0 then
		return nil
	end

	-- Collect the byte offset of the start of every entry's word string, by
	-- scanning for word\0 followed by 8 more bytes (offset+size) and
	-- advancing past each entry as we go. Bails out (returns nil) on any
	-- unexpected structure rather than risking a runaway loop or reading
	-- past the end of the buffer.
	local positions = {}
	local pos = 1
	local len = #data
	local guard = 0
	while pos <= len do
		guard = guard + 1
		if guard > 2000000 then
			break -- sanity cap; should never trigger on a real dictionary
		end
		local nul_pos = data:find("\0", pos, true)
		if not nul_pos then
			break
		end
		local word_len = nul_pos - pos
		if word_len <= 0 or word_len > 512 then
			-- Not a plausible headword length for this format; treat the
			-- whole file as unsupported/unrecognized rather than guessing.
			return nil
		end
		table.insert(positions, pos)
		pos = nul_pos + 1 + 8 -- skip the NUL + 4-byte offset + 4-byte size
	end

	if #positions == 0 then
		return nil
	end

	local chosen_pos = positions[math.random(1, #positions)]
	local nul_pos = data:find("\0", chosen_pos, true)
	if not nul_pos then
		return nil
	end
	local word = data:sub(chosen_pos, nul_pos - 1)
	if not word or word == "" then
		return nil
	end
	return word
end

-- First-run / empty-history fallback: picks a genuinely random headword out
-- of one of the user's installed dictionaries, so the feature always shows
-- *something* useful even before the user has looked up a single word in
-- this book. Tries a handful of times, and a handful of dictionaries, before
-- giving up -- dictionaries with a compressed or otherwise-unsupported index
-- are simply skipped in favor of the next one.
--
-- Returns { word = "..." } or nil if no dictionary
-- could produce anything at all (e.g. no dictionaries installed, or only
-- compressed-index ones present).
function WordReview:pickFallbackWord(plugin)
	local rd = plugin.ui and plugin.ui.dictionary
	if not rd then
		return nil
	end

	local data_dirs = { rd.data_dir }
	if rd.data_dir then
		local ext_dir = rd.data_dir .. "_ext"
		if lfs.attributes(ext_dir, "mode") == "directory" then
			table.insert(data_dirs, ext_dir)
		end
	end

	-- Respects the user's configured dictionary priority order: dictionaries
	-- are tried in that exact order (rather than picked uniformly at random
	-- across all installed dictionaries), so which dictionary the fallback
	-- word happens to come from is consistent with the rest of the plugin's
	-- behavior, even though the word itself is randomly chosen. One that is
	-- switched off for this book could not say what its word means.
	local order = plugin:getDictionariesOfBook()

	for _ = 1, FALLBACK_SAMPLE_ATTEMPTS do
		for _, dict_name in ipairs(order) do
			local ok, ifo_path = pcall(findIfoFileForDictionary, data_dirs, dict_name)
			if ok and ifo_path then
				local ok2, word = pcall(randomWordFromIdx, ifo_path)
				if ok2 and word and word ~= "" then
					return { word = word }
				end
			end
		end
	end

	return nil
end

-- The word to review now, as { word = "..." }, or nil if there is none. The source
-- mode decides where it comes from: "saved" never falls back to a random word.
function WordReview:pickWordToReview(plugin)
	local mode = self:getReviewSourceMode()

	if mode ~= self.SOURCE_MODE_RANDOM then
		local row = self:pickSavedWord(plugin)
		if row then
			return row
		end
	end

	if mode == self.SOURCE_MODE_SAVED then
		return nil
	end

	return self:pickFallbackWord(plugin)
end

-------------------------------------------------------------------------------
-- Triggering the review popup on book open
-------------------------------------------------------------------------------

-- Called from main.lua's onReaderReady and onResume. Looks up the chosen
-- review word through the normal dictionary machinery and, on success,
-- shows it using the plugin's existing floating popup -- with the
-- breadcrumb replaced by a left-aligned "Word to review" title (see
-- main.lua:showReviewPopup).
--
-- `trigger` identifies which event asked for this: "open" (book just
-- opened) or "resume" (device just woke up). Each has its own independent
-- on/off setting, so the two can be enabled separately, together, or not at
-- all -- this is the single place that decides whether to actually proceed,
-- based on whichever one fired.
function WordReview:maybeShowReview(plugin, trigger)
	if trigger == "resume" then
		if not self:isEnabledOnResume() then
			return
		end
	else
		if not self:isEnabledOnOpen() then
			return
		end
	end

	-- A random word may turn out to have no entry. Then another one, but not for
	-- long: a look-up can take a second on a slow device.
	for _i = 1, 3 do
		local choice = self:pickWordToReview(plugin)
		if not choice then
			return
		end
		local entries = plugin:findEntries(choice.word)
		if not entries and choice.book then
			-- The reader has saved it, so it has its turn. Phrases and names rarely have an entry.
			local text = T(_("No definition found for \"%1\"."), choice.word)
			entries = { { word = choice.word, dict = "", definition = text, no_result = true } }
		end
		if entries then
			plugin:showReviewPopup(choice.word, entries)
			return
		end
	end
end

-- Identifies a word in the list while several are being selected.
local function rowId(row)
	return tostring(row.book) .. row.key
end

-------------------------------------------------------------------------------
-- "Word Review" list screen (Kindle Vocabulary Builder-style)
-------------------------------------------------------------------------------
--
-- Entry point, called from the "Manage saved words" menu item (see genMenu
-- above). Every word ever saved, across every book, as one flat, always-
-- freshly-reloaded-from-disk list -- same data and same actions as the
-- screen this replaces (view, delete one at a time, multi-select + bulk
-- delete, delete everything), just laid out and styled to match Kindle's
-- Vocabulary Builder: a plain title bar, a thin-bordered rectangle per word,
-- and one big "Flashcards" button pinned near the bottom that opens the new
-- flashcards screen (see showFlashcardsScreen) over whichever words are
-- currently in view (respecting the All/Learning/Mastered filter below).
--
-- All state (rows, filter, selection, page) is kept local to this call
-- rather than on self/WordReview, so the screen is always rebuilt fresh from
-- disk each time it's opened and never leaks stale state between visits.
function WordReview:showManageWordsScreen(plugin)
	local screen
	local rows = {}
	local selected = nil -- nil == not in select mode; table == select mode, set of row ids

	-- Whether a book is currently open at all -- when it isn't (opened from
	-- the docless mini-menu, see item 16/17), there is no "This Book" tab:
	-- only "All" and "Mastered" make sense.
	local current_book_file = plugin and plugin.ui and plugin.ui.document and plugin.ui.document.file
	local has_book = current_book_file ~= nil and current_book_file ~= ""

	-- Three tabs: "book" (this book's pending words), "all" (every book's
	-- pending words), "mastered" (every mastered word, from any book).
	local filter = has_book and "book" or "all" -- "book" | "all" | "mastered"

	local scroll_container -- the words, when there are too many for the screen

	local rebuild -- forward declaration

	local function sortAlpha(list)
		local keys = {}
		for _, row in ipairs(list) do
			keys[row] = TextUtil.sortKey(row.word)
		end
		table.sort(list, function(a, b)
			if keys[a] ~= keys[b] then
				return keys[a] < keys[b]
			end
			return (a.word or "") < (b.word or "")
		end)
		return list
	end

	-- This Book / All always show words alphabetically (A -> Z); Mastered
	-- keeps the original most-recently-saved-first order.
	local function filteredRows()
		local out = {}
		for _, row in ipairs(rows) do
			if filter == "mastered" then
				if row.mastered then table.insert(out, row) end
			elseif filter == "book" then
				if not row.mastered and row.is_this_book then
					table.insert(out, row)
				end
			else -- "all"
				if not row.mastered then table.insert(out, row) end
			end
		end
		if filter ~= "mastered" then
			sortAlpha(out)
		end
		return out
	end

	local function bookCount()
		local n = 0
		for _, row in ipairs(rows) do
			if not row.mastered and row.is_this_book then n = n + 1 end
		end
		return n
	end

	local function allPendingCount()
		local n = 0
		for _, row in ipairs(rows) do
			if not row.mastered then n = n + 1 end
		end
		return n
	end

	local function masteredCount()
		local n = 0
		for _, row in ipairs(rows) do
			if row.mastered then n = n + 1 end
		end
		return n
	end

	local function reloadRows()
		rows = WordStore.rows(plugin.ui)
		if selected then
			local still_present = {}
			for _, row in ipairs(rows) do
				local id = rowId(row)
				if selected[id] then
					still_present[id] = true
				end
			end
			selected = still_present
		end
	end

	local function exitSelectMode()
		selected = nil
	end

	local function enterSelectMode()
		selected = {}
	end

	local function showTab(name)
		if name ~= filter then
			filter = name
			scroll_container = nil -- begins at the top
		end
		rebuild()
	end

	local function confirmAndDelete(rows_to_delete, message, delete)
		UIManager:show(ConfirmBox:new({
			text = message,
			ok_text = _("Delete"),
			ok_callback = function()
				if not delete(rows_to_delete) then
					plugin:notify(_("The change could not be saved."))
				end
				exitSelectMode()
				reloadRows()
				rebuild()
			end,
		}))
	end

	-- Item 10: lets the Flashcards screen's "Words mastered" button jump
	-- straight back here on the Mastered tab.
	local function jumpToMastered()
		if selected then exitSelectMode() end
		reloadRows()
		showTab("mastered")
	end

	-- Tapping a single word (outside select mode) now reuses the exact same
	-- Flashcard-screen design (see showFlashcardsScreen) instead of the old
	-- text-heavy confirm dialog -- same card, same border, same spacing,
	-- with the date/time and "Remove this word..." copy simply gone (the
	-- Flashcards screen never had them), and a "Delete" action wired in via
	-- opts.on_delete so the word can still be removed from here.
	--
	-- `list` is the full set of words currently shown for the active tab
	-- (This Book / All / Mastered -- i.e. shown_rows at tap time) and
	-- `start_index` is the tapped word's own position within it, so the
	-- Flashcard screen opens with the WHOLE tab's collection loaded (not
	-- just the one tapped word) and can navigate -- circularly -- through
	-- every other word in that same tab via swipe.
	local function showRowActions(row, list, start_index)
		self:showFlashcardsScreen(plugin, list, function()
			reloadRows()
			rebuild()
		end, {
			start_index = start_index,
			on_delete = function(current_row)
				if not WordStore.remove({ current_row }) then
					plugin:notify(_("The change could not be saved."))
				end
			end,
			on_view_mastered = jumpToMastered,
		})
	end

	local function showSelectModeActions()
		local selected_rows = {}
		for _, row in ipairs(rows) do
			if selected[rowId(row)] then
				table.insert(selected_rows, row)
			end
		end
		local count = #selected_rows
		local actions_enabled = count > 0

		local dialog
		dialog = ButtonDialog:new({
			title = actions_enabled and T(_("%1 word(s) selected"), count) or _("No words selected"),
			title_align = "center",
			buttons = {
				{
					{
						text = _("Select all"),
						callback = function()
							UIManager:close(dialog)
							for _, row in ipairs(filteredRows()) do
								selected[rowId(row)] = true
							end
							rebuild()
						end,
					},
					{
						text = _("Deselect all"),
						enabled = actions_enabled,
						callback = function()
							UIManager:close(dialog)
							selected = {}
							rebuild()
						end,
					},
				},
				{
					{
						text = _("Delete selected"),
						enabled = actions_enabled,
						callback = function()
							UIManager:close(dialog)
							confirmAndDelete(selected_rows, T(_("Delete %1 selected word(s)?"), count), WordStore.remove)
						end,
					},
				},
				{
					{
						text = _("Exit select mode"),
						callback = function()
							UIManager:close(dialog)
							exitSelectMode()
							rebuild()
						end,
					},
				},
			},
		})
		UIManager:show(dialog)
	end

	local function showMainActions()
		local dialog
		dialog = ButtonDialog:new({
			title = _("Word Review"),
			title_align = "center",
			buttons = {
				{
					{
						text = _("Select multiple"),
						enabled = #rows > 0,
						callback = function()
							UIManager:close(dialog)
							enterSelectMode()
							rebuild()
						end,
					},
				},
				{
					{
						text = _("Delete all saved words"),
						enabled = #rows > 0,
						callback = function()
							UIManager:close(dialog)
							confirmAndDelete(rows, _("Delete ALL saved words, from every book?\nThis cannot be undone."), WordStore.removeAll)
						end,
					},
				},
			},
		})
		UIManager:show(dialog)
	end

	local function openFlashcards()
		local study_rows = filteredRows()
		if #study_rows == 0 then
			plugin:notify(_("No words to review."))
			return
		end
		self:showFlashcardsScreen(plugin, study_rows, function()
			reloadRows()
			rebuild()
		end, { on_view_mastered = jumpToMastered })
	end

	-- Item 14: each of This Book / All has its own Random button, picking
	-- only from that scope's pending (non-mastered) words -- never a
	-- separate "Random" tab.
	local function openRandomBook()
		local pool = {}
		for _, row in ipairs(rows) do
			if not row.mastered and row.is_this_book then
				table.insert(pool, row)
			end
		end
		if #pool == 0 then
			plugin:notify(_("No words to review."))
			return
		end
		local start_index = math.random(1, #pool)
		self:showFlashcardsScreen(plugin, pool, function()
			reloadRows()
			rebuild()
		end, { start_index = start_index, on_view_mastered = jumpToMastered })
	end

	local function openRandomAll()
		local pool = {}
		for _, row in ipairs(rows) do
			if not row.mastered then table.insert(pool, row) end
		end
		if #pool == 0 then
			plugin:notify(_("No words to review."))
			return
		end
		local start_index = math.random(1, #pool)
		self:showFlashcardsScreen(plugin, pool, function()
			reloadRows()
			rebuild()
		end, { start_index = start_index, on_view_mastered = jumpToMastered })
	end

	-- Builds the whole screen fresh from current (rows, filter, selected) --
	-- same rebuild-from-scratch convention already used by this plugin's
	-- other ad-hoc popups (see main.lua's showButtonSettingsMenu/rebuild),
	-- so every bit of state is always reflected immediately without any
	-- partial-widget bookkeeping.
	local function buildBody(panel)
		local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
		local content_w = screen_w - 2 * SIDE_MARGIN
		local shown_rows = filteredRows()
		local mastered_n = masteredCount()
		local book_n = bookCount()
		local all_n = allPendingCount()

		-- Title bar: hamburger (select/delete actions) -- "Word Review (N)" -- ✕.
		local menu_icon = textButton("≡", UI_FONT_SIZE + 2, true, nil, function()
			if selected then
				showSelectModeActions()
			else
				showMainActions()
			end
		end)
		local close_icon = textButton("✕", UI_FONT_SIZE + 2, false, nil, function()
			screen:onClose()
		end)
		local title_widget = TextWidget:new({
			text = T(_("Word Review (%1)"), #rows),
			face = Font:getFace("cfont", UI_FONT_SIZE),
			bold = true,
		})
		local top_bar = threeRow(menu_icon, title_widget, close_icon, content_w, TOP_BAR_HEIGHT)

		-- Sub-bar: This Book / All / Mastered -- three same-styled navigation
		-- tabs. "This Book" only exists while a book is actually open (see
		-- item 17); "Words" has been renamed to "This Book" since that's
		-- what it always meant.
		local tabs = {}
		if has_book then
			local book_tab = textButton(T(_("This Book (%1)"), book_n), UI_FONT_SIZE - 2,
				filter == "book", filter == "book" and COLOR_NAV_TEXT or COLOR_MUTED, function()
					if selected then return end
					showTab("book")
				end)
			table.insert(tabs, book_tab)
		end
		local all_tab = textButton(T(_("All (%1)"), all_n), UI_FONT_SIZE - 2,
			filter == "all", filter == "all" and COLOR_NAV_TEXT or COLOR_MUTED, function()
				if selected then return end
				showTab("all")
			end)
		table.insert(tabs, all_tab)
		local mastered_tab = textButton(T(_("Mastered (%1)"), mastered_n), UI_FONT_SIZE - 2,
			filter == "mastered", filter == "mastered" and COLOR_NAV_TEXT or COLOR_MUTED, function()
				if selected then return end
				showTab("mastered")
			end)
		table.insert(tabs, mastered_tab)
		local sub_bar = tabRow(tabs, content_w, SUBBAR_HEIGHT)

		-- Item 14: a small "Random" action, scoped to whichever tab is
		-- active -- This Book picks only from this book's pending words,
		-- All picks from the whole pending collection. Not shown on
		-- Mastered (there's nothing to "study" there). Always reserves the
		-- same row height either way, so the grid below never shifts.
		local random_action
		if filter == "book" then
			random_action = textButton(_("Random"), UI_FONT_SIZE - 2, false, COLOR_NAV_TEXT, openRandomBook)
		elseif filter == "all" then
			random_action = textButton(_("Random"), UI_FONT_SIZE - 2, false, COLOR_NAV_TEXT, openRandomAll)
		end
		local action_row = CenterContainer:new({
			dimen = Geom:new({ w = content_w, h = SUBBAR_HEIGHT }),
			random_action or HorizontalSpan:new({ width = 0 }),
		})

		-- Word grid: fixed GRID_COLS-wide columns of same-size horizontal
		-- rectangles (see buildWordRow), scrolling vertically instead of
		-- paging once there are more words than fit on screen. Filled
		-- strictly in row-major order -- left, then center, then right,
		-- then wrap to the next row -- by simply walking `shown_rows` in
		-- order and appending each box to the current row until it holds
		-- GRID_COLS boxes; it never starts a row from the middle column.
		local box_h = Font:getFace("cfont", UI_FONT_SIZE - 1).orig_size + Screen:scaleBySize(18)

		local reserved_h = SIDE_MARGIN -- top margin
			+ TOP_BAR_HEIGHT + SECTION_GAP
			+ SUBBAR_HEIGHT + SECTION_GAP
			+ SUBBAR_HEIGHT + SECTION_GAP
			+ HAIRLINE + SECTION_GAP
			+ BOTTOM_BUTTON_HEIGHT + SIDE_MARGIN
		local list_area_h = math.max(box_h, screen_h - reserved_h)

		-- More words than fit on the screen leave room for the scroll bar.
		local line_h = box_h + GRID_GAP
		local n_lines = math.ceil(#shown_rows / GRID_COLS)
		local is_scrollable = n_lines * line_h - GRID_GAP > list_area_h
		local grid_inner_w = content_w - (is_scrollable and ScrollableContainer:getScrollbarWidth() or 0)
		local box_w = math.floor((grid_inner_w - (GRID_COLS - 1) * GRID_GAP) / GRID_COLS)

		local grid_rows = {}
		if #shown_rows == 0 then
			local empty_label = TextWidget:new({
				text = #rows == 0 and _("No words saved yet") or _("No words in this view"),
				face = Font:getFace("cfont", UI_FONT_SIZE - 2),
				fgcolor = COLOR_MUTED,
			})
			table.insert(grid_rows, CenterContainer:new({
				dimen = Geom:new({ w = grid_inner_w, h = box_h }),
				empty_label,
			}))
		else
			local col = 0
			local current_row_children = {}
			for idx, row in ipairs(shown_rows) do
				local id = rowId(row)
				local is_dimmed = selected and selected[id] and true or false
				local box = buildWordRow(row, box_w, box_h, is_dimmed, function()
					if selected then
						if selected[id] then
							selected[id] = nil
						else
							selected[id] = true
						end
						rebuild()
					else
						showRowActions(row, shown_rows, idx)
					end
				end, function()
					if not selected then
						enterSelectMode()
					end
					selected[id] = true
					rebuild()
				end)
				table.insert(current_row_children, box)
				col = col + 1
				if col < GRID_COLS then
					table.insert(current_row_children, HorizontalSpan:new({ width = GRID_GAP }))
				end
				if col == GRID_COLS or idx == #shown_rows then
					if col < GRID_COLS then
						-- A PARTIAL final row (fewer than GRID_COLS words --
						-- e.g. just 1 or 2 total words) must never be
						-- centered: it always starts filling from the first
						-- (leftmost) column, exactly like a full row would,
						-- so empty space stands in for the missing boxes.
						table.insert(current_row_children, HorizontalSpan:new({
							width = (GRID_COLS - col) * (box_w + GRID_GAP) - GRID_GAP,
						}))
					end
					local row_group = HorizontalGroup:new(current_row_children)
					-- box_w is floor()'d (grid_inner_w isn't always
					-- evenly divisible by GRID_COLS), so a row of
					-- boxes can end up a pixel or two narrower than
					-- grid_inner_w. Centering it -- instead
					-- of leaving it flush against the left edge --
					-- splits that leftover evenly on both sides, so the
					-- middle column's box always sits exactly on the
					-- interface's true center rather than drifting
					-- left/right by however many pixels floor() dropped.
					table.insert(grid_rows, CenterContainer:new({
						dimen = Geom:new({ w = grid_inner_w, h = row_group:getSize().h }),
						row_group,
					}))
					if idx < #shown_rows or is_scrollable then
						table.insert(grid_rows, VerticalSpan:new({ width = GRID_GAP }))
					end
					current_row_children = {}
					col = 0
				end
			end
		end
		local grid_content = VerticalGroup:new(grid_rows)

		local list_widget
		if is_scrollable then
			-- Whole lines only, and the list stays where it was, unless the words
			-- that stood there are gone.
			local visible_h = math.max(1, math.floor(list_area_h / line_h)) * line_h
			local offset = scroll_container and scroll_container:getScrolledOffset().y or 0
			if offset > (n_lines - 1) * line_h then
				offset = n_lines * line_h - visible_h
			end
			scroll_container = ScrollableContainer:new({
				dimen = Geom:new({ w = content_w, h = visible_h }),
				show_parent = panel,
				grid_content,
			})
			panel.cropping_widget = scroll_container
			scroll_container:setScrolledOffset(Geom:new({ x = 0, y = offset }))
			scroll_container:initState()
			-- Swipes and page keys stop at these lines. Any earlier, and KOReader
			-- would move the list to one of them now.
			scroll_container.step_scroll_grid = {}
			for line = 1, n_lines do
				local bottom = line * line_h
				scroll_container.step_scroll_grid[line] = {
					top = bottom - line_h,
					bottom = bottom - 1,
					content_bottom = bottom - GRID_GAP - 1,
				}
			end
			list_widget = VerticalGroup:new({
				scroll_container,
				VerticalSpan:new({ width = list_area_h - visible_h }),
			})
		else
			scroll_container = nil
			-- Top-aligned: the grid sits right under the tabs and grows
			-- downward, with the leftover room (if any) pushed below it as
			-- plain empty space -- never vertically centered. The total
			-- height still equals list_area_h, so the Flashcards button
			-- below stays anchored to the bottom exactly as before.
			local filler_h = math.max(0, list_area_h - grid_content:getSize().h)
			list_widget = VerticalGroup:new({
				grid_content,
				VerticalSpan:new({ width = filler_h }),
			})
		end

		-- One big "Flashcards" button, nearly full width, pinned near the
		-- bottom of the screen (a flexible spacer above it soaks up whatever
		-- room the grid didn't use, so the button always sits at the bottom
		-- instead of right after a short grid).
		local flashcards_enabled = #shown_rows > 0
		local flashcards_label = TextWidget:new({
			text = _("Flashcards"),
			face = Font:getFace("cfont", UI_FONT_SIZE + 1),
			bold = true,
			fgcolor = flashcards_enabled and Blitbuffer.COLOR_BLACK or COLOR_MUTED,
		})
		local flashcards_inner = CenterContainer:new({
			dimen = Geom:new({ w = content_w - 2 * HAIRLINE, h = BOTTOM_BUTTON_HEIGHT - 2 * HAIRLINE }),
			flashcards_label,
		})
		local flashcards_frame = FrameContainer:new({
			background = Blitbuffer.COLOR_WHITE,
			bordersize = HAIRLINE,
			color = COLOR_LINE,
			radius = 0,
			padding = 0,
			flashcards_inner,
		})
		local flashcards_button = wrapTappable(flashcards_frame, flashcards_enabled and openFlashcards or nil)

		local used_h = SIDE_MARGIN
			+ TOP_BAR_HEIGHT + SECTION_GAP
			+ SUBBAR_HEIGHT + SECTION_GAP
			+ SUBBAR_HEIGHT + SECTION_GAP
			+ HAIRLINE + SECTION_GAP
			+ list_area_h
		local remaining = screen_h - used_h - BOTTOM_BUTTON_HEIGHT - SIDE_MARGIN
		local spacer_h = math.max(SECTION_GAP, remaining)

		local column = {
			VerticalSpan:new({ width = SIDE_MARGIN }),
			top_bar,
			VerticalSpan:new({ width = SECTION_GAP }),
			sub_bar,
			VerticalSpan:new({ width = SECTION_GAP }),
			action_row,
			VerticalSpan:new({ width = SECTION_GAP }),
			hairline(content_w),
			VerticalSpan:new({ width = SECTION_GAP }),
			list_widget,
			VerticalSpan:new({ width = spacer_h }),
			flashcards_button,
			VerticalSpan:new({ width = SIDE_MARGIN }),
		}

		local body = HorizontalGroup:new({
			HorizontalSpan:new({ width = SIDE_MARGIN }),
			VerticalGroup:new(column),
			HorizontalSpan:new({ width = SIDE_MARGIN }),
		})

		return body
	end

	rebuild = function()
		screen:update()
	end

	reloadRows()
	screen = FullScreenPanel:new({ build_body = buildBody })
	function screen:onClose()
		if selected then
			-- Inside multi-select mode, the ✕ and the Back key only deselect
			-- everything and return to the normal list.
			exitSelectMode()
			rebuild()
			return true
		end
		return FullScreenPanel.onClose(self)
	end
	UIManager:show(screen)
end

-------------------------------------------------------------------------------
-- Flashcards screen (Kindle Vocabulary Builder-style)
-------------------------------------------------------------------------------
--
-- Opened from the Word Review screen's "Flashcards" button, over whichever
-- rows are currently in view there (see openFlashcards above). One word per
-- card: the word itself, the context sentence captured when it was saved
-- (wordreview.lua's existing row.context -- reused here as-is, never
-- generated or altered), the book it came from, and a "Mark as Mastered"
-- toggle that flips the same row.mastered flag the list screen's checkmark
-- reads (see setWordMastered above). "See Definition" performs a real
-- dictionary lookup and shows it in the plugin's own existing floating
-- popup -- the exact same lookup/popup path WordReview:maybeShowReview
-- already uses for the automatic review card, just triggered by a tap here
-- instead of automatically on book open.
--
-- `rows` is a plain array (order = study order); `on_close` is called once,
-- when the user exits back to the list screen, so it can refresh row data
-- (mastered flags, counts) there. `opts` (optional) may contain:
--   start_index -- 1-based index into `rows` to open on (used by the
--                  "Random" tab to land straight on the chosen word)
--   on_delete    -- if set, a "Delete" action is shown on the card, calling
--                  on_delete(current_row) then closing the screen (used by
--                  the Word Review list's single-word tap -- see
--                  showRowActions above)
function WordReview:showFlashcardsScreen(plugin, rows, on_close, opts)
	if not rows or #rows == 0 then
		if plugin.notify then plugin:notify(_("No words to review.")) end
		return
	end
	opts = opts or {}

	local screen
	local index = 1
	if opts.start_index and opts.start_index >= 1 and opts.start_index <= #rows then
		index = opts.start_index
	end
	-- Whether the card is currently showing a real dictionary definition
	-- (via "See Definition") instead of the saved context paragraph -- see
	-- seeDefinition below. Freely toggles back and forth (Flashcard -> See
	-- Definition -> Back to Context -> See Definition -> ... as many times
	-- as the user likes) and always resets to the context view whenever the
	-- word changes, so a fresh word never opens on a stale definition.
	-- definition_entries is an array of { dict = <dictionary name>, text =
	-- <plain-text definition> }, one per installed dictionary that returned
	-- a result for the current word; dict_index selects which one is shown,
	-- switchable by tap or swipe -- see switchDict below -- the same way
	-- the plugin's own dictionary popup lets you flip between dictionaries.
	local definition_mode = false
	local definition_entries = nil
	local dict_index = 1
	local scroll_text = nil -- the text on the card, when there is not enough room for it

	-- Horizontal padding stays generous (this is what keeps the context/
	-- definition text away from the left/right border); top and bottom are
	-- their own, much smaller, values so the header row and the Mastered/
	-- Delete row sit right against the card's own top/bottom border instead
	-- of floating in extra whitespace -- these are now the ONLY top/bottom
	-- spacing (see the FrameContainer below, which no longer adds its own
	-- uniform padding on top of these).
	local CARD_PADDING = Screen:scaleBySize(18)
	local CARD_HEADER_TOP_PAD = Screen:scaleBySize(4)
	local CARD_BOTTOM_PAD = Screen:scaleBySize(4)
	-- No more side arrow buttons (navigation is swipe-only, see
	-- onCardSwipeLeft/onCardSwipeRight below) -- the space they used to
	-- occupy is reclaimed by the card itself. ARROW_RECLAIM_W is roughly
	-- half of the old 60px-wide arrow zone, added back on *each* side, so
	-- the card grows into about half of the space the arrows used to take
	-- up rather than swallowing all of it.
	local CARD_GAP = Screen:scaleBySize(10) -- now just the card's side margin from the screen edge
	local ARROW_RECLAIM_W = Screen:scaleBySize(30)

	local rebuild -- forward declaration

	local function masteredCount()
		return WordStore.countMastered()
	end

	local function exit()
		screen:onClose()
	end

	local function resetCardView()
		definition_mode = false
		definition_entries = nil
		dict_index = 1
		scroll_text = nil
	end

	local function goPrev()
		index = index > 1 and (index - 1) or #rows
		resetCardView()
		rebuild()
	end

	local function goNext()
		index = index < #rows and (index + 1) or 1
		resetCardView()
		rebuild()
	end

	local function toggleMastered()
		local row = rows[index]
		if not WordStore.setMastered(row, not row.mastered) then
			plugin:notify(_("The change could not be saved."))
		end
		rebuild()
	end

	local function confirmDelete()
		local row = rows[index]
		UIManager:show(ConfirmBox:new({
			text = T(_("Delete \"%1\" from your saved words?"), row.word),
			ok_text = _("Delete"),
			ok_callback = function()
				opts.on_delete(row)
				exit()
			end,
		}))
	end

	-- Flips between the context card and the definition card, any number of
	-- times, in either direction -- tapping "See Definition" does a real
	-- dictionary lookup (once per visit) the first time, then swaps this
	-- SAME card's body to show it; tapping "Back to Context" (same button,
	-- relabeled) just swaps the body back, no new lookup needed.
	local function seeDefinition()
		if definition_mode then
			resetCardView()
			rebuild()
			return
		end
		local row = rows[index]
		local entries = {}
		for _, entry in ipairs(plugin:findEntries(row.word, not row.is_this_book) or {}) do
			local text = entry.is_html and htmlToText(entry.definition) or entry.definition
			if text ~= "" then
				table.insert(entries, { dict = entry.dict or "", text = text })
			end
		end
		if #entries > 0 then
			definition_entries = entries
			dict_index = 1
			definition_mode = true
			scroll_text = nil
			rebuild()
		elseif plugin.notify then
			plugin:notify(T(_("No definition found for \"%1\"."), row.word))
		end
	end

	-- Cycles through definition_entries -- one per installed dictionary that
	-- had a result -- the same "flip to the next dictionary" gesture as the
	-- plugin's own dictionary popup (see the swipe wiring on body_widget in
	-- buildBody below).
	local function switchDict(delta)
		if not definition_entries or #definition_entries <= 1 then return end
		dict_index = ((dict_index - 1 + delta) % #definition_entries) + 1
		scroll_text = nil
		rebuild()
	end

	local function buildBody(panel)
		local row = rows[index]
		local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
		local content_w = screen_w - 2 * SIDE_MARGIN
		local CARD_WIDTH = math.min(
			math.floor(screen_w * 0.82) + 2 * ARROW_RECLAIM_W,
			screen_w - 2 * CARD_GAP
		)

		local exit_btn = textButton("‹  " .. _("Exit Flashcards"), UI_FONT_SIZE - 1, false, COLOR_NAV_TEXT, exit)
		local mastered_label = textButton(
			T(_("Words mastered: %1"), masteredCount()),
			UI_FONT_SIZE - 2, false, COLOR_NAV_TEXT,
			opts.on_view_mastered and function()
				screen:onClose()
				opts.on_view_mastered()
			end or nil
		)
		local top_bar = edgeRow(exit_btn, mastered_label, content_w, TOP_BAR_HEIGHT)

		local card_inner_w = CARD_WIDTH - 2 * CARD_PADDING - 2 * HAIRLINE

		local see_def_label = definition_mode and ("‹  " .. _("Context")) or _("See Definition")
		local see_def_btn = textButton(see_def_label, UI_FONT_SIZE - 3, false, nil, seeDefinition)

		-- Right side of the card header: the word's position in this study
		-- session while looking at the context, or -- while looking at a
		-- definition -- which installed dictionary (by index only, not by
		-- name, so this row never has to fight a long dictionary name for
		-- space on small screens) is currently shown, with small tap
		-- targets to flip between them when there's more than one (mirrors
		-- switchDict).
		local header_right
		if definition_mode and definition_entries then
			local dict_face = Font:getFace("cfont", UI_FONT_SIZE - 3)
			local counter_text = T(_("%1/%2"), dict_index, #definition_entries)
			if #definition_entries > 1 then
				local counter_widget = TextWidget:new({ text = counter_text, face = dict_face, fgcolor = COLOR_NAV_TEXT })
				local prev_dict_btn = textButton("‹", UI_FONT_SIZE - 2, true, COLOR_NAV_TEXT, function() switchDict(-1) end)
				local next_dict_btn = textButton("›", UI_FONT_SIZE - 2, true, COLOR_NAV_TEXT, function() switchDict(1) end)
				header_right = HorizontalGroup:new({
					prev_dict_btn,
					HorizontalSpan:new({ width = Screen:scaleBySize(6) }),
					counter_widget,
					HorizontalSpan:new({ width = Screen:scaleBySize(6) }),
					next_dict_btn,
				})
			else
				header_right = TextWidget:new({ text = counter_text, face = dict_face, fgcolor = COLOR_NAV_TEXT })
			end
		else
			header_right = TextWidget:new({
				text = T(_("%1/%2"), index, #rows),
				face = Font:getFace("cfont", UI_FONT_SIZE - 3),
				fgcolor = COLOR_NAV_TEXT,
			})
		end
		local card_header = edgeRow(see_def_btn, header_right, card_inner_w, Screen:scaleBySize(28))

		local word_row = buildHeadline(row.word, card_inner_w, math.floor(screen_h / 5), 34, 18)

		local mastered_text = row.mastered and ("↩ " .. _("Move to Review")) or _("Mark as Mastered")
		local mastered_btn = textButton(mastered_text, UI_FONT_SIZE - 2, row.mastered and true or false, COLOR_NAV_TEXT, toggleMastered)
		local delete_btn = opts.on_delete and textButton(_("Delete"), UI_FONT_SIZE - 2, false, nil, confirmDelete) or nil

		local bottom_row_inner
		if delete_btn then
			local side_by_side = HorizontalGroup:new({
				mastered_btn,
				HorizontalSpan:new({ width = Screen:scaleBySize(24) }),
				delete_btn,
			})
			-- Guard against horizontal overflow on narrow cards/long
			-- translated labels: if "Mark as Mastered" + "Delete" side by
			-- side would be wider than the card's own inner width, stack
			-- them instead -- this must never cause a horizontal scroll,
			-- under any circumstance.
			if side_by_side:getSize().w > card_inner_w then
				bottom_row_inner = VerticalGroup:new({
					CenterContainer:new({ dimen = Geom:new({ w = card_inner_w, h = mastered_btn:getSize().h }), mastered_btn }),
					VerticalSpan:new({ width = Screen:scaleBySize(6) }),
					CenterContainer:new({ dimen = Geom:new({ w = card_inner_w, h = delete_btn:getSize().h }), delete_btn }),
				})
			else
				bottom_row_inner = side_by_side
			end
		else
			bottom_row_inner = mastered_btn
		end
		local mastered_row = CenterContainer:new({
			dimen = Geom:new({ w = card_inner_w, h = bottom_row_inner:getSize().h }),
			bottom_row_inner,
		})

		-- The book/author line only makes sense next to the saved context,
		-- not next to a dictionary definition -- and definition_mode no
		-- longer shows any label in its place (no more redundant
		-- "Dictionary definition" caption), so the card body goes straight
		-- from the definition text to the Mastered/Delete row.
		local card_children = {
			card_header,
			VerticalSpan:new({ width = SECTION_GAP }),
			hairline(card_inner_w),
			VerticalSpan:new({ width = SECTION_GAP * 4 }),
			word_row,
			VerticalSpan:new({ width = SECTION_GAP * 4 }),
		}
		local body_position = #card_children + 1
		if not definition_mode then
			local book_label, authors = WordStore.titleOf(row)
			book_label = book_label or ""
			if authors and authors ~= "" then
				book_label = book_label .. " (" .. authors .. ")"
			end
			local book_widget = TextBoxWidget:new({
				text = book_label ~= "" and book_label or _("Unknown book"),
				face = Font:getFace("cfont", 14),
				width = card_inner_w,
				alignment = "center",
				fgcolor = COLOR_NAV_TEXT,
			})
			table.insert(card_children, VerticalSpan:new({ width = SECTION_GAP * 4 }))
			table.insert(card_children, book_widget)
		end
		table.insert(card_children, VerticalSpan:new({ width = SECTION_GAP * 3 }))
		table.insert(card_children, hairline(card_inner_w))
		table.insert(card_children, VerticalSpan:new({ width = SECTION_GAP }))
		table.insert(card_children, mastered_row)

		local card_body = VerticalGroup:new(card_children)

		-- The text gets the room that is left, or the last row of the card could
		-- be below the edge of the screen. If that is not enough, it scrolls.
		local top_used_h = SIDE_MARGIN + TOP_BAR_HEIGHT + SECTION_GAP + HAIRLINE
		local card_max_h = screen_h - top_used_h - SIDE_MARGIN
		local body_max_h = card_max_h - card_body:getSize().h
			- CARD_HEADER_TOP_PAD - CARD_BOTTOM_PAD - 2 * HAIRLINE - 2 * SECTION_GAP

		local function newText(class, text, alignment, height)
			return class:new({
				text = text,
				face = Font:getFace("cfont", 16),
				width = card_inner_w,
				height = height,
				height_adjust = true,
				alignment = alignment,
				auto_para_direction = true,
				scroll_by_pan = true,
				dialog = panel,
			})
		end

		-- The context paragraph, with the looked-up word itself in bold -- also
		-- doubles as the reference size for the definition, so a definition
		-- card stays practically the same size as its context card instead of
		-- stretching into a tall rectangle.
		local text = (row.context and row.context ~= "")
			and emphasize(row.context, row.context_word or row.word)
			or _("(no context saved for this word)")
		local alignment = "center"
		local body_widget = newText(TextBoxWidget, text, alignment, body_max_h)
		if definition_mode then
			body_max_h = math.min(body_max_h, math.max(body_widget:getSize().h, Screen:scaleBySize(90)) * 1.45)
			body_widget:free()
			text, alignment = definition_entries[dict_index].text, "left"
			body_widget = newText(TextBoxWidget, text, alignment, body_max_h)
		end
		if body_widget:getAllLineCount() > body_widget:getVisLineCount() then
			local visible_h = body_widget:getTextHeight()
			body_widget:free()
			body_widget = newText(ScrollTextWidget, text, alignment, visible_h)
			if scroll_text then
				-- It stays where it was, also when a rotation has given it other lines.
				local old, new = scroll_text.text_widget, body_widget.text_widget
				new.virtual_line_num = 1 + math.floor((old.virtual_line_num - 1) * new:getAllLineCount() / old:getAllLineCount())
				new:update()
				body_widget:resetScroll()
			end
			scroll_text = body_widget
		else
			scroll_text = nil
		end
		table.insert(card_body, body_position, body_widget)
		card_body:resetLayout()

		local card = FrameContainer:new({
			background = Blitbuffer.COLOR_WHITE,
			bordersize = HAIRLINE,
			color = COLOR_LINE,
			radius = 0,
			padding_left = CARD_PADDING,
			padding_right = CARD_PADDING,
			padding_top = CARD_HEADER_TOP_PAD,
			padding_bottom = CARD_BOTTOM_PAD,
			card_body,
		})

		-- One single swipe handler for the whole card -- never more than one
		-- gesture registration on the same area, which is what caused the
		-- crash after a few dictionary switches (see item 4): the old code
		-- wrapped the dictionary text AND the whole nav row separately,
		-- so a single swipe fired both switchDict and goNext/goPrev at
		-- once, corrupting dict_index/definition_entries against a word
		-- that had just changed out from under it.
		local function onCardSwipeLeft()
			if definition_mode and definition_entries and #definition_entries > 1 then
				switchDict(1)
			else
				goNext()
			end
		end
		local function onCardSwipeRight()
			if definition_mode and definition_entries and #definition_entries > 1 then
				switchDict(-1)
			else
				goPrev()
			end
		end
		card = wrapSwipeable(card, onCardSwipeLeft, onCardSwipeRight)

		-- No side arrow buttons any more -- navigation is swipe (or any
		-- other existing gesture) only, and the card itself now occupies
		-- the extra width those arrows used to take up (see CARD_WIDTH
		-- above).
		local nav_row = card

		local remaining_h = math.max(nav_row:getSize().h, card_max_h)
		local centered_nav_row = CenterContainer:new({
			dimen = Geom:new({ w = screen_w, h = remaining_h }),
			nav_row,
		})

		local body = VerticalGroup:new({
			VerticalSpan:new({ width = SIDE_MARGIN }),
			HorizontalGroup:new({
				HorizontalSpan:new({ width = SIDE_MARGIN }),
				top_bar,
				HorizontalSpan:new({ width = SIDE_MARGIN }),
			}),
			VerticalSpan:new({ width = SECTION_GAP }),
			hairline(screen_w),
			centered_nav_row,
		})

		return body
	end

	rebuild = function()
		screen:update()
	end

	screen = FullScreenPanel:new({ build_body = buildBody, close_callback = on_close })
	UIManager:show(screen)
end

return WordReview