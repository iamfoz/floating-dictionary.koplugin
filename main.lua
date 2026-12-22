local Device = require("device")
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Font = require("ui/font")
local FontList = require("fontlist")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local Size = require("ui/size")
local SpinWidget = require("ui/widget/spinwidget")
local Event = require("ui/event")
local util = require("util")
local T = require("ffi/util").template
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local Notification = require("ui/widget/notification")
-- The plugin's own modules. KOReader keeps the modules of all plugins in one
-- list, by name, and others have an "updater" or an "l10n" too: ours are loaded
-- without looking at theirs, and theirs are put back afterwards.
local L10n, TextUtil, CardHtml, Card, HighlightStyles, Updater, WordStore, WordReview, engine_mod
do
	local names = { "l10n", "textutil", "cardhtml", "card", "highlightstyles", "dictzip", "stardict", "engine", "updater", "wordstore", "wordreview" }
	local others = {}
	for _, name in ipairs(names) do
		others[name], package.loaded[name] = package.loaded[name], nil
	end
	L10n = require("l10n")
	TextUtil = require("textutil")
	-- The dictionary card and the small menu, and the page that shows an entry.
	CardHtml = require("cardhtml")
	Card = require("card")
	-- The extra highlight styles, their settings and their menu.
	HighlightStyles = require("highlightstyles")
	-- Checks GitHub Releases for a newer version and installs it.
	Updater = require("updater")
	-- The words saved for review, and the screens that show them.
	WordStore = require("wordstore")
	WordReview = require("wordreview")
	-- FastDict, the StarDict engine that answers lookups inside KOReader.
	engine_mod = require("engine")
	for _, name in ipairs(names) do
		package.loaded[name] = others[name]
	end
end
local _ = L10n.gettext
local Screen = Device.screen

-- Declared up-front (before FloatingDictAnim below) so that
-- FloatingDictAnim.isEnabled() closes over this actual local instead of
-- accidentally reading a global of the same name (which would always be
-- nil, making the animations toggle silently no-op).
local SETTING_ANIMATIONS_ENABLED = "floatingdictionary_animations_enabled"

-- Buttons registered by other plugins (e.g. X-Ray) via the modern
-- ReaderDictionary:addToDictButtons API, keyed by spec.id. Shared at
-- module level (not per FloatingDictionary instance) because the patch in
-- patchDictionary() below is only ever installed once per app run, same
-- reasoning as fastdict_shared further down this file. Read by
-- discoverExternalButtons(), written by the addToDictButtons patch.
local modern_plugin_buttons_shared = {}

-- =============================================================================
-- Embedded page-turn "wipe" animation (adapted from the standalone
-- `2-Page-turn-animation.lua` patch), self-contained so this plugin does not
-- depend on that patch being installed separately.
--
-- Only the minimum needed is monkey-patched onto Screen/UIManager, and only
-- once (idempotent guard below), so re-loading this plugin is safe. The
-- actual animation is only ever triggered when *this* plugin explicitly
-- arms it (via FloatingDictAnim.animateShow/animateClose helpers below),
-- so it never fires for unrelated page turns or other UI.
-- =============================================================================
local FloatingDictAnim = {}

if not UIManager._floatingdictionary_repaint_patched then
	UIManager._floatingdictionary_repaint_patched = true

	local userpatch = require("userpatch")
	local dbg = require("dbg")

	-- Framebuffer snapshot + explicit swipe-state setters, same as the patch.
	if not Screen.beforePaint then
		Screen.beforePaint = function(self)
			if not self.painting then
				self.painting = true
				if self.swipe_animations then
					if self.saved_bb then self.saved_bb:free() end
					self.saved_bb = self.bb:copy()
				end
			end
		end
	end

	if not Screen.afterPaint then
		Screen.afterPaint = function(self)
			self.painting = false
		end
	end

	if not Screen.setSwipeAnimations then
		Screen.setSwipeAnimations = function(self, enabled)
			self.swipe_animations = enabled
		end
	end

	if not Screen.setSwipeDirection then
		Screen.setSwipeDirection = function(self, direction)
			self.swipe_forward = direction
		end
	end

	local orig_repaint = UIManager._repaint
	local refresh_methods = userpatch.getUpValue(orig_repaint, "refresh_methods")
	local update_dither = userpatch.getUpValue(orig_repaint, "update_dither")

	local FLOATINGDICT_ANIM_STEPS = 10

	-- Only override _repaint when both upvalues it relies on were found in
	-- this KOReader build; otherwise skip the animation patch rather than
	-- break every screen refresh.
	if not (refresh_methods and update_dither) then
		logger.warn("FloatingDictionary: UIManager._repaint upvalues not found, swipe animation patch skipped")
	else
	UIManager._repaint = function(self)
		local dirty = false
		local dithered = false

		local start_idx = 1
		for i = #self._window_stack, 1, -1 do
			if self._window_stack[i].widget.covers_fullscreen then
				start_idx = i
				break
			end
		end

		for i = start_idx, #self._window_stack do
			local window = self._window_stack[i]
			local widget = window.widget
			if dirty or self._dirty[widget] then
				Screen:beforePaint()
				widget:paintTo(Screen.bb, window.x, window.y, self._dirty[widget])
				self._dirty[widget] = nil
				dirty = true
				if widget.dithered then
					dithered = true
				end
			end
		end

		for _, refreshfunc in ipairs(self._refresh_func_stack) do
			local refreshtype, region, dither = refreshfunc()
			dither = update_dither(dither, dithered)
			if refreshtype then
				self:_refresh(refreshtype, region, dither)
			end
		end
		self._refresh_func_stack = {}

		if dirty and not self._refresh_stack[1] then
			logger.dbg("no refresh got enqueued. Will do a partial full screen refresh, which might be inefficient")
			self:_refresh("partial")
		end

		-- === software swipe animation (armed only by FloatingDictAnim) ===
		local software_animate = false
		if Screen.swipe_animations then
			local is_mtk = Screen.device and Screen.device.isMTK and Screen.device:isMTK()
			if not is_mtk then
				software_animate = true
			end
		end

		if software_animate then
			Screen.swipe_animations = false
			local saved_bb = Screen.saved_bb
			Screen.saved_bb = nil
			if saved_bb then
				local new_bb = Screen.bb:copy()
				local steps = FLOATINGDICT_ANIM_STEPS
				local screen_w = Screen.bb:getWidth()
				local screen_h = Screen.bb:getHeight()
				local swipe_forward = Screen.swipe_forward
				local prev_dx = 0

				for i = 1, steps do
					local progress = i / steps
					local dx = math.floor(screen_w * progress)
					local strip_w = dx - prev_dx

					if swipe_forward then
						Screen.bb:blitFrom(saved_bb, 0, 0, 0, 0, screen_w - dx, screen_h)
						Screen.bb:blitFrom(new_bb, screen_w - dx, 0, screen_w - dx, 0, dx, screen_h)

						if i < steps then
							if strip_w > 0 then
								Screen:refreshUI(screen_w - dx, 0, strip_w, screen_h)
								self:yieldToEPDC(40000)
							end
						else
							Screen:refreshUI(0, 0, screen_w, screen_h)
						end
					else
						Screen.bb:blitFrom(new_bb, 0, 0, 0, 0, dx, screen_h)
						Screen.bb:blitFrom(saved_bb, dx, 0, dx, 0, screen_w - dx, screen_h)

						if i < steps then
							if strip_w > 0 then
								Screen:refreshUI(prev_dx, 0, strip_w, screen_h)
								self:yieldToEPDC(40000)
							end
						else
							Screen:refreshUI(0, 0, screen_w, screen_h)
						end
					end

					prev_dx = dx
				end

				local kept_refreshes = {}
				for _, refresh in ipairs(self._refresh_stack) do
					if refresh.mode == "full" then
						table.insert(kept_refreshes, refresh)
					end
				end
				self._refresh_stack = kept_refreshes

				new_bb:free()
				saved_bb:free()
			end
		end
		-- === end software swipe animation ===

		for _, refresh in ipairs(self._refresh_stack) do
			refresh.dither = update_dither(refresh.dither, dithered)
			if not Screen.hw_dithering then
				refresh.dither = nil
			end
			dbg:v("triggering refresh", refresh)
			refresh_methods[refresh.mode](Screen,
				refresh.region.x, refresh.region.y,
				refresh.region.w, refresh.region.h,
				refresh.dither)
		end

		if dirty then
			Screen:afterPaint()
		end

		self._refresh_stack = {}
		self.refresh_counted = false
	end
	end
end

-- Whether the user has animations enabled. Defaults to on (matches the
-- plugin's previous, always-on behaviour) so upgrading users see no change
-- until they explicitly opt out via the menu option.
function FloatingDictAnim.isEnabled()
	return G_reader_settings:nilOrTrue(SETTING_ANIMATIONS_ENABLED)
end

-- Arms the wipe animation (direction = true for left-to-right, false for
-- right-to-left) and shows the widget. Falls back to a plain UIManager:show
-- if the device can't do the software animation, or if animations have been
-- disabled by the user in the plugin settings.
function FloatingDictAnim.animateShow(widget, forward)
	if FloatingDictAnim.isEnabled()
		and Device.canDoSwipeAnimation and Device:canDoSwipeAnimation() and Screen.setSwipeAnimations then
		Screen:setSwipeDirection(forward)
		Screen:setSwipeAnimations(true)
	end
	UIManager:show(widget)
end

-- Arms the wipe animation and closes the widget. No-ops the animation (but
-- still closes the widget, instantly) when animations are disabled.
function FloatingDictAnim.animateClose(widget, forward)
	if FloatingDictAnim.isEnabled()
		and Device.canDoSwipeAnimation and Device:canDoSwipeAnimation() and Screen.setSwipeAnimations then
		Screen:setSwipeDirection(forward)
		Screen:setSwipeAnimations(true)
	end
	UIManager:close(widget)
end

-- Without the extra highlight styles, everything else still works.
do
	local ok, err = pcall(HighlightStyles.install)
	if not ok then
		logger.warn("FloatingDictionary: the extra highlight styles are not available:", err)
	end
end

local FloatingDictionary = WidgetContainer:extend({
	name = "floatingdictionary", -- installed copies refuse an update without this line
	-- Item 16: the plugin now also loads with no book open (e.g. from the
	-- file browser), so it can offer a small "Word Review" / "Manage saved
	-- words" menu there -- see addToMainMenu below, which shows a much
	-- simpler menu in that case, and init(), which skips all the
	-- reader-only patching when there's no document to patch against.
	is_doc_only = false,
})

-- UI constants ---------------------------------------------------------------

-- Default card height (fraction of screen height) and the selectable range
-- exposed in the KOReader settings menu. The actual value in effect is
-- read from SETTING_CARD_HEIGHT_RATIO via FloatingDictionary:getCardHeightRatio().
local PANEL_MAX_HEIGHT_RATIO = 0.38
local CARD_HEIGHT_RATIO_MIN = 0.20
local CARD_HEIGHT_RATIO_MAX = 0.70

-- Popup border thickness/darkness: user-configurable from the settings menu
-- (same SpinWidget dialog KOReader itself uses for things like "Gray
-- highlight opacity"), applied to the dictionary card. Thickness is in
-- pixels; darkness is 0.0 (white/invisible) - 1.0 (solid black), converted
-- to a grayscale color via Blitbuffer.Color8 wherever the border is drawn.
local SETTING_POPUP_BORDER_THICKNESS = "floatingdictionary_popup_border_thickness"
local SETTING_POPUP_BORDER_DARKNESS = "floatingdictionary_popup_border_darkness"
local POPUP_BORDER_THICKNESS_DEFAULT = Size.border.thin
local POPUP_BORDER_THICKNESS_MIN = 0
local POPUP_BORDER_THICKNESS_MAX = 10
local POPUP_BORDER_DARKNESS_DEFAULT = 1.0 -- matches the previous fixed Blitbuffer.COLOR_DARK_GRAY look
local POPUP_BORDER_DARKNESS_MIN = 0.0
local POPUP_BORDER_DARKNESS_MAX = 1.0
local POPUP_BORDER_DARKNESS_STEP = 0.1

-- Hard cap on how many cards a cascade session keeps stacked at once. Once a
-- new lookup would exceed this, the oldest (bottom of the stack) card is
-- dropped to make room, sliding the window forward -- this is what keeps an
-- overeager chain of cross-references ("word -> word -> word -> ...") from
-- growing without bound. The breadcrumb's leading "..." communicates that
-- older steps exist even when they're no longer literally in the stack.
local CASCADE_MAX_DEPTH = 4
local ICON_SEARCH = "appbar.search"

local SETTING_ENABLED = "floatingdictionary_enabled"
local SETTING_VISIBLE_ACTIONS = "floatingdictionary_visible_actions"
local SETTING_ACTIONS_ORDER = "floatingdictionary_actions_order"
local SETTING_SMALL_MENU_BUTTONS = "floatingdictionary_smallmenu_buttons"
-- Per-action custom footer button labels. Only actions that render as a
-- text-fallback button (see getActionIconSpec) are
-- affected; an empty/unset entry means "use the default initial letter".
local SETTING_ACTION_CUSTOM_LABELS = "floatingdictionary_action_custom_labels"
-- Per-action custom SVG icon, chosen from floatingdictionary-images/. When
-- set for an action, it takes priority over that action's custom text label
-- (see getActionIconSpec/getActionCustomIcon below); when the referenced
-- file is missing (e.g. deleted after being selected), the button falls
-- back to the text label, then to the default initial letter, exactly as
-- if no icon had ever been chosen.
local SETTING_ACTION_CUSTOM_ICONS = "floatingdictionary_action_custom_icons"
-- Name of the folder (inside the plugin's own directory) the user drops
-- their own .svg files into for use as button icons.
local CUSTOM_ICONS_DIR_NAME = "floatingdictionary-images"

-- Persisted, user-defined display order for *installed dictionaries*
-- (definitions, translations, synonyms, antonyms, etymology, conjugations,
-- pronunciation, usage examples, thesauri, or any other kind KOReader can
-- query). Stored as a plain array of dictionary display names (the same
-- strings KOReader reports in result.dict), most-preferred first. See
-- getDictionaryOrderSetting/moveDictionaryInOrder/genDictionaryOrderMenu and
-- buildPreviewResults below.
local SETTING_DICTIONARY_ORDER = "floatingdictionary_dictionary_order"
local SETTING_SHOW_EXTERNAL_BUTTONS = "floatingdictionary_show_external_buttons"
-- Smart Highlight: when enabled, a 2+ word selection is silently turned into
-- a plain KOReader highlight (no dictionary popup, no small menu,
-- no dialog of any kind) instead of going through this plugin's normal
-- phrase-selection flow. Off by default -- see patchHoldRelease and
-- createSmartHighlight below for where the decision is made and acted on.
local SETTING_SMART_HIGHLIGHT_ENABLED = "floatingdictionary_smart_highlight_enabled"
-- Small menu (the compact "Highlight / Add Note / Save
-- for review / ..." card shown next to a selection): its own on/off switch,
-- independent from "Enable Floating Dictionary" (isPreviewEnabled). Turning
-- the dictionary popup off no longer implicitly turns this off too, and vice
-- versa -- a user who only wants the small menu (e.g. to highlight/save
-- words) but not the floating dictionary card, or only wants the dictionary
-- card but not the small menu, can now have either independently. On by
-- default, matching existing behavior for users who never touch this
-- setting. See isSmallMenuEnabled/setSmallMenuEnabled below, and the guard
-- in the patched showDict where this is actually consulted.
local SETTING_SMALL_MENU_ENABLED = "floatingdictionary_small_menu_enabled"
-- Popup text size (an absolute point size from the fixed POPUP_FONT_SIZES
-- list), user-configurable from the settings menu with the same
-- SpinWidget-based picker "Popup border thickness" uses. Replaces the old
-- A+/A- footer buttons, which adjusted a delta off UI_FONT_SIZE instead.
local SETTING_POPUP_FONT_SIZE = "floatingdictionary_popup_font_size"
-- Card height as a fraction of the screen height, user-configurable from the
-- KOReader settings menu so small screens (e.g. 6") and large ones (10"+)
-- can each pick a card size that fits them well. Replaces the old fixed
-- PANEL_MAX_HEIGHT_RATIO constant, which is now only the default value.
local SETTING_CARD_HEIGHT_RATIO = "floatingdictionary_card_height_ratio"
-- Whether the dictionary popup hugs the selected word itself, or always
-- anchors flush to the top/bottom screen edge regardless of where the
-- selection is. The small "Highlight/Add Note" menu is NOT affected: it
-- always stays next to the selection. Both
-- modes still pick top vs. bottom automatically based on which half of the
-- screen the selection is in (see shouldAnchorTop) -- this setting only
-- controls how close to the selection the card lands within that chosen
-- side. "near_word" (default) is the newer hug-the-selection behavior;
-- "screen_edge" restores the older, simpler edge-anchored placement for
-- anyone who prefers a fixed, predictable spot over one that moves with
-- the selection. See getPopupPositionMode/setPopupPositionMode below and
-- the two positioning blocks that read them (both
-- in card.lua).
local SETTING_POPUP_POSITION_MODE = "floatingdictionary_popup_position_mode"
local POPUP_POSITION_NEAR_WORD = "near_word"
local POPUP_POSITION_SCREEN_EDGE = "screen_edge"
local VALID_POPUP_POSITION_MODES = {
	[POPUP_POSITION_NEAR_WORD] = true,
	[POPUP_POSITION_SCREEN_EDGE] = true,
}
-- Cascading lookups (tapping a cross-reference link inside a definition,
-- which KOReader re-routes through ReaderDictionary:showDict, same as any
-- other lookup) always stack on top of the previous lookup with a
-- breadcrumb trail; this is no longer a user-configurable option.
-- Name (not path) of a font face the user picked from the settings menu to
-- always use in the preview, overriding the book/global-CRE font detection
-- done in card.lua. nil/unset means "use the book's font" (default).
local SETTING_FONT_FAMILY = "floatingdictionary_font_family"
-- NOTE: The previous "Display mode" feature (Personal / Minimal / Full /
-- Language learner) has been removed entirely, along with its setting key,
-- its constants, its generator/menu entry, and every render-path check
-- that consulted it. Footer visibility is now driven solely by
-- isActionVisible()/isShowExternalButtonsEnabled().

-- FastDict: whether instant (in-process) lookups are enabled. When on, the
-- patched ReaderDictionary:rawSdcv (installed by patchFastDict below) tries
-- to answer exact-search lookups itself before sdcv is ever spawned; any
-- fuzzy search, special query syntax, unsupported dictionary, or engine
-- error transparently falls through to the original sdcv path, so enabling
-- this can only ever speed lookups up, never break them.
local SETTING_FASTDICT_ENABLED = "floatingdictionary_fastdict_enabled"

-- Popup text size: a fixed, user-chosen point size. Selectable from the settings menu (see
-- showPopupFontSizeDialog), same SpinWidget-based picker used for "Popup
-- border thickness", but stepping through this fixed list of predefined
-- sizes rather than a continuous range. Footer buttons keep scaling
-- proportionally to whatever size is chosen, same as before.
local POPUP_FONT_SIZES = { 12, 16, 20, 22, 24, 26, 28, 30, 34, 38, 44 }
local POPUP_FONT_SIZE_DEFAULT = Card.FONT_SIZE

local ACTION_HIGHLIGHT = "highlight"
local ACTION_SEARCH_BOOK = "search_book"
local ACTION_WIKIPEDIA = "wikipedia"
local ACTION_VOCABULARY = "vocabulary"
local ACTION_TRANSLATE = "translate"
local ACTION_NAV_PREV = "nav_prev"
local ACTION_NAV_NEXT = "nav_next"
local ACTION_EXTERNAL = "external_plugins"

-- Order here is also the default order buttons are drawn in the footer
-- (the user can reorder and hide them from the gear-icon settings popup).
-- "kind" marks the few entries that aren't plain toggleable dictionary
-- actions: the dictionary-navigation arrows and the external-plugins group
-- each need special handling when the footer is actually built.
-- ACTION_VOCABULARY now drives the unified "Save for review" button: saving
-- always records the word in this book's own Word Review list, and --
-- transparently, as part of that same save -- also mirrors it into the
-- Vocabulary Builder plugin whenever that plugin is installed (see
-- FloatingDictionary:addSelectionToWordReview below). There is deliberately
-- no separate "Add to vocabulary builder" button anymore: from the user's
-- perspective there is only one save action, and it always ends up in both
-- places at once instead of forcing a choice between them.
local ACTIONS = {
	{ id = ACTION_NAV_PREV, label = _("Previous result"), short_label = _("Prev"), kind = "nav_prev" },
	{ id = ACTION_HIGHLIGHT, label = _("Highlight"), short_label = _("Highlight") },
	{ id = ACTION_SEARCH_BOOK, label = _("Fulltext search"), short_label = _("Search") },
	{ id = ACTION_WIKIPEDIA, label = _("Wikipedia"), short_label = _("Wiki") },
	{ id = ACTION_VOCABULARY, label = _("Save for review"), short_label = _("Save") },
	{ id = ACTION_TRANSLATE, label = _("Translate"), short_label = _("Translate") },
	{ id = ACTION_EXTERNAL, label = _("Buttons from other plugins"), short_label = "+", kind = "external" },
	{ id = ACTION_NAV_NEXT, label = _("Next result"), short_label = _("Next"), kind = "nav_next" },
}

local ACTION_BY_ID = {}
for _, action in ipairs(ACTIONS) do
	ACTION_BY_ID[action.id] = action
end

-- Actions selectable for the small "Highlight / Add Note" style selection
-- menu (Card.SmallMenu). This is NOT a full duplicate of
-- ACTIONS/ACTION_BY_ID anymore: the small menu's candidate list
-- (getSmallMenuCandidateActions) is built from THREE sources --
--   1. The text buttons from ACTIONS (no `kind`), reusing the exact same
--      ids (ACTION_HIGHLIGHT, ACTION_WIKIPEDIA, ...) and the exact same
--      "Buttons shown in preview" visibility (isActionVisible) as the
--      footer, so there is only one place that decides whether e.g.
--      Translate is enabled at all -- not two drifting copies of it.
--   2. External buttons from other plugins ("Other plugins" /
--      getExternalActions), same "ext:" ids and same visibility rules as
--      the footer.
--   3. This SMALL_MENU_ACTIONS registry, which now only holds actions with
--      NO footer/preview equivalent: Add Note. This is the small menu's own
--      additional logic.
-- See runSmallMenuAction below for the matching dispatch of all three kinds.
local SMALL_MENU_ACTION_ADD_NOTE = "sm_add_note"
-- "label" is the descriptive text shown in the settings menu (where
-- there's room to be clear); "short_label" is what actually renders on
-- the small selection-menu button itself, kept deliberately short so it
-- never gets clipped even at a modest card width. Highlight/Wikipedia/
-- Translate/Search/Save-for-review are NOT listed here anymore -- they
-- come from ACTIONS via getSmallMenuCandidateActions instead, see the
-- comment above this registry.
local SMALL_MENU_ACTIONS = {
	{ id = SMALL_MENU_ACTION_ADD_NOTE, label = _("Add Note"), short_label = _("Note") },
}

local SMALL_MENU_ACTION_BY_ID = {}
for _, action in ipairs(SMALL_MENU_ACTIONS) do
	SMALL_MENU_ACTION_BY_ID[action.id] = action
end

-- The small menu can show at most 5 buttons at once; if the user enables
-- more than that in settings, they must also choose which 5 (and in what
-- order) actually show. Enforced strictly both in the settings menu (the
-- UI refuses to enable a 6th) and again when the Small Menu itself is
-- rendered (see showFloatingActionMenuForSelection).
local SMALL_MENU_MAX_BUTTONS = 5
-- Default ids reuse the real ACTIONS ids (ACTION_HIGHLIGHT, ACTION_VOCABULARY,
-- ...), exactly like every other small-menu candidate coming from ACTIONS --
-- see the comment above SMALL_MENU_ACTIONS.
local SMALL_MENU_DEFAULT_BUTTONS = {
	ACTION_HIGHLIGHT,
	SMALL_MENU_ACTION_ADD_NOTE,
	ACTION_VOCABULARY,
}

-- Text-fallback footer buttons (used when no icon file is available) show
-- only the capitalized first letter of the label by default, so they always
-- fit the narrow button width regardless of translation length (e.g.
-- "Highlight" -> "H") instead of being clipped mid-word. The user can
-- override this per-button with their own short text from "Buttons shown in
-- preview" -- see getActionButtonLabel/getActionIconSpec below; an empty or
-- reset field simply falls back to this same initial-letter behavior.
local PLUGIN_ICON_EXTENSIONS = { ".svg", ".png" }
local PLUGIN_ICON_CANDIDATES = {
	[ACTION_HIGHLIGHT] = { "highlight", "floatingdictionary.highlight" },
	[ACTION_WIKIPEDIA] = { "wikipedia", "floatingdictionary.wikipedia" },
	[ACTION_VOCABULARY] = { "vocabulary", "floatingdictionary.vocabulary" },
	[ACTION_TRANSLATE] = { "translate", "floatingdictionary.translate" },
}

-- Small helpers --------------------------------------------------------------

local function trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Kobo-style selection classification -----------------------------------
--
-- Kobo's own e-reader dictionary shows the definition popup directly when
-- the user selects a single word (or a hyphenated/compound word, still one
-- token), but falls back to a "Highlight / Add Note / Search" context menu
-- the moment the selection spans more than one word. This counts the
-- whitespace-separated tokens in the *raw selected text* (not the resolved
-- dictionary headword) to replicate that exact split: hyphenated compounds
-- like "well-known" stay a single token since they contain no whitespace.
--
-- Punctuation-only artifacts around a genuinely single selected word (a
-- trailing period from "end of sentence.", an opening quote, etc.) must not
-- accidentally count as a second "word", so tokens are stripped of leading/
-- trailing punctuation before being counted, and any token that ends up
-- empty after stripping is discarded rather than counted.
local function countSelectionWords(text)
	text = trim(text)
	if text == "" then
		return 0
	end

	local count = 0
	for token in text:gmatch("%S+") do
		local stripped = token:gsub("^[%p]+", ""):gsub("[%p]+$", "")
		if stripped ~= "" then
			count = count + 1
		end
	end

	return count
end

-- true when the given selection should be treated as a Kobo-style "phrase"
-- (2+ words) rather than a single dictionary-lookup word.
local function isPhraseSelection(text)
	return countSelectionWords(text) > 1
end

-- Decides whether a floating card anchored to the selection should float
-- near the top of the screen instead of the bottom. This matters when the
-- highlighted selection sits in the lower part of the screen: a
-- bottom-anchored card would land right on top of the very text the user
-- just selected. Used both by the dictionary definition popup and by
-- the small menu (the Highlight/Add Note card for a phrase selection),
-- which anchors to the *opposite* edge from whichever edge this returns for
-- the dictionary card, so the two never overlap.
--
-- Lives here, next to isPhraseSelection/countSelectionWords, rather than
-- near where it's actually consumed further down the file: it only depends
-- on Screen (already a module-level local at the very top of the file), and
-- showFloatingActionMenuForSelection -- defined well above showPreview --
-- already needs to call it. A Lua `local function` is only visible after its
-- own declaration, so it has to sit above every call site, not just above
-- the one (showPreview) it originally shipped next to.
local function shouldAnchorTop(boxes)
	if type(boxes) ~= "table" or #boxes == 0 then
		return false
	end

	local selection_bottom
	for _, box in ipairs(boxes) do
		if type(box) == "table" and box.y and box.h then
			local box_bottom = box.y + box.h
			if not selection_bottom or box_bottom > selection_bottom then
				selection_bottom = box_bottom
			end
		end
	end

	if not selection_bottom then
		return false
	end

	-- If the selection's lowest edge is already past the screen midpoint,
	-- a bottom-anchored card (which sits in that same lower half) would
	-- very likely cover it. Anchor to the top instead in that case.
	return selection_bottom > (Screen:getHeight() / 2)
end

local function fileExists(path)
	if not path or path == "" then
		return false
	end

	local file = io.open(path, "rb")
	if file then
		file:close()
		return true
	end

	return false
end

local function copyTable(value, seen)
	if type(value) ~= "table" then
		return value
	end

	seen = seen or {}
	if seen[value] then
		return seen[value]
	end

	local copy = {}
	seen[value] = copy

	for key, item in pairs(value) do
		copy[copyTable(key, seen)] = copyTable(item, seen)
	end

	return copy
end

-- Plugin lifecycle -----------------------------------------------------------

function FloatingDictionary:init()
	self.enabled = self:isPreviewEnabled()
	self.current_popup = nil -- kept for backwards compatibility; always mirrors the stack's top
	self.popup_stack = {} -- ordered list of currently shown preview cards, bottom to top
	self.original_showDict = nil
	self.patched_dictionary = nil
	self.opening_original_popup = false
	self.native_dict_popup_active = false
	self.native_dict_popup_count = 0
	self.selection_snapshot = nil
	self.plugin_icon_cache = {}
	self.close_review_popup = nil
	self._suspended = false
	self.pending_word_review_task = nil
	self.action_menu_popup = nil -- currently shown small menu (Highlight/Add Note card for a phrase selection), if any

	-- Cascade state: ordered list of frames { word, results, boxes, link,
	-- dict_close_callback } representing the trail of lookups in the current
	-- session, plus the dict_self/anchor decided by the *root* lookup (reused
	-- for every cascaded step so the card doesn't jump top/bottom mid-trail).
	self.cascade_history = {}
	self.cascade_anchor_top = false
	self.cascade_dict_self = nil
	self.pending_cascade_step = false -- set true right before triggering a lookup from a held/selected word inside a popup, so showPreview treats it as a cascade push instead of a fresh root lookup

	-- Word review: guards against onReaderReady firing more than once for
	-- the same book-open (KOReader can, in some flows, re-fire ready events,
	-- e.g. after certain settings changes). Only onReaderReady checks/sets
	-- this -- onResume deliberately ignores it, since the requested behavior
	-- there is "show the popup every single time the device wakes up",
	-- however many times that happens during one reading session.
	self.word_review_shown_for_this_book = false

	if self.ui and self.ui.menu then
		self.ui.menu:registerToMainMenu(self)
	end

	-- Everything below assumes a real reader session (self.ui.document,
	-- self.ui.dictionary, self.ui.highlight, ...); none of that exists when
	-- this plugin is loaded docless from the file browser (item 16), so it
	-- is skipped entirely in that case -- the docless menu built by
	-- addToMainMenu below only ever calls into WordReview, which already
	-- tolerates a nil/missing document.
	if self.ui and self.ui.document then
		self:patchDictionary()
		self:patchFastDict()
		HighlightStyles.attach(self.ui)
		self:patchHoldRelease()
	else
		-- The exporter may start after this plugin.
		UIManager:nextTick(HighlightStyles.fillExporterSettings, self.ui)
	end
end

-- Fired by KOReader when the settings of a book have been read, and before they
-- are written. (Both must return nothing: other plugins wait for them as well.)
function FloatingDictionary:onReadSettings(config)
	HighlightStyles.onReadSettings(self.ui, config)
	HighlightStyles.fillExporterSettings(self.ui)
end

function FloatingDictionary:onSaveSettings()
	HighlightStyles.onSaveSettings(self.ui)
end

-- Fired once by KOReader after a document has finished loading and the
-- reader UI is fully ready. This -- not onShowingReader or page-turn events
-- -- is the single correct hook for "just opened this book": it fires
-- exactly once per open (including re-opening a book that was just closed),
-- and never fires again on ordinary page turns or while reading, which is
-- exactly the behavior requested for the review popup.
function FloatingDictionary:onReaderReady()
	if self.word_review_shown_for_this_book then
		return
	end
	self.word_review_shown_for_this_book = true
	self:scheduleWordReview(false)
end

-- Fired by KOReader every time the device wakes up. Unlike onReaderReady this
-- is not limited to once per book: the review on waking is meant to come every
-- time.
function FloatingDictionary:onResume()
	self._suspended = false
	self:scheduleWordReview(true)
end

-- Fired when the sleep screen goes away. That is before Resume, unless
-- KOReader is set to leave it up until the user taps: then this is the moment
-- the reader comes back.
function FloatingDictionary:onOutOfScreenSaver()
	if not self._suspended then
		self:scheduleWordReview(true)
	end
end

-- Fired when the device goes to sleep. Nothing of ours may stay open: it would
-- still be there on waking, under whatever is shown next.
function FloatingDictionary:onSuspend()
	self._suspended = true
	local ok, err = pcall(self.closeEverything, self)
	if not ok then -- never get in the way of going to sleep
		logger.warn("FloatingDictionary: could not close on suspend:", err)
	end
end

-- Fired when KOReader closes the book or the file browser.
function FloatingDictionary:onCloseWidget()
	self:closeEverything()
end

-- Closes every window of ours, and forgets a review card that is still due.
function FloatingDictionary:closeEverything()
	if self.pending_word_review_task then
		UIManager:unschedule(self.pending_word_review_task)
		self.pending_word_review_task = nil
	end
	if self.close_review_popup then
		self.close_review_popup()
	end
	self:popCard()
end

-- True while the user is looking at the plain page: nothing is open over it and
-- no word is being selected.
function FloatingDictionary:isPageUndisturbed()
	if not self.ui.document or self.ui.highlight and self.ui.highlight.hold_pos then
		return false
	end
	local windows = UIManager._window_stack or {}
	for i = #windows, 1, -1 do
		local widget = windows[i].widget
		if not widget.toast and not widget.invisible then
			return widget == self.ui
		end
	end
	return false
end

-- Shows the review card as soon as the page is on the screen: at once after
-- opening a book, a second after waking up (KOReader is still closing the sleep
-- screen and repainting when Resume fires). If the user has already started
-- something else by then, the card is skipped rather than put in the way.
function FloatingDictionary:scheduleWordReview(is_resume)
	if self.pending_word_review_task then
		UIManager:unschedule(self.pending_word_review_task)
	end
	self.pending_word_review_task = function()
		self.pending_word_review_task = nil
		if self._suspended or not self:isPageUndisturbed() then
			return
		end
		local ok, err = pcall(function()
			WordReview:maybeShowReview(self, is_resume and "resume" or "open")
		end)
		if not ok then
			logger.warn("FloatingDictionary: word review failed:", err)
		end
	end
	UIManager:scheduleIn(is_resume and 1 or 0, self.pending_word_review_task)
end

function FloatingDictionary:addToMainMenu(menu_items)
	if not (self.ui and self.ui.document) then
		-- Docless (file browser) context: a much simpler menu than the full
		-- reader one below -- just the two entries requested, both opening
		-- the same Word Review screen (which, with no book open, only shows
		-- the All/Mastered tabs -- see WordReview:showManageWordsScreen).
		--
		-- text_func (not a static text string) so this label re-translates
		-- live on every menu open, the same way the sub_item_table_func
		-- submenus below already do -- addToMainMenu itself only runs once
		-- per reading session, so a plain `text = _(...)` would freeze on
		-- whatever language was active the first time the menu was built,
		-- even after switching languages from the settings menu.
		menu_items.floatingdictionary = {
			text_func = function() return _("Floating Dictionary") end,
			sorting_hint = "setting",
			sub_item_table = {
				{
					text_func = function() return _("Word Review") end,
					keep_menu_open = true,
					callback = function()
						WordReview:showManageWordsScreen(self)
					end,
				},
				{
					text_func = function() return _("Check for updates") end,
					keep_menu_open = true,
					separator = true,
					callback = function()
						Updater.checkForUpdates()
					end,
				},
				{
					text_func = function() return _("About") end,
					keep_menu_open = true,
					callback = function()
						self:showAbout()
					end,
				},
			},
		}
		return
	end

	-- Every label below uses text_func rather than a static text string for
	-- the same reason as the docless branch above: addToMainMenu builds
	-- this table once per session, so only text_func (re-evaluated live by
	-- the Menu widget on every open) keeps these labels in sync with the
	-- language the user currently has selected -- the same approach already
	-- used by each sub_item_table_func submenu's own dynamic entries (e.g.
	-- the "Language: %1" row in genAppearanceMenu).
	menu_items.floatingdictionary = {
		text_func = function() return _("Floating Dictionary") end,
		sorting_hint = "setting",
		sub_item_table = {
			{
				text_func = function() return _("Enable Floating Dictionary") end,
				checked_func = function()
					return self:isPreviewEnabled()
				end,
				callback = function()
					self:setPreviewEnabled(not self:isPreviewEnabled())
				end,
			},
			{
				text_func = function() return _("Check for updates") end,
				keep_menu_open = true,
				separator = true,
				callback = function()
					Updater.checkForUpdates()
				end,
			},
			{
				text_func = function() return _("Appearance") end,
				sub_item_table_func = function()
					return self:genAppearanceMenu()
				end,
			},
			{
				text_func = function() return _("Dictionary") end,
				sub_item_table_func = function()
					return self:genDictionaryMenu()
				end,
			},
			{
				text_func = function() return _("Context menu") end,
				sub_item_table_func = function()
					return self:genContextMenuSettingsMenu()
				end,
			},
			{
				text_func = function() return _("Word Review") end,
				separator = true,
				sub_item_table_func = function()
					return WordReview:genMenu(self)
				end,
			},
			{
				text_func = function() return _("About") end,
				keep_menu_open = true,
				callback = function()
					self:showAbout()
				end,
			},
		},
	}
end

-- "About": the author's page, and above their words "Version Major.Minor.Bugfix build <git short hash>" (without the
-- build when the plugin runs from a checkout, see _build.lua).
function FloatingDictionary:showAbout()
	local version, build, repo_url, next_version = Updater.getVersionInfo()
	local lines = { build and T(_("Version %1 build %2"), version, build) or T(_("Version %1"), version) }
	if next_version then
		table.insert(lines, T(_("Version %1 is installed and starts with KOReader's next restart."), next_version))
	end
	table.insert(lines, T(_("Updates are checked at: %1"), repo_url))
	-- Required here and not at the top: this file is close to LuaJIT's limit of 200 locals.
	require("floatingdictionary_about").show(table.concat(lines, "\n"))
end

-- Settings menu, reorganized into logical groups -------------------------
--
-- The flat list of settings this plugin has accumulated over time is
-- regrouped here into a handful of named submenus (Appearance, Dictionary,
-- Context menu, Word Review) so a user can find any one setting without
-- scanning through everything else -- no settings were added, removed, or
-- had their behavior changed; only where they live in the menu changed.
-- "Enable Floating Dictionary" and "Word Review" are left at the top level
-- (see addToMainMenu above): the former is the plugin's master on/off
-- switch and the latter is already its own self-contained group (see
-- WordReview:genMenu), so neither benefits from being nested one level
-- deeper.

-- Appearance: everything about how the popup/card itself looks -- preview
-- language, fonts, colors/borders, card size, popup style, the highlight
-- styles it absorbed from KOReader's own Highlights menu, and the card
-- transition animation toggle.
-- NOTE: The old "Display mode" entry (Personal / Minimal / Full / Language
-- learner) has been removed from this menu (and from the plugin entirely).
-- Popup style now governs Kindle layout (Dictionary-first tab row) and
-- visibility continues to be driven solely by "Buttons shown in preview".
function FloatingDictionary:genAppearanceMenu()
	return {
		{
			text_func = function()
				for _idx, lang in ipairs(L10n.AVAILABLE_LANGUAGES) do
					if lang.code == L10n.getLanguage() then
						return T(_("Language: %1"), lang.name)
					end
				end
				return _("Language")
			end,
			sub_item_table_func = function()
				return self:genLanguageMenu()
			end,
			separator = true,
		},
		{
			text_func = function()
				local override = self:getFontFamilyOverride()
				if override then
					return T(_("Preview font: %1"), override)
				end
				return _("Preview font")
			end,
			sub_item_table_func = function()
				return self:genFontFamilyMenu()
			end,
		},
		{
			text_func = function()
				for _idx, style in ipairs(Card.STYLES) do
					if style.id == self:getPopupStyle() then
						return T(_("Popup style: %1"), style.text)
					end
				end
				return _("Popup style")
			end,
			sub_item_table_func = function()
				return self:genPopupStyleMenu()
			end,
		},
		{
			text_func = function()
				local label = self:getPopupPositionMode() == POPUP_POSITION_SCREEN_EDGE
					and _("Screen edge") or _("Near word")
				return T(_("Popup position: %1"), label)
			end,
			sub_item_table = {
				{
					text = _("Near word (hug the selection)"),
					radio = true,
					checked_func = function()
						return self:getPopupPositionMode() == POPUP_POSITION_NEAR_WORD
					end,
					callback = function()
						self:setPopupPositionMode(POPUP_POSITION_NEAR_WORD)
					end,
				},
				{
					text = _("Screen edge (top/bottom, always)"),
					radio = true,
					checked_func = function()
						return self:getPopupPositionMode() == POPUP_POSITION_SCREEN_EDGE
					end,
					callback = function()
						self:setPopupPositionMode(POPUP_POSITION_SCREEN_EDGE)
					end,
				},
			},
			separator = true,
		},
		{
			text_func = function()
				local percent = math.floor(self:getCardHeightRatio() * 100 + 0.5)
				return T(_("Card height: %1 % of screen"), percent)
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self:showCardHeightDialog(touchmenu_instance)
			end,
		},
		{
			text_func = function()
				return T(_("Popup font size: %1"), self:getPopupFontSize())
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self:showPopupFontSizeDialog(touchmenu_instance)
			end,
		},
		{
			text_func = function()
				return T(_("Popup border thickness: %1"), self:getPopupBorderThickness())
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self:showPopupBorderThicknessDialog(touchmenu_instance)
			end,
		},
		{
			text_func = function()
				local percent = math.floor(self:getPopupBorderDarkness() * 100 + 0.5)
				return T(_("Popup border darkness: %1 %"), percent)
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self:showPopupBorderDarknessDialog(touchmenu_instance)
			end,
			separator = true,
		},
		{
			-- KOReader's own "Highlights" menu moves in here as well.
			text = _("Highlight styles"),
			sub_item_table_func = function()
				return HighlightStyles.genMenu(self.ui)
			end,
		},
		{
			text = _("Enable card transition animations"),
			checked_func = function()
				return self:areAnimationsEnabled()
			end,
			callback = function()
				self:setAnimationsEnabled(not self:areAnimationsEnabled())
			end,
		},
	}
end

-- Dictionary: the lookup engine itself -- which installed dictionaries are
-- consulted and in what order, plus the FastDict fast-lookup toggle.
function FloatingDictionary:genDictionaryMenu()
	return {
		{
			text = _("Dictionary order"),
			sub_item_table_func = function()
				return self:genDictionaryOrderMenu()
			end,
			separator = true,
		},
		{
			text_func = function()
				if self:isFastDictEnabled() then
					return _("Fast lookups (FastDict): on")
				end
				return _("Fast lookups (FastDict): off")
			end,
			sub_item_table_func = function()
				return self:genFastDictMenu()
			end,
		},
	}
end

-- Context menu: the small action menu shown on text selection -- which
-- buttons it offers, which of those show in the floating preview footer,
-- and whether other installed dictionary plugins may also add their own
-- buttons there.
function FloatingDictionary:genContextMenuSettingsMenu()
	return {
		{
			text = _("Buttons shown in preview"),
			sub_item_table_func = function()
				self._ext_actions = nil
				return self:genVisibleActionsMenu()
			end,
		},
		{
			text = _("Enable small menu"),
			checked_func = function()
				return self:isSmallMenuEnabled()
			end,
			callback = function()
				self:setSmallMenuEnabled(not self:isSmallMenuEnabled())
			end,
			help_text = _("Show the small Highlight / Add Note / Save for review menu next to a selection. This is independent from the floating dictionary card above: you can turn either one off on its own."),
		},
		{
			text = _("Small menu buttons"),
			sub_item_table_func = function()
				return self:genSmallMenuButtonsMenu()
			end,
			separator = true,
		},
		{
			text = _("Other plugins"),
			sub_item_table_func = function()
				self._ext_actions = nil
				return self:genOtherPluginsMenu()
			end,
			separator = true,
		},
		{
			text = _("Smart Highlight"),
			checked_func = function()
				return self:isSmartHighlightEnabled()
			end,
			callback = function()
				self:setSmartHighlightEnabled(not self:isSmartHighlightEnabled())
			end,
			help_text = _("Treat a 2+ word selection as a highlight instead of a dictionary lookup. The text is highlighted instantly with no popup, using your current highlight settings. Single words (including hyphenated ones like well-known) are unaffected. When this is off, multi-word selections follow KOReader's own \"long-press on text\" setting instead, exactly as if this plugin were not installed."),
		},
	}
end

function FloatingDictionary:areAnimationsEnabled()
	return G_reader_settings:nilOrTrue(SETTING_ANIMATIONS_ENABLED)
end

function FloatingDictionary:setAnimationsEnabled(enabled)
	G_reader_settings:saveSetting(SETTING_ANIMATIONS_ENABLED, enabled and true or false)
end

function FloatingDictionary:isPreviewEnabled()
	return G_reader_settings:nilOrTrue(SETTING_ENABLED)
end

function FloatingDictionary:setPreviewEnabled(enabled)
	self.enabled = enabled and true or false
	G_reader_settings:saveSetting(SETTING_ENABLED, self.enabled)
end

-- Popup text size, chosen from the fixed POPUP_FONT_SIZES list in the
-- settings menu. Persisted so it's remembered across lookups and app
-- restarts. Only affects the word/meta/definition text (rendered via CSS)
-- and the footer buttons, which scale proportionally to it.
function FloatingDictionary:getPopupFontSize()
	local saved = G_reader_settings:readSetting(SETTING_POPUP_FONT_SIZE)
	if type(saved) ~= "number" then
		return POPUP_FONT_SIZE_DEFAULT
	end
	for _, size in ipairs(POPUP_FONT_SIZES) do
		if size == saved then
			return saved
		end
	end
	return POPUP_FONT_SIZE_DEFAULT
end

function FloatingDictionary:setPopupFontSize(size)
	local valid = POPUP_FONT_SIZE_DEFAULT
	for _, candidate in ipairs(POPUP_FONT_SIZES) do
		if candidate == size then
			valid = size
			break
		end
	end
	G_reader_settings:saveSetting(SETTING_POPUP_FONT_SIZE, valid)
	return valid
end

-- Card height, as a fraction of the screen height. Persisted so it's
-- remembered across lookups and app restarts. Lets the user fit the card to
-- small screens (e.g. 6" readers) or large ones (10"+ tablets).
function FloatingDictionary:getCardHeightRatio()
	local saved = G_reader_settings:readSetting(SETTING_CARD_HEIGHT_RATIO)
	if type(saved) ~= "number" then
		return PANEL_MAX_HEIGHT_RATIO
	end
	return math.max(CARD_HEIGHT_RATIO_MIN, math.min(CARD_HEIGHT_RATIO_MAX, saved))
end

function FloatingDictionary:setCardHeightRatio(ratio)
	ratio = math.max(CARD_HEIGHT_RATIO_MIN, math.min(CARD_HEIGHT_RATIO_MAX, ratio or PANEL_MAX_HEIGHT_RATIO))
	G_reader_settings:saveSetting(SETTING_CARD_HEIGHT_RATIO, ratio)
	return ratio
end

-- Popup position mode ("near_word" or "screen_edge") -- see
-- SETTING_POPUP_POSITION_MODE above for what each means. Same
-- valid-value-guarding pattern as getSaveDestination: an unrecognized or
-- unset saved value falls back to the default rather than being trusted
-- as-is.
function FloatingDictionary:getPopupPositionMode()
	-- The Kindle popup style reproduces a full-width, screen-edge-docked
	-- panel (see the reference screenshot) rather than a card floating next
	-- to the selected word, so it always forces "screen_edge" regardless of
	-- the user's saved position-mode preference -- the same way it already
	-- forces its own square corners/typography independently of user
	-- settings. Switching back to Classic or Kobo restores whatever
	-- position mode was saved.
	if self:getPopupStyle() == Card.STYLE_KINDLE then
		return POPUP_POSITION_SCREEN_EDGE
	end
	local saved = G_reader_settings:readSetting(SETTING_POPUP_POSITION_MODE)
	if type(saved) == "string" and VALID_POPUP_POSITION_MODES[saved] then
		return saved
	end
	return POPUP_POSITION_NEAR_WORD
end

function FloatingDictionary:setPopupPositionMode(mode)
	if not VALID_POPUP_POSITION_MODES[mode] then
		mode = POPUP_POSITION_NEAR_WORD
	end
	G_reader_settings:saveSetting(SETTING_POPUP_POSITION_MODE, mode)
	return mode
end


-- they're remembered across lookups and app restarts. Applied to every
-- dictionary popup card (see getPopupBorderColor below for the darkness ->
-- color conversion).
function FloatingDictionary:getPopupBorderThickness()
	local saved = G_reader_settings:readSetting(SETTING_POPUP_BORDER_THICKNESS)
	if type(saved) ~= "number" then
		return POPUP_BORDER_THICKNESS_DEFAULT
	end
	return math.floor(math.max(POPUP_BORDER_THICKNESS_MIN, math.min(POPUP_BORDER_THICKNESS_MAX, saved)) + 0.5)
end

function FloatingDictionary:setPopupBorderThickness(thickness)
	thickness = math.floor(math.max(POPUP_BORDER_THICKNESS_MIN, math.min(POPUP_BORDER_THICKNESS_MAX, thickness or POPUP_BORDER_THICKNESS_DEFAULT)) + 0.5)
	G_reader_settings:saveSetting(SETTING_POPUP_BORDER_THICKNESS, thickness)
	return thickness
end

function FloatingDictionary:getPopupBorderDarkness()
	local saved = G_reader_settings:readSetting(SETTING_POPUP_BORDER_DARKNESS)
	if type(saved) ~= "number" then
		return POPUP_BORDER_DARKNESS_DEFAULT
	end
	return math.max(POPUP_BORDER_DARKNESS_MIN, math.min(POPUP_BORDER_DARKNESS_MAX, saved))
end

function FloatingDictionary:setPopupBorderDarkness(darkness)
	darkness = math.max(POPUP_BORDER_DARKNESS_MIN, math.min(POPUP_BORDER_DARKNESS_MAX, darkness or POPUP_BORDER_DARKNESS_DEFAULT))
	G_reader_settings:saveSetting(SETTING_POPUP_BORDER_DARKNESS, darkness)
	return darkness
end

-- Converts the persisted 0.0-1.0 darkness into the grayscale Blitbuffer
-- color used by the popup FrameContainers: 1.0 (fully dark) maps to black
-- (0), 0.0 (fully light) maps to white (255), matching how "Gray highlight
-- opacity" maps its own 0.0-1.0 setting to a paint intensity.
function FloatingDictionary:getPopupBorderColor()
	local darkness = self:getPopupBorderDarkness()
	local level = math.floor((1 - darkness) * 255 + 0.5)
	level = math.max(0, math.min(255, level))
	return Blitbuffer.Color8(level)
end

-- Language ------------------------------------------------------------------
-- Independent of KOReader's own system-language setting: this plugin reads
-- its own bundled .po files (see l10n.lua) and lets the user pick a UI
-- language for Floating Dictionary specifically. Selecting a language here
-- immediately closes and reopens the settings menu so every label already
-- on screen re-renders in the newly selected language right away.
function FloatingDictionary:genLanguageMenu()
	local items = {}
	for _idx, lang in ipairs(L10n.AVAILABLE_LANGUAGES) do
		table.insert(items, {
			text = lang.name,
			radio = true,
			checked_func = function()
				return L10n.getLanguage() == lang.code
			end,
			callback = function(touchmenu_instance)
				L10n.setLanguage(lang.code)
				HighlightStyles.refreshNames()
				if touchmenu_instance then
					touchmenu_instance:closeMenu()
				end
			end,
		})
	end
	return items
end

-- NOTE: getDisplayMode / setDisplayMode / genDisplayModeMenu have been
-- removed entirely along with the whole "Display mode" feature. Footer
-- visibility is now driven solely by isActionVisible()/isShowExternalButtonsEnabled().

-- Popup style -------------------------------------------------------------

function FloatingDictionary:getPopupStyle()
	local saved = G_reader_settings:readSetting("floatingdictionary_popup_style")
	for _idx, style in ipairs(Card.STYLES) do
		if style.id == saved then
			return saved
		end
	end
	return Card.STYLE_DEFAULT
end

function FloatingDictionary:setPopupStyle(style_id)
	local valid = false
	for _idx, style in ipairs(Card.STYLES) do
		if style.id == style_id then
			valid = true
			break
		end
	end
	if not valid then
		style_id = Card.STYLE_DEFAULT
	end
	G_reader_settings:saveSetting("floatingdictionary_popup_style", style_id)
end

-- Radio-button submenu listing the available popup presentation styles.
-- Selecting one immediately persists it and every render path re-reads
-- getPopupStyle() live (via buildPreviewPayload), so the effect is applied
-- on the very next popup shown -- no restart needed. Every current and
-- future popup feature keeps working identically under any style; only the
-- presentation (layout constants + header CSS) changes -- see the "Popup
-- style" block near the top of this file.
function FloatingDictionary:genPopupStyleMenu()
	local items = {}
	for _idx, style in ipairs(Card.STYLES) do
		table.insert(items, {
			text = style.text,
			radio = true,
			checked_func = function()
				return self:getPopupStyle() == style.id
			end,
			callback = function()
				self:setPopupStyle(style.id)
			end,
		})
	end
	return items
end

-- Preview font family override -------------------------------------------

-- Returns the font *name* the user picked from the settings menu, or nil if
-- they haven't picked one (in which case Card.getFontFamily() falls back to
-- the book's font, then the global CRE font, then our own default).
function FloatingDictionary:getFontFamilyOverride()
	local name = G_reader_settings:readSetting(SETTING_FONT_FAMILY)
	if name and name ~= "" then
		return name
	end
	return nil
end

function FloatingDictionary:setFontFamilyOverride(name)
	if name and name ~= "" then
		G_reader_settings:saveSetting(SETTING_FONT_FAMILY, name)
	else
		G_reader_settings:delSetting(SETTING_FONT_FAMILY)
	end
end

-- Builds the "Preview font" radio-button submenu, listing every font face
-- CRE knows about (same list ReaderFont's own font menu uses) plus a
-- "Use book font" entry at the top to go back to the automatic behaviour.
function FloatingDictionary:genFontFamilyMenu()
	local items = {}

	table.insert(items, {
		text = _("Use book font (default)"),
		radio = true,
		checked_func = function()
			return self:getFontFamilyOverride() == nil
		end,
		callback = function()
			self:setFontFamilyOverride(nil)
		end,
	})

	local ok, credoc = pcall(require, "document/credocument")
	if not ok or not credoc or not credoc.engineInit then
		return items
	end
	local ok2, cre = pcall(credoc.engineInit, credoc)
	if not ok2 or not cre or not cre.getFontFaces then
		return items
	end

	local ok3, fonts = pcall(cre.getFontFaces)
	if not ok3 or not fonts then
		return items
	end
	table.sort(fonts, function(a, b)
		return a:lower() < b:lower()
	end)

	for _, font_name in ipairs(fonts) do
		local font_filename, font_faceindex = cre.getFontFaceFilenameAndFaceIndex(font_name)
		if not font_filename then
			font_filename, font_faceindex = cre.getFontFaceFilenameAndFaceIndex(font_name, nil, true)
		end

		table.insert(items, {
			text_func = function()
				local text = font_name
				if font_filename and font_faceindex and FontList and FontList.getLocalizedFontName then
					local ok4, localized = pcall(FontList.getLocalizedFontName, FontList, font_filename, font_faceindex)
					if ok4 and localized then
						text = localized
					end
				end
				return text
			end,
			radio = true,
			checked_func = function()
				return self:getFontFamilyOverride() == font_name
			end,
			callback = function()
				self:setFontFamilyOverride(font_name)
			end,
		})
	end

	items.max_per_page = 8
	return items
end

-- Card height dialog -------------------------------------------------------
-- Small numeric input box (the same kind of widget KOReader itself uses for
-- things like font size or margins) where the user types any percentage of
-- the screen height they want the card to use, instead of picking from a
-- fixed list of presets. Lets the user fit the card to small screens (e.g.
-- 6" readers) or large ones (10"+ tablets) with a value of their choosing.
function FloatingDictionary:showCardHeightDialog(touchmenu_instance)
	local min_percent = math.floor(CARD_HEIGHT_RATIO_MIN * 100 + 0.5)
	local max_percent = math.floor(CARD_HEIGHT_RATIO_MAX * 100 + 0.5)
	local current_percent = math.floor(self:getCardHeightRatio() * 100 + 0.5)

	-- "dialog" is declared as its own local first, then assigned to the
	-- InputDialog instance. The button callbacks below reference "dialog"
	-- to close it -- they must close over *this* local, not over a global.
	-- Writing `local dialog = InputDialog:new{ ... uses dialog ... }` as a
	-- single statement is the classic bug here: the right-hand side is
	-- evaluated before the new local "dialog" comes into scope, so the
	-- callbacks would instead capture an unrelated (nil) global. The dialog
	-- would still open normally, but pressing any button would then call
	-- UIManager:close(nil), which errors inside the UI event loop and
	-- crashes KOReader back to the firmware -- exactly the symptom this is
	-- fixing.
	local dialog
	dialog = InputDialog:new{
		title = _("Card height"),
		description = T(
			_("Percentage of the screen height used by the dictionary card (%1-%2)."),
			min_percent, max_percent
		),
		input = tostring(current_percent),
		input_type = "number",
		input_hint = T(_("%1 - %2"), min_percent, max_percent),
		buttons = {
			{
				{
					text = _("Cancel"),
					id = "close",
					callback = function()
						UIManager:close(dialog)
					end,
				},
				{
					text = _("Save"),
					is_enter_default = true,
					callback = function()
						local input_text = dialog:getInputText()
						local value = input_text and tonumber(input_text)
						if not value then
							UIManager:show(Notification:new{
								text = _("Please enter a valid number."),
							})
							return
						end
						local clamped_percent = math.max(min_percent, math.min(max_percent, value))
						self:setCardHeightRatio(clamped_percent / 100)
						UIManager:close(dialog)
						if touchmenu_instance then
							touchmenu_instance:updateItems()
						end
					end,
				},
			},
		},
	}
	UIManager:show(dialog)
	dialog:onShowKeyboard()
end

-- Popup font size dialog ------------------------------------------------------
-- Same SpinWidget-based picker (increment/decrement + confirm) used below for
-- "Popup border thickness", for visual/interaction consistency. Uses
-- SpinWidget's value_table/value_index mode (the same mechanism KOReader's
-- own menus use for picking among a fixed list of values) so only the sizes
-- in POPUP_FONT_SIZES are ever selectable, instead of a continuous range.
-- Applied to every dictionary popup (read fresh each time a popup is built
-- via getPopupFontSize, so the new value takes effect immediately on the
-- very next popup shown -- no restart needed) and persisted so it's
-- remembered across app restarts.
function FloatingDictionary:showPopupFontSizeDialog(touchmenu_instance)
	local current_size = self:getPopupFontSize()
	local current_index = 1
	for i, size in ipairs(POPUP_FONT_SIZES) do
		if size == current_size then
			current_index = i
			break
		end
	end

	UIManager:show(SpinWidget:new{
		title_text = _("Popup font size"),
		info_text = _("Font size for the word/definition text in every dictionary popup."),
		value_table = POPUP_FONT_SIZES,
		value_index = current_index,
		value_step = 1,
		value_hold_step = 2,
		ok_text = _("Set"),
		callback = function(spin)
			self:setPopupFontSize(spin.value)
			if touchmenu_instance then
				touchmenu_instance:updateItems()
			end
		end,
	})
end

-- Popup border dialogs -------------------------------------------------------
-- Same SpinWidget-based picker (increment/decrement + confirm) KOReader's
-- own "Gray highlight opacity" setting uses, reused here for consistency
-- with the rest of the KOReader UI. Applies to every dictionary popup card
-- (see getPopupBorderColor/getPopupBorderThickness, read fresh each time a
-- popup is built, so the new value takes effect immediately on the very
-- next popup shown -- no restart needed).
function FloatingDictionary:showPopupBorderThicknessDialog(touchmenu_instance)
	UIManager:show(SpinWidget:new{
		title_text = _("Popup border thickness"),
		info_text = T(
			_("Border thickness, in pixels, for every dictionary popup (%1-%2)."),
			POPUP_BORDER_THICKNESS_MIN, POPUP_BORDER_THICKNESS_MAX
		),
		value = self:getPopupBorderThickness(),
		value_min = POPUP_BORDER_THICKNESS_MIN,
		value_max = POPUP_BORDER_THICKNESS_MAX,
		value_step = 1,
		value_hold_step = 2,
		ok_text = _("Set"),
		callback = function(spin)
			self:setPopupBorderThickness(spin.value)
			if touchmenu_instance then
				touchmenu_instance:updateItems()
			end
		end,
	})
end

function FloatingDictionary:showPopupBorderDarknessDialog(touchmenu_instance)
	UIManager:show(SpinWidget:new{
		title_text = _("Popup border darkness"),
		info_text = _("Border darkness for every dictionary popup, from 0 (white/invisible) to 1 (solid black)."),
		value = self:getPopupBorderDarkness(),
		value_min = POPUP_BORDER_DARKNESS_MIN,
		value_max = POPUP_BORDER_DARKNESS_MAX,
		value_step = POPUP_BORDER_DARKNESS_STEP,
		value_hold_step = POPUP_BORDER_DARKNESS_STEP * 2,
		precision = "%.1f",
		ok_text = _("Set"),
		callback = function(spin)
			self:setPopupBorderDarkness(spin.value)
			if touchmenu_instance then
				touchmenu_instance:updateItems()
			end
		end,
	})
end

function FloatingDictionary:getVisibleActionsSetting()
	local saved = G_reader_settings:readSetting(SETTING_VISIBLE_ACTIONS)
	if type(saved) ~= "table" then
		saved = {}
	end
	return saved
end

function FloatingDictionary:isActionVisible(action_id)
	if action_id == ACTION_EXTERNAL then
		return self:isShowExternalButtonsEnabled()
	end
	if type(action_id) == "string" and action_id:sub(1, 4) == "ext:" then
		return self:isExternalButtonVisible(action_id:sub(5))
	end
	local saved = self:getVisibleActionsSetting()
	if saved[action_id] == nil then
		return true -- shown by default
	end
	return saved[action_id] and true or false
end

function FloatingDictionary:setActionVisible(action_id, visible)
	if action_id == ACTION_EXTERNAL then
		self:setShowExternalButtonsEnabled(visible)
		return
	end
	if type(action_id) == "string" and action_id:sub(1, 4) == "ext:" then
		return self:setExternalButtonVisible(action_id:sub(5), visible)
	end
	local saved = self:getVisibleActionsSetting()
	saved[action_id] = visible and true or false
	G_reader_settings:saveSetting(SETTING_VISIBLE_ACTIONS, saved)
end

-- Buttons registered by other plugins, exposed as dynamic footer actions so
-- they get the same order / show-hide / custom text / custom icon controls
-- as the built-in buttons. Discovered without a lookup context (no word), so
-- labels come from the spec's own text/text_func. Cached per instance; the
-- settings menus clear the cache when they open so newly installed plugins
-- are picked up.
function FloatingDictionary:getExternalActions()
	if self._ext_actions then
		return self._ext_actions
	end

	local list, by_id = {}, {}
	local ok, specs = pcall(function()
		return self:discoverExternalButtons(nil, nil, nil, 1, nil, nil, nil, true)
	end)
	if ok and type(specs) == "table" then
		for _, spec in ipairs(specs) do
			local key = self:getExternalButtonKey(spec)
			if key and not by_id["ext:" .. key] then
				local label = tostring(spec.menu_text or spec.text or key)
				local action = {
					id = "ext:" .. key,
					label = label,
					short_label = label,
					kind = "external_button",
					ext_key = key,
				}
				by_id[action.id] = action
				table.insert(list, action)
			end
		end
	end

	self._ext_actions_by_id = by_id
	-- Don't cache an empty result: plugins may still be registering.
	if #list > 0 then
		self._ext_actions = list
	end
	return list
end

-- Button Text for the small menu ONLY. Deliberately its own setting, separate
-- from the "Buttons shown in preview" custom labels, so renaming a button in
-- one place never changes the other.
function FloatingDictionary:getSmallMenuCustomLabel(action_id)
	local saved = G_reader_settings:readSetting("floatingdictionary_small_menu_custom_labels")
	local label = type(saved) == "table" and saved[action_id] or nil
	if type(label) ~= "string" then
		return nil
	end
	label = trim(label)
	if label == "" then
		return nil
	end
	return label
end

function FloatingDictionary:setSmallMenuCustomLabel(action_id, new_label)
	local saved = G_reader_settings:readSetting("floatingdictionary_small_menu_custom_labels")
	if type(saved) ~= "table" then
		saved = {}
	end
	local trimmed = trim(new_label)
	if trimmed == "" then
		saved[action_id] = nil
	else
		saved[action_id] = trimmed
	end
	G_reader_settings:saveSetting("floatingdictionary_small_menu_custom_labels", saved)
end

function FloatingDictionary:getActionById(action_id)
	local action = ACTION_BY_ID[action_id]
	if action then
		return action
	end
	if type(action_id) == "string" and action_id:sub(1, 4) == "ext:" then
		self:getExternalActions()
		return self._ext_actions_by_id and self._ext_actions_by_id[action_id] or nil
	end
	-- Small selection-menu actions (ids "sm_*") live in their own registry
	-- (SMALL_MENU_ACTION_BY_ID), separate from the footer's ACTION_BY_ID --
	-- see the comment above SMALL_MENU_ACTIONS. Without this branch, every
	-- caller that resolves a small-menu id through this same function
	-- (showFloatingActionMenuForSelection, genSmallMenuButtonsMenu, ...)
	-- always got nil back for "sm_*" ids, which made
	-- showFloatingActionMenuForSelection build zero actions and refuse to
	-- show the small menu at all, regardless of the user's settings.
	local small_menu_action = SMALL_MENU_ACTION_BY_ID[action_id]
	if small_menu_action then
		return small_menu_action
	end
	return nil
end

-- Persisted footer button order. Falls back to the default ACTIONS order,
-- and stays in sync with ACTIONS even if it changes between versions: any
-- id missing from the saved order is appended, and any id no longer in
-- ACTIONS (e.g. a removed action) is dropped.
function FloatingDictionary:getActionOrderSetting()
	local saved = G_reader_settings:readSetting(SETTING_ACTIONS_ORDER)
	if type(saved) ~= "table" then
		saved = {}
	end

	-- Buttons registered by other plugins are dynamic actions (id "ext:<key>")
	-- ordered together with the built-in ones. ACTION_EXTERNAL is only a
	-- position anchor now: where it sat (default: just before "Next result",
	-- or wherever an older saved order had it) is where newly discovered
	-- external buttons are inserted the first time.
	self:getExternalActions()
	local ext_by_id = self._ext_actions_by_id or {}

	local seen = {}
	local order = {}
	local ext_insert_pos
	for _, action_id in ipairs(saved) do
		if action_id == ACTION_EXTERNAL then
			ext_insert_pos = ext_insert_pos or (#order + 1)
		elseif (ACTION_BY_ID[action_id] or ext_by_id[action_id]) and not seen[action_id] then
			seen[action_id] = true
			table.insert(order, action_id)
		end
	end

	for _, action in ipairs(ACTIONS) do
		if action.id ~= ACTION_EXTERNAL and not seen[action.id] then
			seen[action.id] = true
			table.insert(order, action.id)
		end
	end

	local pos = ext_insert_pos
	if not pos then
		pos = #order + 1
		for i, id in ipairs(order) do
			if id == ACTION_NAV_NEXT then
				pos = i
				break
			end
		end
	end
	for _, action in ipairs(self._ext_actions or {}) do
		if not seen[action.id] then
			seen[action.id] = true
			table.insert(order, pos, action.id)
			pos = pos + 1
		end
	end

	return order
end

function FloatingDictionary:setActionOrderSetting(order)
	G_reader_settings:saveSetting(SETTING_ACTIONS_ORDER, order)
end

-- ACTIONS reordered per the persisted user order (all actions, regardless
-- of visibility; getVisibleActions filters that afterwards).
function FloatingDictionary:getOrderedActions()
	local order = self:getActionOrderSetting()
	local ordered = {}
	for _, action_id in ipairs(order) do
		local action = self:getActionById(action_id)
		if action then
			table.insert(ordered, action)
		end
	end
	return ordered
end

-- Swaps action_id with its neighbor in the given direction (-1 = up/earlier,
-- 1 = down/later) and persists the new order. No-op at either end of the list.
--
-- only_ids (optional set of action ids): when given, the button hops over the
-- nearest neighbor *that is in the set*, skipping entries the calling menu
-- doesn't list (e.g. other-plugin buttons in "Buttons shown in preview"), so
-- a tap always produces a visible change there. Without it, behaves exactly
-- as before (plain swap with the immediate neighbor).
function FloatingDictionary:moveAction(action_id, direction, only_ids)
	local order = self:getActionOrderSetting()

	local current_pos
	for pos, id in ipairs(order) do
		if id == action_id then
			current_pos = pos
			break
		end
	end
	if not current_pos then
		return
	end

	local target_pos = current_pos + direction
	if only_ids then
		while target_pos >= 1 and target_pos <= #order and not only_ids[order[target_pos]] do
			target_pos = target_pos + direction
		end
	end
	if target_pos < 1 or target_pos > #order then
		return
	end

	if only_ids and math.abs(target_pos - current_pos) > 1 then
		-- Hop over unlisted entries without disturbing their own order.
		table.remove(order, current_pos)
		table.insert(order, target_pos, action_id)
	else
		order[current_pos], order[target_pos] = order[target_pos], order[current_pos]
	end
	self:setActionOrderSetting(order)
end

-- Small selection menu buttons ------------------------------------------------
-- Which SMALL_MENU_ACTIONS entries the small "Highlight / Add Note" style
-- menu shows, and in what order -- capped at SMALL_MENU_MAX_BUTTONS (5).
-- Falls back to SMALL_MENU_DEFAULT_BUTTONS the first time (nothing saved yet)
-- and, same as getActionOrderSetting above, silently drops any id no longer
-- recognised and any id beyond the cap, so a saved setting can never produce
-- more buttons than the menu is allowed to show.
function FloatingDictionary:getSmallMenuButtonIds()
	local saved = G_reader_settings:readSetting(SETTING_SMALL_MENU_BUTTONS)
	local order = {}
	local seen = {}
	if type(saved) == "table" then
		for _, id in ipairs(saved) do
			if self:getActionById(id) and not seen[id] and #order < SMALL_MENU_MAX_BUTTONS then
				seen[id] = true
				table.insert(order, id)
			end
		end
	end

	if #order == 0 then
		for _, id in ipairs(SMALL_MENU_DEFAULT_BUTTONS) do
			if #order >= SMALL_MENU_MAX_BUTTONS then
				break
			end
			if self:getActionById(id) and not seen[id] then
				seen[id] = true
				table.insert(order, id)
			end
		end
	end

	-- Hard cap: never return more than SMALL_MENU_MAX_BUTTONS, regardless of
	-- what's saved or how many sources contribute.
	while #order > SMALL_MENU_MAX_BUTTONS do
		table.remove(order)
	end

	return order
end

function FloatingDictionary:setSmallMenuButtonIds(order)
	G_reader_settings:saveSetting(SETTING_SMALL_MENU_BUTTONS, order)
end

function FloatingDictionary:isSmallMenuButtonEnabled(action_id)
	for _, id in ipairs(self:getSmallMenuButtonIds()) do
		if id == action_id then
			return true
		end
	end
	return false
end

-- Enables/disables one action, appending newly-enabled ones to the end of
-- the current order. Refuses to enable a button beyond SMALL_MENU_MAX_BUTTONS
-- (returns false plus a user-facing message) rather than silently dropping
-- one of the existing ones -- the user must free up a slot first.
function FloatingDictionary:toggleSmallMenuButton(action_id)
	local order = self:getSmallMenuButtonIds()

	for pos, id in ipairs(order) do
		if id == action_id then
			table.remove(order, pos)
			self:setSmallMenuButtonIds(order)
			return true
		end
	end

	if #order >= SMALL_MENU_MAX_BUTTONS then
		return false, T(_("Maximum of %1 buttons. Remove one first."), SMALL_MENU_MAX_BUTTONS)
	end

	table.insert(order, action_id)
	self:setSmallMenuButtonIds(order)
	return true
end

function FloatingDictionary:moveSmallMenuButton(action_id, direction)
	local order = self:getSmallMenuButtonIds()

	local current_pos
	for pos, id in ipairs(order) do
		if id == action_id then
			current_pos = pos
			break
		end
	end
	if not current_pos then
		return
	end

	local target_pos = current_pos + direction
	if target_pos < 1 or target_pos > #order then
		return
	end

	order[current_pos], order[target_pos] = order[target_pos], order[current_pos]
	self:setSmallMenuButtonIds(order)
end

-- Settings submenu for the small selection menu: a checkbox row per
-- candidate action (toggle show/hide, capped at SMALL_MENU_MAX_BUTTONS) plus,
-- for every currently-enabled one, a small "Move up / Move down / Remove"
-- submenu to set its order -- mirrors the existing "Buttons shown in preview"
-- UX (genVisibleActionsMenu) but simplified, since there's no icon config and
-- no unlimited footer to manage here, only up to 5 plain-text buttons.
--
-- Candidate list is built by combining THREE sources (see issue #7/#8):
--   1. The plain text buttons from ACTIONS (no `kind`) -- the exact same
--      entries "Buttons shown in preview" governs, reusing their ids.
--   2. The small menu's own SMALL_MENU_ACTIONS (Add Note), which has no
--      footer equivalent. It is listed together with the text buttons
--      (no separate heading of its own).
--   3. Every button registered by other dictionary plugins, via the exact
--      same source "Other plugins" (getExternalActions) already uses --
--      no second parallel detection path.
-- Candidates are labelled by source so the user can tell at a glance which
-- is which, and no id is ever listed twice even if it appears in more than
-- one source (deduplication is by id).
function FloatingDictionary:genSmallMenuButtonsMenu()
	local items = {
		-- KOReader rebuilds the list with this on coming back from a button's
		-- own sub-menu, where it can be moved or removed.
		needs_refresh = true,
		refresh_func = function()
			return self:genSmallMenuButtonsMenu()
		end,
	}

	table.insert(items, {
		text = T(_("Choose up to %1 buttons for the small selection menu, and set their order."), SMALL_MENU_MAX_BUTTONS),
		enabled = false,
		separator = true,
	})

	-- Built every time the menu is shown, so newly installed plugin buttons
	-- or changed visibility are picked up without a restart.
	local function build_candidates()
		local candidates = {}
		local seen = {}

		for __, action in ipairs(ACTIONS) do
			if not action.kind and not seen[action.id] then
				seen[action.id] = true
				table.insert(candidates, {
					id = action.id, label = action.label, source = _("Text buttons"),
				})
			end
		end

		for __, action in ipairs(SMALL_MENU_ACTIONS) do
			if not seen[action.id] then
				seen[action.id] = true
				table.insert(candidates, {
					id = action.id, label = action.label, source = _("Text buttons"),
				})
			end
		end

		self:getExternalActions()
		for __, action in ipairs(self._ext_actions or {}) do
			if not seen[action.id] then
				seen[action.id] = true
				table.insert(candidates, {
					id = action.id, label = action.label, source = _("Other plugins"),
					external = true,
				})
			end
		end

		return candidates
	end

	local enabled_order = self:getSmallMenuButtonIds()
	for pos, action_id in ipairs(enabled_order) do
		local action = self:getActionById(action_id)
		table.insert(items, {
			text_func = function()
				return T("%1. %2", pos, action and action.label or action_id)
			end,
			keep_menu_open = true,
			sub_item_table_func = function()
				local current_order = self:getSmallMenuButtonIds()
				local current_pos
				for p, id in ipairs(current_order) do
					if id == action_id then
						current_pos = p
						break
					end
				end
				return {
					{
						text = _("Move up"),
						enabled_func = function()
							return current_pos and current_pos > 1
						end,
						keep_menu_open = true,
						callback = function(touchmenu_instance)
							self:moveSmallMenuButton(action_id, -1)
							touchmenu_instance:backToUpperMenu()
						end,
					},
					{
						text = _("Move down"),
						enabled_func = function()
							return current_pos and current_pos < #current_order
						end,
						keep_menu_open = true,
						callback = function(touchmenu_instance)
							self:moveSmallMenuButton(action_id, 1)
							touchmenu_instance:backToUpperMenu()
						end,
					},
					{
						text = _("Remove from small menu"),
						keep_menu_open = true,
						callback = function(touchmenu_instance)
							self:toggleSmallMenuButton(action_id)
							touchmenu_instance:backToUpperMenu()
						end,
					},
				}
			end,
		})
	end

	table.insert(items, {
		text = _("Available buttons"),
		enabled = false,
		separator = true,
	})

	local current_source = nil
	for __, candidate in ipairs(build_candidates()) do
		-- Only "Other plugins" gets a heading; the plain text buttons are
		-- listed directly, without any title of their own.
		if candidate.source ~= current_source then
			current_source = candidate.source
			if candidate.external then
				table.insert(items, {
					text = candidate.source,
					enabled = false,
				})
			end
		end
		table.insert(items, {
			text = candidate.label,
			checked_func = function()
				return self:isSmallMenuButtonEnabled(candidate.id)
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				local ok, err = self:toggleSmallMenuButton(candidate.id)
				if not ok and err then
					self:notify(err)
				end
				if touchmenu_instance then
					touchmenu_instance.item_table = self:genSmallMenuButtonsMenu()
					touchmenu_instance:updateItems()
				end
			end,
		})

		-- Every button coming from another plugin gets its own Button Text
		-- right under it: the text rendered on that button in the small menu
		-- (and wherever else the button shows a text label). Purely visual --
		-- the button's id/key and the action it runs are never touched.
		if candidate.external then
			table.insert(items, {
				text_func = function()
					local custom = self:getSmallMenuCustomLabel(candidate.id)
					return T(_("    Button Text: %1"), custom or candidate.label)
				end,
				keep_menu_open = true,
				callback = function(touchmenu_instance)
					self:showActionCustomLabelDialog(candidate.id, touchmenu_instance, self.genSmallMenuButtonsMenu, {
						description = _("Text shown on this button. Leave blank to use the plugin's own name."),
						input_hint = candidate.label,
						get = function(id) return self:getSmallMenuCustomLabel(id) end,
						set = function(id, text) self:setSmallMenuCustomLabel(id, text) end,
					})
				end,
			})
		end
	end

	return items
end

-- "Other plugins" submenu -----------------------------------------------------
-- Buttons registered by other installed dictionary plugins (e.g. Wikipedia,
-- Assistant), listed by name with a master on/off switch above them. Styled
-- like "Small menu buttons" above: each entry shows its position and current
-- shown/hidden state, and tapping it opens a small sub-menu with Move up /
-- Move down / Show-Hide. Reuses the same moveAction / isActionVisible /
-- setActionVisible plumbing as the main "Buttons shown in preview" menu, just
-- filtered down to only the "ext:" (other-plugin) action ids.
function FloatingDictionary:genOtherPluginsMenu()
	local items = {}

	table.insert(items, {
		text = _("Show buttons from other plugins"),
		checked_func = function()
			return self:isShowExternalButtonsEnabled()
		end,
		callback = function()
			self:setShowExternalButtonsEnabled(not self:isShowExternalButtonsEnabled())
		end,
		separator = true,
	})

	self:getExternalActions()
	local orderable = {}
	local orderable_ids = {}
	for _, action in ipairs(self:getOrderedActions()) do
		if type(action.id) == "string" and action.id:sub(1, 4) == "ext:" then
			table.insert(orderable, action)
			orderable_ids[action.id] = true
		end
	end

	if #orderable == 0 then
		table.insert(items, {
			text = _("No other dictionary plugins detected."),
			enabled = false,
		})
		return items
	end

	self._other_plugin_selected = self._other_plugin_selected or orderable[1].id
	local selected_still_present = false
	for _, action in ipairs(orderable) do
		if action.id == self._other_plugin_selected then
			selected_still_present = true
			break
		end
	end
	if not selected_still_present then
		self._other_plugin_selected = orderable[1].id
	end

	local function refresh(touchmenu_instance)
		if not touchmenu_instance then
			return
		end
		touchmenu_instance.item_table = self:genOtherPluginsMenu()
		touchmenu_instance:updateItems()
	end

	table.insert(items, {
		text = _("Tap a plugin to select it, then use \"Move up\" / \"Move down\" to set its position. Use the checkbox row to show/hide it."),
		enabled = false,
		separator = true,
	})

	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._other_plugin_selected)
			return T(_("Move up: %1"), action and action.label or self._other_plugin_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:moveAction(self._other_plugin_selected, -1, orderable_ids)
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._other_plugin_selected)
			return T(_("Move down: %1"), action and action.label or self._other_plugin_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:moveAction(self._other_plugin_selected, 1, orderable_ids)
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._other_plugin_selected)
			local visible = self:isActionVisible(self._other_plugin_selected)
			return T(visible and _("Hide: %1") or _("Show: %1"), action and action.label or self._other_plugin_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:setActionVisible(self._other_plugin_selected, not self:isActionVisible(self._other_plugin_selected))
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._other_plugin_selected)
			local custom = self:getActionCustomLabel(self._other_plugin_selected)
			local current = custom or (action and TextUtil.initial(action.short_label or action.label)) or "?"
			return T(_("Button text: %1 (currently \"%2\")"),
				action and action.label or self._other_plugin_selected, current)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:showActionCustomLabelDialog(self._other_plugin_selected, touchmenu_instance, self.genOtherPluginsMenu)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._other_plugin_selected)
			local icon_path = self:getActionCustomIcon(self._other_plugin_selected)
			local current = icon_path and icon_path:match("([^/]+)$") or _("none, using text")
			return T(_("Button icon: %1 (currently: %2)"),
				action and action.label or self._other_plugin_selected, current)
		end,
		separator = true,
		keep_menu_open = true,
		sub_item_table_func = function()
			return self:genActionCustomIconMenu(self._other_plugin_selected)
		end,
	})

	for pos, action in ipairs(orderable) do
		local action_id = action.id
		table.insert(items, {
			text_func = function()
				local visibility = self:isActionVisible(action_id) and _("shown") or _("hidden")
				return T("%1. %2 (%3)", pos, action.label, visibility)
			end,
			radio = true,
			checked_func = function()
				return self._other_plugin_selected == action_id
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self._other_plugin_selected = action_id
				refresh(touchmenu_instance)
			end,
		})
	end

	return items
end

-- Custom footer button labels ------------------------------------------------
-- Lets the user replace the single-letter fallback text of a footer button
-- (e.g. "H" for Highlight) with their own short text of choice. Purely
-- cosmetic: it only changes what getActionIconSpec renders as the button's
-- text-fallback label, never the action itself, its icon (when a plugin
-- icon file is present, that still wins over any text label, exactly as
-- before), its visibility, or its order. Stored as {action_id -> string},
-- trimmed on save; an empty/whitespace-only value is treated as "not set"
-- so the button reverts to the default initial letter, matching the
-- "leave blank or reset to restore default" behavior asked for.
function FloatingDictionary:getActionCustomLabelsSetting()
	local saved = G_reader_settings:readSetting(SETTING_ACTION_CUSTOM_LABELS)
	if type(saved) ~= "table" then
		saved = {}
	end
	return saved
end

-- Returns the user's custom label for action_id, or nil if none is set (in
-- which case callers should fall back to the default initial letter).
function FloatingDictionary:getActionCustomLabel(action_id)
	local saved = self:getActionCustomLabelsSetting()
	local label = saved[action_id]
	if type(label) ~= "string" then
		return nil
	end
	label = trim(label)
	if label == "" then
		return nil
	end
	return label
end

-- Saves (or clears, when new_label is empty/nil) the custom label for
-- action_id.
function FloatingDictionary:setActionCustomLabel(action_id, new_label)
	local saved = self:getActionCustomLabelsSetting()
	local trimmed = trim(new_label)
	if trimmed == "" then
		saved[action_id] = nil
	else
		saved[action_id] = trimmed
	end
	G_reader_settings:saveSetting(SETTING_ACTION_CUSTOM_LABELS, saved)
end

-- The text actually shown on a text-fallback footer button: the user's
-- custom label when set, otherwise the default single-letter initial.
function FloatingDictionary:getActionButtonLabel(action)
	if not action then
		return "?"
	end
	local custom = self:getActionCustomLabel(action.id)
	if custom then
		return custom
	end
	return TextUtil.initial(action.short_label or action.label)
end

-- Custom footer button SVG icons ---------------------------------------------
-- Lets the user pick a .svg file from floatingdictionary-images/ (a folder
-- living directly inside the plugin's own install directory, alongside
-- main.lua) to use as a button's icon instead of a text label. Selecting an
-- icon does not erase any custom text the user previously typed for that
-- button (see showActionCustomLabelDialog) -- it simply takes priority over
-- it while set (getActionIconSpec below), exactly the same relationship the
-- plugin's own bundled icons/ already had with text labels. Clearing the
-- icon (via "None (use text)") reveals that text label again unchanged.
function FloatingDictionary:getCustomIconsDir()
	if not self.path or self.path == "" then
		return nil
	end
	return self.path .. "/" .. CUSTOM_ICONS_DIR_NAME
end

-- Scans floatingdictionary-images/ for .svg files and returns their plain
-- filenames (no path, no extension needed by the user), sorted
-- alphabetically, so the picker menu below never requires typing a
-- filename or path by hand. Missing/unreadable directory simply yields an
-- empty list rather than erroring.
function FloatingDictionary:getAvailableCustomIcons()
	local dir = self:getCustomIconsDir()
	local names = {}
	if not dir then
		return names
	end

	local ok, iter, dir_obj = pcall(lfs.dir, dir)
	if not ok then
		return names
	end

	for entry in iter, dir_obj do
		if entry ~= "." and entry ~= ".." then
			local fullpath = dir .. "/" .. entry
			local attr = lfs.attributes(fullpath)
			if attr and attr.mode == "file" and entry:lower():match("%.svg$") then
				table.insert(names, entry)
			end
		end
	end

	table.sort(names, function(a, b)
		return a:lower() < b:lower()
	end)
	return names
end

function FloatingDictionary:getActionCustomIconsSetting()
	local saved = G_reader_settings:readSetting(SETTING_ACTION_CUSTOM_ICONS)
	if type(saved) ~= "table" then
		saved = {}
	end
	return saved
end

-- Returns the full path to action_id's chosen icon file, or nil if none is
-- set *or* the previously chosen file no longer exists on disk -- the
-- caller (getActionIconSpec) treats both cases identically, which is what
-- gives the "deleted file -> automatically falls back" behavior asked for.
-- Deliberately does not delete the now-dangling setting entry here: if the
-- file reappears later (e.g. restored from a backup), the plugin picks it
-- back up automatically with no extra step from the user.
function FloatingDictionary:getActionCustomIcon(action_id)
	local saved = self:getActionCustomIconsSetting()
	local filename = saved[action_id]
	if type(filename) ~= "string" or filename == "" then
		return nil
	end

	local dir = self:getCustomIconsDir()
	if not dir then
		return nil
	end

	local fullpath = dir .. "/" .. filename
	if not fileExists(fullpath) then
		return nil
	end
	return fullpath
end

-- Saves (or clears, when filename is empty/nil) the chosen icon filename
-- for action_id. Only the bare filename is stored (never a full path), so
-- the plugin can be moved/reinstalled to a different directory without
-- breaking the setting.
function FloatingDictionary:setActionCustomIcon(action_id, filename)
	local saved = self:getActionCustomIconsSetting()
	if type(filename) == "string" and filename ~= "" then
		saved[action_id] = filename
	else
		saved[action_id] = nil
	end
	G_reader_settings:saveSetting(SETTING_ACTION_CUSTOM_ICONS, saved)
end

-- Dictionary display order -------------------------------------------------
-- The dictionaries KOReader searches, in the order set here (see
-- SETTING_DICTIONARY_ORDER above). Those the user has not ranked follow in
-- KOReader's own order, and ranked ones that are uninstalled or turned off in
-- KOReader are left out.
function FloatingDictionary:getDictionaryOrderSetting()
	local installed = self.ui and self.ui.dictionary and self.ui.dictionary.enabled_dict_names or {}
	local installed_set = {}
	for _, name in ipairs(installed) do
		installed_set[name] = true
	end

	local saved = G_reader_settings:readSetting(SETTING_DICTIONARY_ORDER)
	if type(saved) ~= "table" then
		saved = {}
	end

	local seen = {}
	local order = {}
	for _, name in ipairs(saved) do
		if installed_set[name] and not seen[name] then
			seen[name] = true
			table.insert(order, name)
		end
	end

	for _, name in ipairs(installed) do
		if not seen[name] then
			seen[name] = true
			table.insert(order, name)
		end
	end

	return order
end

function FloatingDictionary:setDictionaryOrderSetting(order)
	G_reader_settings:saveSetting(SETTING_DICTIONARY_ORDER, order)
end

-- Swaps dict_name with its neighbor in the given direction (-1 = up/earlier,
-- 1 = down/later) and persists the new order. No-op at either end, or if
-- dict_name isn't currently in the (synced) order for any reason.
function FloatingDictionary:moveDictionaryInOrder(dict_name, direction)
	local order = self:getDictionaryOrderSetting()

	local current_pos
	for pos, name in ipairs(order) do
		if name == dict_name then
			current_pos = pos
			break
		end
	end
	if not current_pos then
		return
	end

	local target_pos = current_pos + direction
	if target_pos < 1 or target_pos > #order then
		return
	end

	order[current_pos], order[target_pos] = order[target_pos], order[current_pos]
	self:setDictionaryOrderSetting(order)
end

-- Returns { [dict_name] = rank_number, ... }, rank 1 = shown first. A
-- dictionary the user prefers for the open book (KOReader's "Set dictionary
-- priority for this book") comes before the order that holds for all books.
function FloatingDictionary:getDictionaryRankMap()
	local ranks, count = {}, 0
	local dictionary = self.ui and self.ui.dictionary
	for _, names in ipairs({ dictionary and dictionary.preferred_dictionaries or {}, self:getDictionaryOrderSetting() }) do
		for _, name in ipairs(names) do
			if not ranks[name] then
				count = count + 1
				ranks[name] = count
			end
		end
	end
	return ranks
end

-- Submenu (plain native KOReader Menu items, same family of widgets as
-- genVisibleActionsMenu above -- no custom widget code)
-- opened from the "Dictionary order" entry: one row per installed
-- dictionary, showing its current rank ("1.", "2.", ...) and its name, plus
-- a "Move up" / "Move down" pair of rows right underneath acting on
-- whichever dictionary the user tapped last.
function FloatingDictionary:genDictionaryOrderMenu()
	local order = self:getDictionaryOrderSetting()

	if #order == 0 then
		return {
			{
				text = _("No dictionaries found. Install or enable a dictionary first."),
				enabled = false,
			},
		}
	end

	self._dict_order_selected = self._dict_order_selected or order[1]

	local selected_still_installed = false
	for _, name in ipairs(order) do
		if name == self._dict_order_selected then
			selected_still_installed = true
			break
		end
	end
	if not selected_still_installed then
		self._dict_order_selected = order[1]
	end

	local function refresh(touchmenu_instance)
		if not touchmenu_instance then
			return
		end
		touchmenu_instance.item_table = self:genDictionaryOrderMenu()
		touchmenu_instance:updateItems()
	end

	local items = {}

	table.insert(items, {
		text = _("Tap a dictionary to select it, then use \"Move up\" / \"Move down\" below to set its priority. Dictionaries higher on this list appear first when you look up a word."),
		enabled = false,
		separator = true,
	})

	table.insert(items, {
		text_func = function()
			return T(_("Move up: %1"), self._dict_order_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:moveDictionaryInOrder(self._dict_order_selected, -1)
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			return T(_("Move down: %1"), self._dict_order_selected)
		end,
		keep_menu_open = true,
		separator = true,
		callback = function(touchmenu_instance)
			self:moveDictionaryInOrder(self._dict_order_selected, 1)
			refresh(touchmenu_instance)
		end,
	})

	for pos, dict_name in ipairs(order) do
		table.insert(items, {
			text_func = function()
				return T("%1. %2", pos, dict_name)
			end,
			radio = true,
			checked_func = function()
				return self._dict_order_selected == dict_name
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self._dict_order_selected = dict_name
				refresh(touchmenu_instance)
			end,
		})
	end

	return items
end

function FloatingDictionary:isShowExternalButtonsEnabled()
	return G_reader_settings:nilOrTrue(SETTING_SHOW_EXTERNAL_BUTTONS)
end

function FloatingDictionary:setShowExternalButtonsEnabled(enabled)
	G_reader_settings:saveSetting(SETTING_SHOW_EXTERNAL_BUTTONS, enabled and true or false)
end

-- Per-button visibility for buttons harvested from other plugins. Explicit user choice always wins; with no choice saved,
-- every button is shown except the extra Assistant buttons (Wikipedia (AI),
-- Term X-Ray (AI), custom prompts): only Dictionary (AI) is on by default.
function FloatingDictionary:isAssistantButtonId(id)
	return type(id) == "string" and id:sub(1, 10) == "assistant_"
end

function FloatingDictionary:getExternalButtonKey(spec)
	if type(spec) ~= "table" then
		return nil
	end
	return spec.id or (spec.text and ("text:" .. tostring(spec.text))) or nil
end

function FloatingDictionary:isExternalButtonVisible(key)
	if not key then
		return true
	end
	local saved = G_reader_settings:readSetting("floatingdictionary_external_buttons_visibility")
	if type(saved) == "table" and type(saved[key]) == "boolean" then
		return saved[key]
	end
	return not (self:isAssistantButtonId(key) and key ~= "assistant_dictionary")
end

function FloatingDictionary:setExternalButtonVisible(key, visible)
	local saved = G_reader_settings:readSetting("floatingdictionary_external_buttons_visibility")
	if type(saved) ~= "table" then
		saved = {}
	end
	saved[key] = visible and true or false
	G_reader_settings:saveSetting("floatingdictionary_external_buttons_visibility", saved)
end

-- Assistant needs the selected text to build the book context, so the
-- selection/highlight can't be cleared when its button is tapped. Instead,
-- clear it when Assistant's answer window (assistant_viewer) is closed.
-- The class is wrapped once; the owner and dict_self are refreshed on every
-- arm so a reloaded plugin instance always takes over.
function FloatingDictionary:armAssistantHighlightCleanup(dict_self)
	local ok, Viewer = pcall(require, "assistant_viewer")
	if not ok or type(Viewer) ~= "table" or type(Viewer.onCloseWidget) ~= "function" then
		return
	end

	self.assistant_cleanup_pending = true
	self.assistant_cleanup_dict_self = dict_self
	Viewer._floatingdictionary_owner = self

	if Viewer._floatingdictionary_close_patched then
		return
	end
	Viewer._floatingdictionary_close_patched = true

	local original_onCloseWidget = Viewer.onCloseWidget
	Viewer.onCloseWidget = function(viewer, ...)
		local result = original_onCloseWidget(viewer, ...)
		local owner = Viewer._floatingdictionary_owner
		if owner and owner.assistant_cleanup_pending then
			owner.assistant_cleanup_pending = false
			local pending_dict_self = owner.assistant_cleanup_dict_self
			owner.assistant_cleanup_dict_self = nil
			owner.selection_snapshot = nil
			pcall(function()
				owner:clearOriginalHighlight(pending_dict_self)
			end)
		end
		return result
	end
end

-- Runs a button from another plugin, tapped in the dictionary card. Closes
-- the small menu (and any dictionary cards) immediately, runs the plugin's
-- own callback unchanged, and makes sure the original word's highlight is
-- removed once that plugin's window is closed again.
function FloatingDictionary:runExternalButtonCallback(dict_self, candidate)
	-- Widgets already on screen: whatever appears after the callback and is
	-- not in this set belongs to the external plugin.
	local before = {}
	for _, entry in ipairs(UIManager._window_stack or {}) do
		if entry.widget then
			before[entry.widget] = true
		end
	end

	-- Small menu (and the dictionary cards) vanish right away.
	self:closeAllCards(false)

	local is_assistant = self:isAssistantButtonId(candidate.id)
	if is_assistant then
		self:armAssistantHighlightCleanup(dict_self)
	end

	local ok, err = pcall(candidate.callback)
	if not ok then
		logger.warn("FloatingDictionary: external dict button failed:", err)
	end

	-- The word stays selected for the other plugin until its window is closed.
	-- Without hold_pos KOReader does not take a tap on the page for the end of
	-- the long-press meanwhile, which would look the word up again.
	if self.ui and self.ui.highlight then
		self.ui.highlight.hold_pos = nil
	end

	if not is_assistant then
		self:armExternalHighlightCleanup(dict_self, before)
	end
	return true
end

-- Clears the selection/highlight of the original word once the window the
-- external plugin opened is closed. If no new window shows up (the plugin
-- did something without one), clears it after a short wait instead.
function FloatingDictionary:armExternalHighlightCleanup(dict_self, before)
	local snapshot = self.selection_snapshot
	local attempts = 8
	local function poll()
		if self.selection_snapshot ~= snapshot then
			return -- another word has been looked up since
		end

		local new_widgets = {}
		for _, entry in ipairs(UIManager._window_stack or {}) do
			local widget = entry.widget
			if widget and not before[widget] and not widget._floatingdictionary_watch then
				table.insert(new_widgets, widget)
			end
		end

		local pending = #new_widgets
		for _, widget in ipairs(new_widgets) do
			widget._floatingdictionary_watch = true
			local original_close = rawget(widget, "onCloseWidget")
			widget.onCloseWidget = function(w, ...)
				-- The other plugin may show the same window again later.
				w._floatingdictionary_watch = nil
				w.onCloseWidget = original_close
				local result = w.onCloseWidget and w:onCloseWidget(...)
				pending = pending - 1
				if pending == 0 then
					-- Perhaps it was only a "please wait" message.
					attempts = 2
					UIManager:scheduleIn(0.25, poll)
				end
				return result
			end
		end
		if pending > 0 then
			return
		end

		attempts = attempts - 1
		if attempts > 0 then
			UIManager:scheduleIn(0.25, poll)
		else
			self:endLookup(dict_self)
		end
	end
	UIManager:scheduleIn(0.2, poll)
end

-- Default OFF, unlike most of this plugin's other toggles (which default
-- to nilOrTrue/on): Smart Highlight changes what a 2+ word selection *does*
-- (silently highlights instead of offering a dictionary lookup / the
-- Highlight-Add Note card), so an opt-in default keeps existing users'
-- current behavior unchanged until they deliberately turn it on.
function FloatingDictionary:isSmartHighlightEnabled()
	return G_reader_settings:isTrue(SETTING_SMART_HIGHLIGHT_ENABLED)
end

function FloatingDictionary:setSmartHighlightEnabled(enabled)
	G_reader_settings:saveSetting(SETTING_SMART_HIGHLIGHT_ENABLED, enabled and true or false)
end

-- Master on/off switch for the small menu, independent
-- from isPreviewEnabled (the floating dictionary card's own switch). See
-- SETTING_SMALL_MENU_ENABLED above.
function FloatingDictionary:isSmallMenuEnabled()
	return G_reader_settings:nilOrTrue(SETTING_SMALL_MENU_ENABLED)
end

function FloatingDictionary:setSmallMenuEnabled(enabled)
	G_reader_settings:saveSetting(SETTING_SMALL_MENU_ENABLED, enabled and true or false)
end

-- KOReader's own Vocabulary Builder plugin. KOReader names a plugin after its
-- folder since v2026.07.1, and used the name in its code before.
function FloatingDictionary:hasVocabBuilder()
	return self.ui ~= nil and (self.ui.vocabbuilder or self.ui.vocabulary_builder) ~= nil
end

-- Saves a word in Vocabulary Builder as well, as its own "Add to vocabulary
-- builder" button does (is_manual makes it save the word even when its "auto add
-- new words" is off). Returns whether it was added there, and whether Vocabulary
-- Builder had it already.
function FloatingDictionary:mirrorWordToVocabBuilder(word, selected)
	if not self:hasVocabBuilder() then
		return false
	end

	-- It reads the sentence from the current selection, which can belong to
	-- another word (see addSelectionToWordReview) or be gone by now.
	local highlight = self.ui.highlight
	local current = highlight and highlight.selected_text
	if highlight then
		highlight.selected_text = selected
	end
	local n_windows = #UIManager._window_stack
	local book_title = (self.ui.doc_props and self.ui.doc_props.display_title) or _("Dictionary lookup")
	local ok, err = pcall(function()
		self.ui:handleEvent(Event:new("WordLookedUp", word, book_title, true)) -- is_manual: true
	end)
	if highlight then
		highlight.selected_text = current
	end
	if not ok then
		logger.warn("FloatingDictionary: mirroring word to vocabulary builder failed:", err)
		return false
	end
	-- For a word it already has, it opens a window with that entry instead of
	-- saving it (since v2025.10).
	local has_it_already = #UIManager._window_stack > n_windows
	return not has_it_already, has_it_already
end

-- Where a "Save for review" action stores the word: this plugin's own Word
-- Review history, the Vocabulary Builder plugin's database, or both.
-- Configurable ONLY through the settings menu (see WordReview:genMenu in
-- wordreview.lua) -- never asked interactively at save time -- so tapping
-- "Save for review" always stays a single, uninterrupted action.
--
-- Defaults to "both", matching this plugin's original (pre-setting)
-- behavior, so upgrading users see no change until they deliberately pick
-- something else.
local SETTING_SAVE_DESTINATION = "floatingdictionary_save_destination"
local SAVE_DESTINATION_WORD_REVIEW = "word_review"
local SAVE_DESTINATION_VOCAB_BUILDER = "vocab_builder"
local SAVE_DESTINATION_BOTH = "both"

local VALID_SAVE_DESTINATIONS = {
	[SAVE_DESTINATION_WORD_REVIEW] = true,
	[SAVE_DESTINATION_VOCAB_BUILDER] = true,
	[SAVE_DESTINATION_BOTH] = true,
}

-- Returns the currently configured destination. Falls back to Word Review
-- when the saved choice is "vocab_builder" but that plugin is no longer
-- installed (e.g. removed after the setting was picked), so a save never
-- silently goes nowhere.
function FloatingDictionary:getSaveDestination()
	local saved = G_reader_settings:readSetting(SETTING_SAVE_DESTINATION)
	if type(saved) == "string" and VALID_SAVE_DESTINATIONS[saved] then
		if saved == SAVE_DESTINATION_VOCAB_BUILDER and not self:hasVocabBuilder() then
			return SAVE_DESTINATION_WORD_REVIEW
		end
		return saved
	end
	return SAVE_DESTINATION_BOTH
end

function FloatingDictionary:setSaveDestination(destination)
	if not VALID_SAVE_DESTINATIONS[destination] then
		destination = SAVE_DESTINATION_BOTH
	end
	G_reader_settings:saveSetting(SETTING_SAVE_DESTINATION, destination)
end

-- Ordered list of actions that should currently render as footer buttons.
-- Driven solely by the user's individually configured visibility/order
-- (the previous Display mode overrides have been removed entirely):
--   * A text button hidden via isActionVisible() is never inserted here, so
--     it never reaches makeButtons() and is never rendered (not dimmed,
--     not grayed, not a placeholder -- simply absent).
--   * External buttons always follow both the group switch and their own
--     per-button visibility.
function FloatingDictionary:getVisibleActions()
	local visible = {}
	for _, action in ipairs(self:getOrderedActions()) do
		if action.kind == "external_button" then
			if self:isShowExternalButtonsEnabled() and self:isActionVisible(action.id) then
				table.insert(visible, action)
			end
		else
			-- "Buttons shown in preview" (Shown/Hidden) is the single source
			-- of truth for which buttons render in the floating dictionary
			-- footer: a Hidden button is never inserted here, so it never
			-- reaches makeButtons() and is never rendered (not dimmed,
			-- not grayed, not a placeholder -- simply absent).
			if self:isActionVisible(action.id) then
				table.insert(visible, action)
			end
		end
	end
	return visible
end

function FloatingDictionary:getPluginIconFile(action_id)
	self.plugin_icon_cache = self.plugin_icon_cache or {}
	if self.plugin_icon_cache[action_id] ~= nil then
		return self.plugin_icon_cache[action_id] or nil
	end

	local candidates = PLUGIN_ICON_CANDIDATES[action_id]
	if not candidates or not self.path or self.path == "" then
		self.plugin_icon_cache[action_id] = false
		return nil
	end

	local icons_dir = self.path .. "/icons"
	for _, basename in ipairs(candidates) do
		for _, ext in ipairs(PLUGIN_ICON_EXTENSIONS) do
			local path = icons_dir .. "/" .. basename .. ext
			if fileExists(path) then
				self.plugin_icon_cache[action_id] = path
				return path
			end
		end
	end

	self.plugin_icon_cache[action_id] = false
	return nil
end

-- Icon (or text-fallback) spec for a single footer button. Priority order:
-- 1. User-chosen custom SVG icon (floatingdictionary-images/), if set and
--    the file still exists.
-- 2. This plugin's own bundled icon (icons/), if present for this action.
-- 3. Text label -- the user's custom text if set, otherwise the default
--    single-letter initial.
-- A custom icon whose file has since been deleted is treated as "not set"
-- by getActionCustomIcon, so step 3 (not a blank/broken button) is what the
-- user sees in that case. Every action in ACTIONS goes through this same
-- three-step chain -- none is hardcoded to a fixed icon/text anymore, so
-- every button is equally customizable via "Buttons shown in preview".
function FloatingDictionary:getActionIconSpec(action_id)
	local action = self:getActionById(action_id)
	if not action then
		return { icon = ICON_SEARCH }
	end

	local custom_icon = self:getActionCustomIcon(action_id)
	if custom_icon then
		return { icon_file = custom_icon }
	end

	local plugin_icon = self:getPluginIconFile(action_id)
	if plugin_icon then
		return { icon_file = plugin_icon }
	end

	-- Fallback intentionally uses gettext labels from KOReader's catalog,
	-- unless the user has set their own custom text for this button (see
	-- getActionButtonLabel). Reduced to a single capitalized initial by
	-- default so it always fits the button instead of being cut off; a
	-- custom label is shown as-is, and makeButtons() sizes the button to
	-- the label's own natural width so even a long custom label renders
	-- in full instead of being truncated.
	return { text = self:getActionButtonLabel(action) }
end

-- Same pattern as genDictionaryOrderMenu: tap a row (radio) to select a
-- button, then "Move up"/"Move down" reorders it. Visibility keeps its own
-- explicit checkbox-style row (independent of selection) so hiding/showing
-- a button doesn't require selecting it first. Every callback rebuilds
-- touchmenu_instance.item_table from a fresh call to this function before
-- calling updateItems() -- calling updateItems() alone would repaint the
-- same stale closures (captured over the old order) without moving
-- anything, exactly like the earlier dictionary-order bug.
function FloatingDictionary:genVisibleActionsMenu()
	local orderable = {}
	for _, action in ipairs(self:getOrderedActions()) do
		-- "Buttons shown in preview" governs the text buttons (Highlight,
		-- Wikipedia, Translate, Search, Save for review, ...) and the
		-- Previous / Next result buttons, so those two can be shown/hidden,
		-- reordered, given custom text or a custom icon (e.g. the left/right
		-- arrow SVGs) exactly like every other button. Their default look
		-- (the letters "P" / "N") is unchanged until the user customizes
		-- them, and their navigation behavior is untouched (it lives in
		-- showResult, not here).
		-- The external-plugins group marker and individual other-plugin
		-- buttons are still excluded: they live in "Other plugins" (see
		-- genOtherPluginsMenu).
		if not action.kind or action.kind == "nav_prev" or action.kind == "nav_next" then
			table.insert(orderable, action)
		end
	end
	local orderable_ids = {}
	for _, action in ipairs(orderable) do
		orderable_ids[action.id] = true
	end

	if #orderable == 0 then
		return {
			{
				text = _("No buttons available."),
				enabled = false,
			},
		}
	end

	self._action_order_selected = self._action_order_selected or orderable[1].id
	local selected_still_present = false
	for _, action in ipairs(orderable) do
		if action.id == self._action_order_selected then
			selected_still_present = true
			break
		end
	end
	if not selected_still_present then
		self._action_order_selected = orderable[1].id
	end

	local function refresh(touchmenu_instance)
		if not touchmenu_instance then
			return
		end
		touchmenu_instance.item_table = self:genVisibleActionsMenu()
		touchmenu_instance:updateItems()
	end

	local items = {}

	table.insert(items, {
		text = _("Tap a button to select it, then use \"Move up\" / \"Move down\" to set its position. Use the checkbox row to show/hide it."),
		enabled = false,
		separator = true,
	})

	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._action_order_selected)
			return T(_("Move up: %1"), action and action.label or self._action_order_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:moveAction(self._action_order_selected, -1, orderable_ids)
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._action_order_selected)
			return T(_("Move down: %1"), action and action.label or self._action_order_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:moveAction(self._action_order_selected, 1, orderable_ids)
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._action_order_selected)
			local visible = self:isActionVisible(self._action_order_selected)
			return T(visible and _("Hide: %1") or _("Show: %1"), action and action.label or self._action_order_selected)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:setActionVisible(self._action_order_selected, not self:isActionVisible(self._action_order_selected))
			refresh(touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._action_order_selected)
			local custom = self:getActionCustomLabel(self._action_order_selected)
			local current = custom or (action and TextUtil.initial(action.short_label or action.label)) or "?"
			return T(_("Button text: %1 (currently \"%2\")"),
				action and action.label or self._action_order_selected, current)
		end,
		keep_menu_open = true,
		callback = function(touchmenu_instance)
			self:showActionCustomLabelDialog(self._action_order_selected, touchmenu_instance)
		end,
	})
	table.insert(items, {
		text_func = function()
			local action = self:getActionById(self._action_order_selected)
			local icon_path = self:getActionCustomIcon(self._action_order_selected)
			local current = icon_path and icon_path:match("([^/]+)$") or _("none, using text")
			return T(_("Button icon: %1 (currently: %2)"),
				action and action.label or self._action_order_selected, current)
		end,
		separator = true,
		keep_menu_open = true,
		sub_item_table_func = function()
			return self:genActionCustomIconMenu(self._action_order_selected)
		end,
	})

	for pos, action in ipairs(orderable) do
		local action_id = action.id
		table.insert(items, {
			text_func = function()
				local visibility = self:isActionVisible(action_id) and _("shown") or _("hidden")
				return T("%1. %2 (%3)", pos, action.label, visibility)
			end,
			radio = true,
			checked_func = function()
				return self._action_order_selected == action_id
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				self._action_order_selected = action_id
				refresh(touchmenu_instance)
			end,
		})
	end

	return items
end

-- Small text-input dialog for setting (or clearing) one footer button's
-- custom label. Reuses the same InputDialog pattern as the other numeric
-- dialogs above (showCardHeightDialog, etc.), just with a plain text field
-- instead of input_type = "number". Leaving the field blank and saving
-- clears the custom label, which makes the button fall back to its default
-- initial letter -- exactly the "leave empty to reset" behavior asked for.
-- A separate "Reset to default" button is also offered for a one-tap clear
-- without having to manually empty the field first.
function FloatingDictionary:showActionCustomLabelDialog(action_id, touchmenu_instance, refresh_menu_func, opts)
	local action = self:getActionById(action_id)
	if not action then
		return
	end
	opts = opts or {}

	refresh_menu_func = refresh_menu_func or self.genVisibleActionsMenu

	local get_label = opts.get or function(id) return self:getActionCustomLabel(id) end
	local set_label = opts.set or function(id, text) self:setActionCustomLabel(id, text) end
	local current = get_label(action_id)

	local dialog
	dialog = InputDialog:new{
		title = T(_("Button text: %1"), action.label),
		description = opts.description
			or _("Text shown on this button in the popup. Leave blank to use the default single-letter icon."),
		input = current or "",
		input_hint = opts.input_hint or TextUtil.initial(action.short_label or action.label),
		buttons = {
			{
				{
					text = _("Cancel"),
					id = "close",
					callback = function()
						UIManager:close(dialog)
					end,
				},
				{
					text = _("Reset to default"),
					callback = function()
						set_label(action_id, nil)
						UIManager:close(dialog)
						if touchmenu_instance then
							touchmenu_instance.item_table = refresh_menu_func(self)
							touchmenu_instance:updateItems()
						end
					end,
				},
				{
					text = _("Save"),
					is_enter_default = true,
					callback = function()
						local input_text = dialog:getInputText()
						set_label(action_id, input_text)
						UIManager:close(dialog)
						if touchmenu_instance then
							touchmenu_instance.item_table = refresh_menu_func(self)
							touchmenu_instance:updateItems()
						end
					end,
				},
			},
		},
	}
	UIManager:show(dialog)
	dialog:onShowKeyboard()
end

-- Radio-button submenu for picking a button's icon: "None (use text)" at
-- the top, then one entry per .svg file found in floatingdictionary-images/
-- (scanned fresh every time the submenu opens, so a file dropped in or
-- removed since the menu was last opened is picked up immediately, no
-- restart needed). The user never types a filename or path -- they just tap
-- the icon they want from the list, exactly like picking a font from
-- "Preview font" (genFontFamilyMenu) above.
function FloatingDictionary:genActionCustomIconMenu(action_id)
	local items = {}

	table.insert(items, {
		text = _("None (use text)"),
		radio = true,
		checked_func = function()
			return self:getActionCustomIcon(action_id) == nil
		end,
		callback = function()
			self:setActionCustomIcon(action_id, nil)
		end,
	})

	local dir = self:getCustomIconsDir()
	local icons = self:getAvailableCustomIcons()

	if #icons == 0 then
		table.insert(items, {
			text = dir
				and T(_("No .svg files found in %1"), CUSTOM_ICONS_DIR_NAME)
				or _("Plugin folder not found."),
			enabled = false,
		})
		return items
	end

	for _, filename in ipairs(icons) do
		local fullpath = dir .. "/" .. filename
		table.insert(items, {
			text = filename,
			radio = true,
			checked_func = function()
				return self:getActionCustomIcon(action_id) == fullpath
			end,
			callback = function()
				self:setActionCustomIcon(action_id, filename)
			end,
		})
	end

	items.max_per_page = 8
	return items
end

-- Cascade stack helpers -------------------------------------------------
-- These operate on self.popup_stack / self.cascade_history, which are kept
-- in lockstep: popup_stack[i] is always the card currently showing
-- cascade_history[i]. self.current_popup is kept pointing at the top of the
-- stack purely for backwards compatibility with older code paths.

-- Closes and removes the single topmost card, without touching anything
-- below it (which is already alive and simply becomes visible again).
-- Returns the cascade_history frame that was removed, if any.
-- @param invoke_callback (default true) whether to fire that frame's own
--        dict_close_callback; pass false when ownership of it is being
--        handed off elsewhere (e.g. to the native dictionary popup).
function FloatingDictionary:closeStackTop(invoke_callback)
	local stack = self.popup_stack
	if not stack or #stack == 0 then
		-- Nothing left in popup_stack to animate/close (e.g. this card was
		-- already hidden earlier by hideOlderStackCards when a newer cascade
		-- step was shown on top of it). Still pop the matching cascade_history
		-- frame so the two stay in lockstep, but skip the animation/close of
		-- an already-gone widget: animating a widget that isn't actually the
		-- current top of UIManager's window stack corrupts its repaint state
		-- and is what was causing the freeze/crash when returning via the
		-- breadcrumb.
		local frame = table.remove(self.cascade_history)
		if invoke_callback ~= false and frame and frame.dict_close_callback then
			pcall(frame.dict_close_callback)
		end
		return frame
	end

	local popup = table.remove(stack)
	pcall(function()
		FloatingDictAnim.animateClose(popup, true)
	end)
	self.current_popup = stack[#stack]

	local frame = table.remove(self.cascade_history)
	if invoke_callback ~= false and frame and frame.dict_close_callback then
		pcall(frame.dict_close_callback)
	end
	return frame
end

-- Closes the small menu (Highlight/Add Note card for a phrase
-- selection), if one is currently shown. Idempotent/safe to call when none
-- is open. Kept separate from the dictionary popup_stack machinery (it's
-- never pushed onto/popped off that stack, and never counted as a cascade
-- frame) since it's a sibling card, not part of the dictionary cascade.
function FloatingDictionary:closeActionMenu()
	if self.action_menu_popup then
		local popup = self.action_menu_popup
		self.action_menu_popup = nil
		pcall(function()
			FloatingDictAnim.animateClose(popup, true)
		end)
	end
end

-- Moves the small action menu back to the very top of the window stack, if
-- it's currently showing, so it keeps receiving the taps meant for it instead
-- of ending up buried under a dictionary card shown or rebuilt afterwards.
-- UIManager:show always adds an entry, even for a widget that is already
-- shown, so the old entry has to go first or the menu would be painted twice.
function FloatingDictionary:keepActionMenuOnTop()
	local menu = self.action_menu_popup
	if not menu then
		return
	end
	local windows = UIManager._window_stack or {}
	for i = #windows, 1, -1 do
		if windows[i].widget == menu then
			table.remove(windows, i)
		end
	end
	UIManager:show(menu)
end

-- Closes every card in the stack, bottom to top. Used when a brand new
-- (non-cascaded) lookup starts and should replace the whole trail.
function FloatingDictionary:closeAllCards(invoke_callbacks)
	self:closeActionMenu()
	while self.popup_stack and #self.popup_stack > 0 do
		self:closeStackTop(invoke_callbacks)
	end
end

-- Dismisses the whole cascade (tap-outside/swipe/Back on the topmost card):
-- closes every card in the stack and ends the lookup session, clearing the
-- book highlight/selection tied to the root lookup.
function FloatingDictionary:popCard()
	local dict_self = self.cascade_dict_self
	self:closeAllCards()
	self.cascade_history = {}
	self.cascade_dict_self = nil
	self.pending_cascade_step = false
	self:endLookup(dict_self)

	return true
end

-- Ends a lookup whose card is closed: the word is no longer selected in the
-- book. KOReader takes a tap for the end of a long-press when a selection is
-- left behind, and would look the word up again on the next page turn.
function FloatingDictionary:endLookup(dict_self, dict_close_callback)
	self.selection_snapshot = nil
	self:clearOriginalHighlight(dict_self)
	if dict_close_callback then
		pcall(dict_close_callback)
	end
end

-- The user long-pressed the page while a card or the small menu was open:
-- close them and pass the gesture on, so the new selection starts as if they
-- had never been there. The drag and the release that follow reach the reader
-- by themselves, because no window is left above it.
function FloatingDictionary:restartSelection(ges)
	self:closeEverything()
	self.ui:handleEvent(Event:new("Gesture", ges))
	return true
end

-- Dictionary interception ----------------------------------------------------

function FloatingDictionary:patchDictionary()
	local dictionary = self.ui and self.ui.dictionary

	if not dictionary then
		logger.warn("FloatingDictionary: ReaderDictionary not available.")
		return
	end

	if dictionary._floatingdictionary_patched then
		return
	end

	-- Intercept the modern dictionary button registration API
	-- (ReaderDictionary:addToDictButtons), used by newer KOReader-version
	-- plugins (e.g. X-Ray) instead of firing the legacy "DictButtonsReady"
	-- event. Buttons registered this way are stored in a module-level
	-- shared table (not per-instance, since this patch only ever runs
	-- once per app run) so discoverExternalButtons can harvest them
	-- alongside the legacy ones. The original method is still called
	-- through so the native dictionary popup keeps working exactly as
	-- before.
	if type(dictionary.addToDictButtons) == "function" and not dictionary._floatingdictionary_addbuttons_patched then
		local original_addToDictButtons = dictionary.addToDictButtons
		dictionary.addToDictButtons = function(dict_self, spec)
			if spec and spec.id then
				modern_plugin_buttons_shared[spec.id] = spec
			end
			return original_addToDictButtons(dict_self, spec)
		end
		dictionary._floatingdictionary_addbuttons_patched = true
	end

	self.original_showDict = dictionary.showDict
	self.patched_dictionary = dictionary

	local plugin = self

	dictionary.showDict = function(dict_self, word, results, boxes, link, dict_close_callback)
		plugin.enabled = plugin:isPreviewEnabled()

		-- Kobo-style selection interception ------------------------------
		--
		-- KOReader always routes a hold-release selection through the
		-- dictionary lookup machinery first (see ReaderHighlight:lookup /
		-- onHoldRelease upstream), regardless of whether the user selected
		-- one word or a whole sentence -- it's only here, once showDict is
		-- called, that this plugin gets a reliable look at what was
		-- actually selected. That makes showDict the correct interception
		-- point to show the Highlight/Add Note card: a single-word (or
		-- single-compound-word) selection still opens the definition
		-- exactly as before, but now *also* gets the Highlight/Add Note
		-- card alongside it, same as a multi-word phrase does.
		--
		-- This check runs *before* the "floating dictionary enabled" and
		-- "no results" checks below, on purpose: the small menu
		-- (isSmallMenuEnabled) is its own independent on/off switch from
		-- the floating dictionary card (isPreviewEnabled), so it must fire
		-- even when the floating dictionary itself is turned off, or when a
		-- multi-word phrase has no matching dictionary headword at all
		-- (results is nil/empty).
		--
		-- Deferred by a tick rather than called inline: when the floating
		-- dictionary is also enabled, this falls through below into
		-- showPreview(), which synchronously calls closeAllCards() to clear
		-- out any previous cascade -- and closeAllCards() also closes
		-- action_menu_popup (see closeAllCards above). Showing this card
		-- inline here meant it got created and then immediately closed
		-- again in the very same call stack, before ever reaching the
		-- screen. Scheduling it a tick later guarantees it runs after that
		-- synchronous closeAllCards() has already happened.
		--
		-- Only for a selection made in the book. KOReader hands its highlight
		-- module to the lookup in that case, and not for a word that was
		-- typed or picked in a footnote or a definition: there is nothing to
		-- highlight or annotate then.
		local is_book_selection = dict_self.highlight ~= nil and not plugin.pending_cascade_step
		if is_book_selection and not plugin.native_dict_popup_active and plugin:isSmallMenuEnabled() then
			UIManager:scheduleIn(0.05, function()
				plugin:showFloatingActionMenuForSelection(dict_self, word, boxes, dict_close_callback, results)
			end)
		end

		if not plugin.enabled or plugin.opening_original_popup then
			return plugin.original_showDict(dict_self, word, results, boxes, link, dict_close_callback)
		end

		-- No dictionary match for what is (now confirmed) a single-word/
		-- single-token selection: nothing for the floating preview to show,
		-- fall back to KOReader's normal handling (which will show its own
		-- "not found" message or a suggestion list, as appropriate).
		if not results or not results[1] then
			return plugin.original_showDict(dict_self, word, results, boxes, link, dict_close_callback)
		end

		-- Word review history is now recorded ONLY from the small selection
		-- menu's dedicated "Save for review" button (see
		-- addSelectionToWordReview / showFloatingActionMenuForSelection
		-- below), never automatically here on every real lookup.

		if plugin.native_dict_popup_active then
			local wrapped_close_callback = plugin:beginNativeDictionaryPopup(dict_close_callback)
			return plugin.original_showDict(dict_self, word, results, boxes, link, wrapped_close_callback)
		end

		plugin:rememberSelection(dict_self)

		if dict_self.dismissLookupInfo then
			pcall(function()
				dict_self:dismissLookupInfo()
			end)
		end

		return plugin:showPreview(dict_self, word, results, boxes, link, dict_close_callback)
	end

	dictionary._floatingdictionary_patched = true
end

-- Intercepts a *phrase* (2+ word) hold-release selection ONLY to implement
-- Smart Highlight (silently saving a plain highlight instead of opening the
-- dictionary) -- and, therefore, ONLY when both of these are true:
--   1. The plugin itself is enabled (isPreviewEnabled).
--   2. Smart Highlight is enabled (isSmartHighlightEnabled).
--
-- Whenever either is off -- plugin disabled, or Smart Highlight off with the
-- plugin otherwise enabled -- this falls straight through to
-- original_onHoldRelease unchanged, so KOReader's own "default_highlight_action"
-- setting (Settings -> Taps and gestures -> Long-press on text) and any other
-- plugin hooking the same selection flow (e.g. readermenuredesign's "search
-- dictionary on single-word selection") decide what happens, exactly as if
-- this plugin were not installed at all.
--
-- Both flags are re-read on every call (not cached from init/enable-toggle
-- time) so that toggling either one from the menu takes effect on the very
-- next selection, with no restart required.
--
-- Every other case -- select_mode (extended highlight drag), cascade
-- lookups, or anything else this file doesn't specifically recognise as a
-- root phrase selection -- also falls straight through to
-- original_onHoldRelease unchanged, so none of that existing behavior is
-- affected by this patch.
-- Monotonic clock in seconds, used to time how long the final hold of a
-- text selection lasted (see patchHoldRelease / issue #16).
local ok_time_mod, time_mod = pcall(require, "ui/time")
local function getMonotonicSeconds()
	if ok_time_mod and time_mod and time_mod.now and time_mod.to_s then
		return time_mod.to_s(time_mod.now())
	end
	local ok_socket, socket = pcall(require, "socket")
	if ok_socket and socket and socket.gettime then
		return socket.gettime()
	end
	return os.time()
end

-- Same threshold KOReader itself uses for a "long final hold"
-- (Settings -> Taps and gestures -> Long-press interval / highlight_long_hold_threshold_s).
local function getLongHoldThresholdSeconds()
	local saved = G_reader_settings and G_reader_settings:readSetting("highlight_long_hold_threshold_s")
	if type(saved) == "number" then
		return saved
	end
	local ok_gd, GestureDetector = pcall(require, "device/gesturedetector")
	if ok_gd and GestureDetector and type(GestureDetector.LONG_HOLD_INTERVAL_S) == "number" then
		return GestureDetector.LONG_HOLD_INTERVAL_S
	end
	return 3
end

function FloatingDictionary:patchHoldRelease()
	local highlight = self.ui and self.ui.highlight

	if not highlight then
		logger.warn("FloatingDictionary: ReaderHighlight not available.")
		return
	end

	if highlight._floatingdictionary_holdrelease_patched then
		return
	end

	local original_onHoldRelease = highlight.onHoldRelease
	if type(original_onHoldRelease) ~= "function" then
		return
	end

	local plugin = self

	-- Very-long-press detection (github issue #16) -------------------------
	-- KOReader decides "long final hold" (-> native Highlight menu with
	-- Select / Search / other plugins' buttons) from ReaderHighlight's own
	-- long_hold_reached flag, which it only arms when it thinks the long
	-- hold would change the outcome (e.g. never when the default long-press
	-- action is already "ask"). Smart Highlight bypasses that whole flow
	-- for 2+ word selections, so it must do its own timing: it records when
	-- the hold timer was last (re)armed -- KOReader re-arms it on the initial
	-- hold and on every selection change while dragging, so the elapsed time
	-- is how long the finger has rested on the final selection -- and
	-- compares that against the same threshold KOReader uses.
	if not highlight._floatingdictionary_holdtimer_patched then
		local original_resetHoldTimer = highlight._resetHoldTimer
		if type(original_resetHoldTimer) == "function" then
			highlight._resetHoldTimer = function(hl_self, clear, ...)
				if clear then
					plugin.hold_timer_started_at = nil
				else
					plugin.hold_timer_started_at = getMonotonicSeconds()
				end
				return original_resetHoldTimer(hl_self, clear, ...)
			end
			highlight._floatingdictionary_holdtimer_patched = true
		end
	end

	highlight.onHoldRelease = function(hl_self, ...)
		-- Smart Highlight only takes over a selection of two or more words,
		-- and only while it and the card are turned on (read on every call, so
		-- a change in the menu applies at once). Everything else is KOReader's.
		if plugin:isPreviewEnabled()
			and plugin:isSmartHighlightEnabled()
			and not hl_self.clear_id
			and not hl_self.select_mode
			and hl_self.selected_text
			and hl_self.selected_text.text
			and isPhraseSelection(hl_self.selected_text.text) then
			-- Read before anything clears the hold timer.
			local long_final_hold = hl_self.long_hold_reached or plugin.hold_timer_started_at
				and getMonotonicSeconds() - plugin.hold_timer_started_at >= getLongHoldThresholdSeconds()
			if not long_final_hold then
				hl_self:_resetHoldTimer(true) -- as the original does first
				return plugin:createSmartHighlight(hl_self)
			end
			-- A very long final hold asks for KOReader's own highlight menu:
			-- keep its flag in step with our timing, so that it shows it.
			hl_self.long_hold_reached = true
		end
		return original_onHoldRelease(hl_self, ...)
	end

	highlight._floatingdictionary_holdrelease_patched = true
end

-- Silently turns a phrase (2+ word) selection into a plain KOReader
-- highlight when Smart Highlight is enabled -- see the check in
-- patchHoldRelease above, which is the only caller. No popup, card, or
-- dialog is shown; the reader just sees the selected text highlighted.
--
-- Deliberately calls ReaderHighlight:saveHighlight(true) directly rather
-- than showHighlightPrompt (used by the "Highlight" button elsewhere in
-- this file, see highlightSelection): saveHighlight(true) is the same
-- native, no-prompt entry point KOReader itself uses for a fully automatic
-- highlight, so the result -- style, color, opacity, PDF write-in, and
-- everything else driven by the user's current highlight settings -- is
-- identical to a manual highlight, with nothing shown on screen while it
-- happens.
--
-- hl_self.selected_text.pos0/pos1 are already populated at this point --
-- this runs directly inside ReaderHighlight's own onHoldRelease, from the
-- same selected_text KOReader just resolved for the hold-release gesture
-- itself -- so, unlike highlightSelection/addNoteForSelection elsewhere in
-- this file (which may run later, against a snapshotted/restored
-- selection), no highlightFromHoldPos() fallback is needed here.
function FloatingDictionary:createSmartHighlight(hl_self)
	if type(hl_self.saveHighlight) ~= "function" then
		logger.warn("FloatingDictionary: Smart Highlight unavailable (saveHighlight missing).")
		return true
	end

	-- Deferred by a tick, same as highlightSelection/addNoteForSelection
	-- elsewhere in this file: creating the highlight from inside the
	-- showDict/onHoldRelease callstack (itself invoked from deep inside the
	-- document engine's own event handling) can otherwise race with
	-- KOReader's own hold-release cleanup.
	UIManager:scheduleIn(0.05, function()
		local ok, err = pcall(function()
			hl_self:saveHighlight(true)

			-- Clears the transient selection overlay only -- the saved
			-- highlight annotation itself is independent of it and stays
			-- in the document, exactly as after a manual highlight.
			if type(hl_self.clear) == "function" then
				hl_self:clear()
			end
		end)

		if not ok then
			logger.warn("FloatingDictionary: Smart Highlight failed:", err)
		end
	end)

	return true
end

-- Shows the small menu, the "Highlight / Add Note" card for a phrase
-- selection, anchored to the screen edge opposite the dictionary definition
-- card (see shouldAnchorTop), so both can be visible together. Both buttons
-- call directly into this plugin's own existing highlightSelection/
-- addNoteForSelection helpers, which in turn call KOReader's native
-- ReaderHighlight:showHighlightPrompt / ReaderHighlight:addNote -- no
-- highlight/note logic of its own is reimplemented here.
--
-- dict_self is the ReaderDictionary instance showDict was called on (used
-- only to reach dismissLookupInfo / the shared highlight instance, exactly
-- like the rest of this file); dict_close_callback is whatever KOReader's
-- own lookup machinery expects to be invoked once whichever action the user
-- picks (Highlight/Add Note) is done with.
function FloatingDictionary:showFloatingActionMenuForSelection(dict_self, word, boxes, dict_close_callback, results)
	-- Snapshot the live selection now, same as the normal dictionary flow
	-- does a little further down showDict: by the time the user actually
	-- taps a button on this card, KOReader may already have cleared the
	-- live highlight.selected_text (e.g. once the dictionary popup below it
	-- opens/closes), so highlightSelection/addNoteForSelection restore from
	-- this snapshot via restoreSelection rather than relying on it still
	-- being live.
	local snapshot = self:rememberSelection(dict_self)

	-- Replace any action menu already on screen (e.g. from a previous
	-- selection) rather than stacking a second one.
	self:closeActionMenu()

	local plugin = self

	local lookup = {
		word = word,
		review_word = self:getResolvedLookupWord(word, results),
		selected = snapshot and snapshot.selected_text,
		results = results,
		boxes = boxes,
		dict_close_callback = dict_close_callback,
	}

	-- Buttons shown are entirely user-configurable (up to
	-- SMALL_MENU_MAX_BUTTONS, in the user's chosen order) -- see
	-- genSmallMenuButtonsMenu / getSmallMenuButtonIds. Every candidate is a
	-- native KOReader action; none of them are reimplemented here, this just
	-- wires each configured id to the plugin's existing handler.
	--
	-- results/boxes are threaded through to runSmallMenuAction so external
	-- plugin buttons (ext:* ids) can be dispatched correctly: without the
	-- full dict context available, an external button had no way to run its
	-- own callback here and would silently do nothing. Ids are also
	-- de-duplicated and re-capped at SMALL_MENU_MAX_BUTTONS on this side of
	-- the boundary (the settings menu already enforces it, but a saved
	-- table from an earlier version or a hand-edited setting must not be
	-- able to sneak past the real render path).
	local actions = {}
	local seen_ids = {}
	local function add_action(action_id)
		if seen_ids[action_id] then
			return
		end
		if #actions >= SMALL_MENU_MAX_BUTTONS then
			return
		end
		local spec = self:getActionById(action_id)
		if not spec then
			return
		end
		-- With "Show buttons from other plugins" off those buttons cannot be
		-- run (they are no longer discovered), so don't draw dead buttons.
		if spec.kind == "external_button" and not self:isShowExternalButtonsEnabled() then
			return
		end
		seen_ids[action_id] = true
		-- Buttons from other plugins show the user's own Button Text when one
		-- is set (see genSmallMenuButtonsMenu > Other plugins); only the
		-- visible text changes, never the id or the action it runs.
		local button_text = spec.short_label or spec.label
		if spec.kind == "external_button" then
			button_text = self:getSmallMenuCustomLabel(action_id) or button_text
		end
		table.insert(actions, {
			text = button_text,
			callback = function()
				plugin:runSmallMenuAction(action_id, dict_self, lookup)
			end,
		})
	end

	for _, action_id in ipairs(self:getSmallMenuButtonIds()) do
		add_action(action_id)
	end

	if #actions == 0 then
		return false
	end

	local popup = Card.SmallMenu:new({
		plugin = plugin,
		anchor_top = not shouldAnchorTop(boxes),
		boxes = boxes,
		popup_position_mode = plugin:getPopupPositionMode(),
		actions = actions,
		-- Same visual configuration the dictionary card itself reads --
		-- border thickness/color, font family, font size -- so both stay
		-- perfectly in sync with no separate settings of their own.
		style_id = self:getPopupStyle(),
		border_thickness = self:getPopupBorderThickness(),
		border_color = self:getPopupBorderColor(),
		font_size = self:getPopupFontSize(),
		close_callback = function()
			plugin.action_menu_popup = nil
		end,
	})

	self.action_menu_popup = popup

	pcall(function()
		FloatingDictAnim.animateShow(popup, false)
	end)

	return true
end

-- Dispatches a small-menu button tap to the plugin's existing native-action
-- handlers. Kept as one place so genSmallMenuButtonsMenu's ids and this
-- dispatch never drift apart, and so showFloatingActionMenuForSelection
-- above doesn't need one hardcoded closure per possible action.
--
-- action_id can come from any of the three sources the small menu is built
-- from (see genSmallMenuButtonsMenu): a plain text-button id from ACTIONS
-- (e.g. ACTION_WIKIPEDIA, ACTION_TRANSLATE, ACTION_VOCABULARY,
-- ACTION_SEARCH_BOOK), a small-menu-only id from SMALL_MENU_ACTIONS
-- ("sm_*"), or an external-plugin id ("ext:*"). This function must handle
-- all three -- previously it compared against SMALL_MENU_ACTION_WIKIPEDIA /
-- SMALL_MENU_ACTION_TRANSLATE / SMALL_MENU_ACTION_WORD_REVIEW /
-- SMALL_MENU_ACTION_SEARCH_BOOK constants which were never defined
-- anywhere (nil), so every one of those branches was dead code and the
-- small menu's Wikipedia/Translate/Save/Search taps silently did nothing
-- (the small menu just closed and the underlying dictionary popup was left
-- in a stale, half-active state -- the "stuck small menu" symptom).
function FloatingDictionary:runSmallMenuAction(action_id, dict_self, lookup)
	local word, results, dict_close_callback = lookup.word, lookup.results, lookup.dict_close_callback
	-- Wikipedia / Translate need a working connection, same as runAction
	-- above: don't close the small action menu until NetworkMgr:runWhenOnline
	-- confirms we're actually online, so declining the "connect to wifi?"
	-- prompt leaves the menu open instead of vanishing with nothing to show.
	if action_id == ACTION_WIKIPEDIA then
		local NetworkMgr = require("ui/network/manager")
		NetworkMgr:runWhenOnline(function()
			self:closeActionMenu()
			self:lookupWikipedia(dict_self, word, dict_close_callback)
		end)
		return true
	elseif action_id == ACTION_TRANSLATE then
		local NetworkMgr = require("ui/network/manager")
		NetworkMgr:runWhenOnline(function()
			self:closeActionMenu()
			-- Keep the selection/highlight state around: translating
			-- doesn't consume the selection, and the translation viewer is
			-- a separate popup layered on top, same reasoning as the
			-- footer's own ACTION_TRANSLATE handling in runAction.
			self:translateText(word)
		end)
		return true
	end

	-- External buttons registered by other dictionary plugins (ids of the
	-- form "ext:<key>"). Reuses the exact same discoverExternalButtons
	-- source "Other plugins" already uses -- no second detection path.
	if type(action_id) == "string" and action_id:sub(1, 4) == "ext:" then
		local action = self:getActionById(action_id)
		if not action or not action.ext_key then
			self:closeActionMenu()
			return true
		end
		local ext_specs = self:discoverExternalButtons(
			dict_self, word, results and results[1], 1, results, lookup.boxes, nil)
		local matched = false
		for _, candidate in ipairs(ext_specs) do
			if self:getExternalButtonKey(candidate) == action.ext_key then
				if self:isAssistantButtonId(candidate.id) then
					self:armAssistantHighlightCleanup(dict_self)
				end
				self:closeActionMenu()
				local ok, err = pcall(candidate.callback)
				if not ok then
					logger.warn("FloatingDictionary: external small-menu button failed:", err)
				end
				matched = true
				break
			end
		end
		if not matched then
			self:closeActionMenu()
		end
		return true
	end

	self:closeActionMenu()

	if action_id == ACTION_HIGHLIGHT then
		-- Do not clear the selection before highlighting -- ReaderHighlight
		-- needs the original selected_text/hold_pos to create the annotation.
		return self:highlightSelection(dict_self, dict_close_callback)
	elseif action_id == SMALL_MENU_ACTION_ADD_NOTE then
		return self:addNoteForSelection(dict_self, dict_close_callback)
	elseif action_id == ACTION_VOCABULARY then
		return self:addSelectionToWordReview(lookup.review_word, lookup.selected)
	elseif action_id == ACTION_SEARCH_BOOK then
		self:endLookup(dict_self, dict_close_callback)
		return self:showSearchDialog(self:getSearchText(word))
	end

	return true
end

-- The sentence in the book that a selected word stands in, and the word as it is
-- written there: Word Review shows them later.
function FloatingDictionary:getSelectionContext(selected)
	local document = self.ui and self.ui.document
	if not (selected and selected.text and selected.pos0 and selected.pos1
		and document and document.getSelectedWordContext) then
		return nil
	end

	local before, after = document:getSelectedWordContext(selected.text, 40, selected.pos0, selected.pos1, true)
	before, after = before or "", after or ""
	if before == "" and after == "" then
		return nil
	end
	if self.ui.paging then
		-- PDF and DjVu give words, without the spaces next to the selection.
		before, after = before .. " ", " " .. after
	end
	return TextUtil.sentence(before, selected.text, after, 300), selected.text
end

-- Manually saves one word, sending it to this book's Word Review list (see
-- wordreview.lua), the Vocabulary Builder plugin's own database (see
-- mirrorWordToVocabBuilder), or both, according to the user's configured
-- save destination (see FloatingDictionary:getSaveDestination above -- set
-- only via the settings menu, e.g. WordReview:genMenu's "Save destination"
-- entry, never asked interactively here). This is the ONLY save action
-- exposed anywhere in the UI (small menu's "Save" button, footer's "Save
-- for review" button); which store(s) it actually reaches depends solely on
-- that setting.
--
-- `selected` is KOReader's selected text when the word was selected in the book:
-- its sentence is saved with it. A word that was typed or picked in a definition
-- has none.
function FloatingDictionary:addSelectionToWordReview(word, selected)
	word = trim(word or "")
	if word == "" then
		return self:notify(_("Nothing to save."))
	end

	local destination = self:getSaveDestination()
	local want_word_review = destination ~= SAVE_DESTINATION_VOCAB_BUILDER
	local want_vocab_builder = destination ~= SAVE_DESTINATION_WORD_REVIEW

	local saved_to_word_review = false
	if want_word_review then
		local ok, result = pcall(function()
			-- Without the sentence, the word is still worth saving.
			local ok_context, context, context_word = pcall(self.getSelectionContext, self, selected)
			if not ok_context then
				logger.warn("FloatingDictionary: no context for the saved word:", context)
				context, context_word = nil, nil
			end
			return WordStore.add(self.ui, word, context, context_word)
		end)
		if not ok then
			logger.warn("FloatingDictionary: addSelectionToWordReview failed:", result)
		end
		saved_to_word_review = ok and result
	end

	-- An absent or failing Vocabulary Builder never turns a successful Word
	-- Review save into an error for the user.
	local saved_to_vocab_builder, has_it_already = false, false
	if want_vocab_builder then
		saved_to_vocab_builder, has_it_already = self:mirrorWordToVocabBuilder(word, selected)
	end

	if not saved_to_word_review and not saved_to_vocab_builder then
		return has_it_already or self:notify(_("Could not save word for review."))
	end

	-- A single combined notification, worded to match exactly what landed
	-- where, since from the user's point of view this is one save action.
	if saved_to_word_review and saved_to_vocab_builder then
		return self:notify(T(_("Added \"%1\" to Word Review and Vocabulary Builder."), word))
	elseif saved_to_vocab_builder and want_word_review then
		return self:notify(T(_("Added \"%1\" to Vocabulary Builder. Word Review could not save it."), word))
	elseif saved_to_vocab_builder then
		return self:notify(T(_("Added \"%1\" to Vocabulary Builder."), word))
	end

	return self:notify(T(_("Added \"%1\" to Word Review."), word))
end

-- "Add Note" counterpart to the existing highlightSelection above: restores
-- the snapshotted selection and calls straight into KOReader's own
-- ReaderHighlight:addNote, exactly the same native entry point the stock
-- "Highlight / Add Note / Search" prompt itself uses for its own "Add Note"
-- option, so note-taking behaves identically (same edit dialog, same
-- storage) whether it was reached from there or from this card.
function FloatingDictionary:addNoteForSelection(dict_self, dict_close_callback)
	local highlight = self:restoreSelection(dict_self)

	if not highlight then
		return self:notify(_("No selection to annotate."))
	end

	if not highlight.selected_text
		and highlight.hold_pos
		and type(highlight.highlightFromHoldPos) == "function" then
		pcall(function()
			highlight:highlightFromHoldPos()
		end)
	end

	if not (highlight.selected_text and highlight.selected_text.pos0 and highlight.selected_text.pos1) then
		return self:notify(_("No selection to annotate."))
	end

	if type(highlight.addNote) ~= "function" then
		return self:notify(_("No selection to annotate."))
	end

	-- Deferred by a tick, same as highlightSelection/lookupWikipedia
	-- elsewhere in this file: addNote paints its own dialog, and calling it
	-- synchronously from inside the showDict callstack (itself invoked from
	-- deep inside the document engine's own event handling) can otherwise
	-- race with KOReader's own hold-release cleanup.
	UIManager:scheduleIn(0.05, function()
		local ok, err = pcall(function()
			highlight:addNote()
		end)

		self.selection_snapshot = nil
		if dict_close_callback then
			pcall(dict_close_callback)
		end

		if not ok then
			logger.warn("FloatingDictionary: addNoteForSelection failed:", err)
		end
	end)

	return true
end

function FloatingDictionary:beginNativeDictionaryPopup(dict_close_callback)
	self.native_dict_popup_count = (self.native_dict_popup_count or 0) + 1
	self.native_dict_popup_active = true

	local plugin = self
	local closed = false

	return function(...)
		if not closed then
			closed = true
			plugin.native_dict_popup_count = math.max(0, (plugin.native_dict_popup_count or 1) - 1)
			plugin.native_dict_popup_active = plugin.native_dict_popup_count > 0
		end

		if dict_close_callback then
			return dict_close_callback(...)
		end
	end
end

function FloatingDictionary:resetNativeDictionaryPopupGuard()
	self.native_dict_popup_count = 0
	self.native_dict_popup_active = false
end

function FloatingDictionary:showOriginalDictionaryPopup(dict_self, word, results, boxes, link, dict_close_callback)
	if not self.original_showDict then
		return true
	end

	self.opening_original_popup = true
	local wrapped_close_callback = self:beginNativeDictionaryPopup(dict_close_callback)

	local ok, err = pcall(function()
		self.original_showDict(dict_self, word, results, boxes, link, wrapped_close_callback)
	end)

	self.opening_original_popup = false

	if not ok then
		self:resetNativeDictionaryPopupGuard()
		logger.warn("FloatingDictionary: failed to open original dictionary popup:", err)
	end

	return true
end

-- Reader interactions --------------------------------------------------------

function FloatingDictionary:clearOriginalHighlight(dict_self)
	-- Not dict_self.highlight: KOReader drops that reference when a
	-- cross-reference is followed, while the word is still marked in the book.
	local highlight = self.ui and self.ui.highlight
	if highlight then
		-- KOReader only forgets the selection while this is set.
		highlight.hold_pos = highlight.hold_pos or highlight.selected_text
		pcall(highlight.clear, highlight)
	end
	if dict_self then
		dict_self.highlight = nil
	end
end

function FloatingDictionary:getInterfaceFontSize()
	return Screen:scaleBySize(self:getPopupFontSize())
end

function FloatingDictionary:getSearchText(word, result)
	result = result or {}
	local text = word or result.word or ""

	if type(text) == "table" then
		text = text.text or text.word or ""
	end

	text = tostring(text or "")

	if util and util.stripPunctuation then
		local ok, stripped = pcall(function()
			return util.stripPunctuation(text)
		end)

		if ok and stripped and stripped ~= "" then
			text = stripped
		end
	end

	return trim(text)
end

function FloatingDictionary:showSearchDialog(search_text)
	search_text = trim(search_text)
	if search_text == "" then
		return true
	end

	local function openSearchInput()
		if self.ui and self.ui.search and type(self.ui.search.onShowFulltextSearchInput) == "function" then
			local ok, err = pcall(function()
				self.ui.search:onShowFulltextSearchInput(search_text)
			end)
			if ok then
				return true
			end
			logger.warn("FloatingDictionary: direct search input failed:", err)
		end

		if self.ui and self.ui.handleEvent then
			local ok, err = pcall(function()
				self.ui:handleEvent(Event:new("ShowFulltextSearchInput", search_text))
			end)
			if ok then
				return true
			end
			logger.warn("FloatingDictionary: search input event failed:", err)
		end

		if self.ui and self.ui.search and type(self.ui.search.searchText) == "function" then
			local ok, err = pcall(function()
				self.ui.search:searchText(search_text)
			end)
			if ok then
				return true
			end
			logger.warn("FloatingDictionary: direct search execution failed:", err)
		end

		if self.ui and self.ui.handleEvent then
			local ok, err = pcall(function()
				self.ui:handleEvent(Event:new("ShowSearchDialog", search_text, 0, false, true))
			end)
			if not ok then
				logger.warn("FloatingDictionary: search dialog fallback failed:", err)
			end
		end

		return true
	end

	local ok = pcall(function()
		UIManager:scheduleIn(0.05, openSearchInput)
	end)

	if not ok then
		openSearchInput()
	end

	return true
end


function FloatingDictionary:getActiveHighlight(dict_self)
	-- Depending on the KOReader path that opened the dictionary, the active
	-- ReaderHighlight instance may be stored on ReaderDictionary or only on
	-- the reader UI. Prefer an instance that still has a live selection.
	local candidates = {}
	if dict_self and dict_self.highlight then
		table.insert(candidates, dict_self.highlight)
	end
	if self.ui and self.ui.highlight then
		table.insert(candidates, self.ui.highlight)
	end
	if dict_self and dict_self.ui and dict_self.ui.highlight then
		table.insert(candidates, dict_self.ui.highlight)
	end

	local fallback
	for _, highlight in ipairs(candidates) do
		if highlight then
			if highlight.selected_text or highlight.hold_pos then
				return highlight
			end

			if not fallback
				and (type(highlight.showHighlightPrompt) == "function"
					or type(highlight.lookupWikipedia) == "function") then
				fallback = highlight
			end
		end
	end

	return fallback
end

function FloatingDictionary:rememberSelection(dict_self)
	local highlight = self:getActiveHighlight(dict_self)
	if not highlight then
		self.selection_snapshot = nil
		return nil
	end

	-- In the dictionary-on-single-word flow, KOReader may later clear the
	-- live selection when the dictionary lookup UI is dismissed. Store a copy
	-- now so the configurable Highlight action can restore it when pressed.
	if not highlight.selected_text
		and highlight.hold_pos
		and type(highlight.highlightFromHoldPos) == "function" then
		pcall(function()
			highlight:highlightFromHoldPos()
		end)
	end

	self.selection_snapshot = {
		highlight = highlight,
		selected_text = copyTable(highlight.selected_text),
		hold_pos = copyTable(highlight.hold_pos),
		selected_link = copyTable(highlight.selected_link),
		is_word_selection = highlight.is_word_selection,
	}

	return self.selection_snapshot
end

function FloatingDictionary:restoreSelection(dict_self)
	local snapshot = self.selection_snapshot
	local highlight = snapshot and snapshot.highlight or self:getActiveHighlight(dict_self)

	if not highlight then
		return nil
	end

	if snapshot then
		if snapshot.selected_text then
			highlight.selected_text = copyTable(snapshot.selected_text)
		end
		if snapshot.hold_pos then
			highlight.hold_pos = copyTable(snapshot.hold_pos)
		end
		if snapshot.selected_link then
			highlight.selected_link = copyTable(snapshot.selected_link)
		end

		-- The original lookup may have been a single-word dictionary lookup.
		-- For the highlight action we need to treat the restored selection as a
		-- highlightable text selection, not as another dictionary lookup trigger.
		highlight.is_word_selection = false
	end

	if not highlight.selected_text
		and highlight.hold_pos
		and type(highlight.highlightFromHoldPos) == "function" then
		pcall(function()
			highlight:highlightFromHoldPos()
		end)
	end

	return highlight
end

function FloatingDictionary:notify(message)
	UIManager:show(Notification:new({ text = message }))
	return true
end

function FloatingDictionary:highlightSelection(dict_self, dict_close_callback)
	local highlight = self:restoreSelection(dict_self)

	if not highlight then
		return self:notify(_("No selection to highlight."))
	end

	if not highlight.selected_text
		and highlight.hold_pos
		and type(highlight.highlightFromHoldPos) == "function" then
		pcall(function()
			highlight:highlightFromHoldPos()
		end)
	end

	if not (highlight.selected_text and highlight.selected_text.pos0 and highlight.selected_text.pos1) then
		return self:notify(_("No selection to highlight."))
	end

	UIManager:scheduleIn(0.05, function()
		local ok, err = pcall(function()
			if type(highlight.showHighlightPrompt) == "function" then
				highlight:showHighlightPrompt(function(...)
					self.selection_snapshot = nil
					if dict_close_callback then
						pcall(dict_close_callback, ...)
					end
				end)
			elseif type(highlight.saveHighlight) == "function" then
				local index = highlight:saveHighlight(true)
				if type(highlight.clear) == "function" then
					highlight:clear()
				end
				self.selection_snapshot = nil
				if dict_close_callback then
					pcall(dict_close_callback, index)
				end
			end
		end)

		if not ok then
			logger.warn("FloatingDictionary: highlight action failed:", err)
		end
	end)

	return true
end

-- Opens the Wikipedia articles found for the card's word. KOReader calls the
-- function given with its LookupWikipedia event when they are closed: the word
-- stays marked in the book until then.
function FloatingDictionary:lookupWikipedia(dict_self, search_text, dict_close_callback)
	local function finish()
		-- With the small menu the card is still open, and ends the lookup itself.
		if #self.popup_stack == 0 then
			self:endLookup(dict_self, dict_close_callback)
		end
	end

	search_text = trim(search_text)
	if search_text ~= "" and self.ui and self.ui.wikipedia then
		local highlight = self:restoreSelection(dict_self)
		local selected = highlight and highlight.selected_text
		self.ui:handleEvent(Event:new("LookupWikipedia",
			search_text, false, selected and selected.sboxes, false, nil, finish))
		-- KOReader v2024.11 does not take the function yet.
		local info = debug.getinfo(self.ui.wikipedia.onLookupWikipedia, "u")
		if info and info.nparams < 7 then
			finish()
		end
		return true
	end

	finish()
	return self:notify(_("No selection to look up."))
end

-- Translates the looked-up word/phrase using KOReader's own built-in
-- translator (frontend/ui/translator.lua). This is a core module present in
-- every KOReader install -- not a separate plugin file -- so there is
-- nothing extra to import: it already knows the user's configured source/
-- target languages (Settings > Dictionary/Translation > Translate settings,
-- the same menu the stock "Translate" button in the original dictionary
-- popup uses), and shows its results in KOReader's own translation viewer
-- popup layered on top of this one.
function FloatingDictionary:translateText(search_text)
	search_text = trim(search_text)
	if search_text == "" then
		return self:notify(_("No text to translate."))
	end

	local ok, err = pcall(function()
		local Translator = require("ui/translator")
		-- (text, detailed_view, source_lang, target_lang, from_highlight, index)
		-- Leaving source/target nil makes it fall back to the user's saved
		-- translator_from_language / translator_to_language settings.
		Translator:showTranslation(search_text, true, nil, nil, false)
	end)

	if not ok then
		logger.warn("FloatingDictionary: translate action failed:", err)
		return self:notify(_("Could not translate this word."))
	end

	return true
end

-- Best-effort discovery of buttons that other installed plugins would add to
-- the *original* dictionary popup via KOReader's "DictButtonsReady" event
-- (the same core event plugins/vocabbuilder.koplugin and xray.koplugin use;
-- see frontend/ui/widget/dictquicklookup.lua, where the real DictQuickLookup
-- fires: self.ui:handleEvent(Event:new("DictButtonsReady", self, buttons))
-- with `self` being the fully-built popup widget itself).
--
-- Since we never construct the real popup, we fire this event ourselves with
-- a stand-in object that mirrors the *real* field set DictQuickLookup has at
-- that point in its lifecycle:
--   - word          : original lookup word (set by ReaderDictionary:showDict)
--   - lookupword    : headword of the *currently shown* result
--                      (real code: self.lookupword = self.results[index].word)
--   - dictionary    : name of the currently shown dictionary
--                      (real code: self.dictionary = self.results[index].dict)
--   - lang          : language of the currently shown result
--   - dict_index    : index of the currently shown result
--   - ui/highlight/dialog/results/word_boxes/selected_link/is_wiki
--                    : same fields ReaderDictionary:showDict passes into
--                      DictQuickLookup:new{...}
-- Any handler reaching for a field we still don't provide fails silently
-- (caught below) instead of crashing the reader.
-- include_hidden = true is used by the settings menu: returns every button
-- regardless of the show/hide choices (and ignores show_func), so each can be
-- toggled individually.
function FloatingDictionary:discoverExternalButtons(dict_self, word, result, result_index, results, boxes, link, include_hidden)
	if not include_hidden and not self:isShowExternalButtonsEnabled() then
		return {}
	end

	if not (self.ui and self.ui.handleEvent) then
		return {}
	end

	result = result or {}

	-- Harmless stand-in for the real ButtonTable widget. Covers third-party
	-- callbacks that poke at self.button_table (e.g. to refresh a button's
	-- label) without crashing them.
	local dummy_button = {
		setText = function() end,
		refresh = function() end,
		enable = function() end,
		disable = function() end,
	}
	local fake_button_table = {
		button_by_id = {},
		getButtonById = function() return dummy_button end,
	}

	local fake_popup = {
		ui = self.ui,
		dialog = dict_self and dict_self.dialog,
		highlight = dict_self and dict_self.highlight,

		word = word,
		lookupword = result.word or word,
		results = results,
		word_boxes = boxes,
		selected_link = link,
		is_wiki = false,

		dict_index = result_index or 1,
		dictionary = result.dict,
		lang = result.lang,

		button_table = fake_button_table,

		-- Dummy close methods, mirroring the no-op button_table stand-in
		-- above: some plugin callbacks (via either registration path) poke
		-- at the popup's own close/onClose/closeWidget after acting, and
		-- fake_popup never gets shown or torn down for real.
		close = function() end,
		onClose = function() end,
		closeWidget = function() end,
	}

	local discovered = {}
	local seen_ids = {}

	-- 1. Harvest buttons registered via the modern addToDictButtons API
	-- (e.g. X-Ray on newer KOReader versions). Iterated in a stable
	-- (sorted) order since pairs() over a plain table has no guaranteed
	-- order, so button placement doesn't shuffle between lookups.
	--
	-- KOReader instantiates plugins in alphabetical path order, so plugins
	-- sorted before this one (e.g. assistant.koplugin) call
	-- addToDictButtons *before* our wrapper is installed and are never seen
	-- by it. ReaderDictionary keeps every registered spec in _dict_buttons
	-- (this is what the native popup reads), so read that table directly
	-- and use the wrapper's table only as a fallback.
	local modern_specs = {}
	for id, spec in pairs(modern_plugin_buttons_shared) do
		modern_specs[id] = spec
	end
	local native_specs = self.ui and self.ui.dictionary and self.ui.dictionary._dict_buttons
	if type(native_specs) == "table" then
		for id, spec in pairs(native_specs) do
			if type(spec) == "table" then
				modern_specs[id] = spec
			end
		end
	end

	local modern_ids = {}
	for id in pairs(modern_specs) do
		table.insert(modern_ids, id)
	end
	table.sort(modern_ids)

	for _, id in ipairs(modern_ids) do
		local spec = modern_specs[id]

		local should_show = true
		if not include_hidden and type(spec.show_func) == "function" then
			local ok_show, res = pcall(spec.show_func, fake_popup)
			should_show = ok_show and res
		end

		if should_show
			and spec.id ~= ACTION_VOCABULARY
			and type(spec.callback) == "function" then
			local btn_text = spec.text or "?"
			if type(spec.text_func) == "function" then
				local ok_text, res = pcall(spec.text_func, fake_popup)
				if ok_text and res then
					btn_text = res
				end
			end

			table.insert(discovered, {
				id = spec.id,
				menu_text = spec.menu_text,
				text = btn_text,
				icon = spec.icon,
				callback = function()
					return spec.callback(fake_popup)
				end,
			})
			if spec.id then
				seen_ids[spec.id] = true
			end
		end
	end

	-- 2. Harvest legacy buttons via the "DictButtonsReady" event (e.g.
	-- WordReference, older-style plugins).
	local button_rows = {}

	local ok, err = pcall(function()
		self.ui:handleEvent(Event:new("DictButtonsReady", fake_popup, button_rows))
	end)

	if not ok then
		logger.warn("FloatingDictionary: DictButtonsReady discovery failed:", err)
		return discovered
	end

	for _, row in ipairs(button_rows) do
		if type(row) == "table" then
			for _, spec in ipairs(row) do
				-- Skip the vocabulary button: we already surface it as a
				-- first-class, icon-capable action above. Also skip any id
				-- already harvested via addToDictButtons above, in case a
				-- plugin registers through both APIs at once.
				if type(spec) == "table"
					and spec.id ~= ACTION_VOCABULARY
					and type(spec.callback) == "function"
					and not (spec.id and seen_ids[spec.id]) then
					table.insert(discovered, spec)
					if spec.id then
						seen_ids[spec.id] = true
					end
				end
			end
		end
	end

	return discovered
end

-- `lookup` is the card's step in cascade_history, `result` the entry it shows.
function FloatingDictionary:runAction(action_id, dict_self, search_text, lookup, result)
	local dict_close_callback = lookup.dict_close_callback
	-- The card that triggered this was already closed by onActionButton;
	-- any cards still stacked underneath it are no longer needed either,
	-- since choosing an action (Highlight, Wikipedia, Search, ...) ends the
	-- whole lookup session. Their own dict_close_callbacks are skipped since
	-- dict_close_callback (this action's own) is about to run instead.
	local function proceed()
		self:closeAllCards(false)

		if action_id == ACTION_HIGHLIGHT then
			-- Do not clear the selection before highlighting. ReaderHighlight
			-- needs the original selected_text/hold_pos to create the
			-- annotation.
			return self:highlightSelection(dict_self, dict_close_callback)
		elseif action_id == ACTION_WIKIPEDIA then
			return self:lookupWikipedia(dict_self, search_text, dict_close_callback)
		elseif action_id == ACTION_VOCABULARY then
			self:addSelectionToWordReview(self:getWordToSave(search_text, result), lookup.selected)
			self:endLookup(dict_self, dict_close_callback)
			return true
		elseif action_id == ACTION_TRANSLATE then
			self:endLookup(dict_self, dict_close_callback)
			return self:translateText(search_text)
		end

		-- Default: fulltext search in the book.
		self:endLookup(dict_self, dict_close_callback)
		return self:showSearchDialog(search_text)
	end

	-- Wikipedia and Translate are the only two actions here that need a
	-- working connection. Gate them behind NetworkMgr:runWhenOnline so the
	-- card (and any cards stacked under it) is only closed once the lookup
	-- can actually happen. If wifi is off and the user says "no" to the
	-- "connect to wifi?" prompt NetworkMgr shows, `proceed` above is simply
	-- never called -- so this card stays open with the word still selected,
	-- instead of closing while leaving the word marked with no dictionary
	-- popup to show for it.
	if action_id == ACTION_WIKIPEDIA or action_id == ACTION_TRANSLATE then
		local NetworkMgr = require("ui/network/manager")
		NetworkMgr:runWhenOnline(proceed)
		return true
	end

	return proceed()
end

-- Preview construction -------------------------------------------------------

function FloatingDictionary:buildPreviewPayload(word, result, result_index, result_count)
	result = result or {}

	-- Match the popup's typeface to whatever font the currently open book
	-- is using, instead of a fixed UI font (same approach as xray_ui.lua) —
	-- unless the user picked an explicit override in the Font tab, which
	-- always wins.
	local doc_font_family = self:getFontFamilyOverride() or Card.getFontFamily(self)
	local popup_font_size = self:getPopupFontSize()
	-- The chosen popup font size also scales the footer buttons (icon size,
	-- row height, and text-fallback font) by the same ratio as the text, so
	-- the whole preview grows/shrinks together instead of the buttons
	-- staying a fixed size.
	local button_scale = popup_font_size / Card.FONT_SIZE
	local button_face = Card.getFontFace(self, popup_font_size)
	local button_icon_size = Screen:scaleBySize(24 * button_scale)
	local button_row_height = Screen:scaleBySize(46 * button_scale)

	local style_id = self:getPopupStyle()

	local shown_word = CardHtml.truncateHeaderText(result.word or word or _("Dictionary"))
	local dict_name = result.dict or _("Dictionary")
	local definition_html
	local css
	local face_css, face = Card.getFontCss(doc_font_family)

	if result.no_result then
		dict_name = _("Dictionary")
		definition_html = "<p>" .. CardHtml.escape(_("No definition found.")) .. "</p>"
		css = CardHtml.getBaseCss(face_css, face, style_id)
	elseif CardHtml.hasCss(result) then
		definition_html = CardHtml.fromDictionaryWithCss(result.definition)
		css = CardHtml.getDictionaryCss(result, face_css, face, style_id, G_reader_settings:nilOrTrue("dict_justify"))
	else
		local definition = result.definition
		if definition == nil or definition == "" then
			definition = "<p>" .. CardHtml.escape(_("No definition.")) .. "</p>"
		end
		definition_html = CardHtml.fromDictionary(definition)
		css = CardHtml.getBaseCss(face_css, face, style_id)
	end

	-- Kobo's reference popup puts the "word · n/m" counter on the headword's
	-- own line (never appended to the dictionary name), and shows the
	-- dictionary name alone, on its own line, with no counter and no bullet.
	-- Classic keeps its previous behavior (counter appended to dict_name)
	-- unchanged.
	local word_counter_suffix = ""
	if not result.no_result and result_count and result_count > 1 then
		if style_id == Card.STYLE_KOBO or style_id == Card.STYLE_KINDLE then
			word_counter_suffix = string.format(" \xC2\xB7 %d/%d", result_index or 1, result_count)
		else
			dict_name = string.format("%s · %d/%d", dict_name, result_index or 1, result_count)
		end
	end

	-- The word/dictionary-name/separator HTML fragments are always the same
	-- three pieces regardless of style -- only their *order* differs: Kobo's
	-- reference layout keeps the headword up top but shows the dictionary
	-- name at the very end, after the definition, instead of right below
	-- the word. This is the only style-dependent branch in this function;
	-- shown_word/dict_name/definition_html/css above are computed exactly
	-- once, identically, for every style.
	-- Kindle only: pull the entry's own leading pronunciation (if any) out
	-- of the body so it can be shown next to the headword instead of
	-- repeated inside the definition.
	local pron_text
	if style_id == Card.STYLE_KINDLE then
		local function stripTags(fragment)
			local text = tostring(fragment or ""):gsub("<[^>]+>", "")
			text = text:gsub("&nbsp;", " "):gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
			return trim(text)
		end

		local function classListHasPron(classes)
			return tostring(classes or ""):find("%f[%a]pron%f[%A]") ~= nil
		end

		local function extractLeadingPronunciation(html)
			html = tostring(html or "")
			-- Only scans the opening stretch of the entry: the
			-- pronunciation always sits immediately after the headword,
			-- never deep inside the definition, so this can never
			-- accidentally pull a later, unrelated "pron"-classed fragment
			-- (e.g. inside a usage example) out of the body.
			local head = html:sub(1, 400)
			local pos = 1
			while true do
				local tag_s, tag_e, classes = head:find('<span[^>]-class%s*=%s*"([^"]*)"[^>]*>', pos)
				if not tag_s then
					return nil, html
				end
				if classListHasPron(classes) then
					local close_s = head:find("</span>", tag_e + 1, true)
					if not close_s then
						return nil, html
					end
					local close_e = close_s + 6 -- #"</span>" - 1
					local text = stripTags(head:sub(tag_e + 1, close_s - 1))
					if text == "" then
						return nil, html
					end
					local rest = html:sub(1, tag_s - 1) .. html:sub(close_e + 1)
					return text, rest
				end
				pos = tag_e + 1
			end
		end

		pron_text, definition_html = extractLeadingPronunciation(definition_html)
	end

	local word_pron_html = ""
	if pron_text then
		word_pron_html = '<span class="floatingdictionary-word-pron">' .. CardHtml.escape(pron_text) .. "</span>"
	end

	local word_html
	if (style_id == Card.STYLE_KOBO or style_id == Card.STYLE_KINDLE) and word_counter_suffix ~= "" then
		word_html = '<div class="floatingdictionary-word">' .. CardHtml.escape(shown_word) .. word_pron_html
			.. '<span class="floatingdictionary-word-counter">' .. CardHtml.escape(word_counter_suffix) .. "</span></div>"
	else
		word_html = '<div class="floatingdictionary-word">' .. CardHtml.escape(shown_word) .. word_pron_html .. "</div>"
	end
	local meta_html = '<div class="floatingdictionary-meta">' .. CardHtml.escape(dict_name) .. "</div>"
	local separator_html = '<div class="floatingdictionary-separator"></div>'
	-- Kindle only: wrap the (otherwise unstyled, dictionary-supplied)
	-- definition markup in a class the header CSS above can target, so the
	-- "whole body italic, source citation at the very end" look applies no
	-- matter what raw HTML a given dictionary's entry happens to contain.
	local body_html = definition_html
	if style_id == Card.STYLE_KINDLE then
		body_html = '<div class="floatingdictionary-body">' .. definition_html .. "</div>"
	end

	local html_body
	if style_id == Card.STYLE_KOBO then
		html_body = table.concat({
			word_html,
			separator_html,
			definition_html,
			meta_html,
		}, "\n")
	elseif style_id == Card.STYLE_KINDLE then
		html_body = table.concat({
			word_html,
			separator_html,
			body_html,
			meta_html,
		}, "\n")
	else
		html_body = table.concat({
			word_html,
			meta_html,
			separator_html,
			definition_html,
		}, "\n")
	end

	return {
		html_body = html_body,
		css = css,
		html_resource_directory = result.dictionary_resource_directory,
		button_face = button_face,
		button_icon_size = button_icon_size,
		button_row_height = button_row_height,
		style_id = style_id,
	}
end

local function getResultCount(results)
	if type(results) ~= "table" then
		return 0
	end
	return #results
end

-- The usable answers of a lookup, in the order the card pages through them: by
-- the rank of their dictionary (see getDictionaryRankMap) and, within one
-- dictionary, the entry for the word itself before entries that only list it as
-- a synonym ("the" also leads to "jukes, the").
local function buildPreviewResults(results, word, rank_map)
	local preview_results = {}

	if type(results) ~= "table" then
		return preview_results
	end

	local folded_word = TextUtil.foldCase(word)
	for index, result in ipairs(results) do
		-- "No result" placeholders would only add empty pages.
		if not result.no_result then
			table.insert(preview_results, {
				result = result,
				source_index = index,
				rank = rank_map and rank_map[result.dict] or math.huge,
				closeness = (result.word == word and 0)
					or (TextUtil.foldCase(result.word) == folded_word and 1)
					or 2,
			})
		end
	end
	table.sort(preview_results, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.closeness ~= b.closeness then
			return a.closeness < b.closeness
		end
		return a.source_index < b.source_index
	end)

	-- When no dictionary matched, keep a single placeholder preview so the user
	-- can still use the left action or open the original dictionary popup.
	if #preview_results == 0 and results[1] then
		table.insert(preview_results, {
			result = results[1],
			source_index = 1,
		})
	end

	return preview_results
end

-- Whether an entry is about the word that was looked up. When no dictionary has
-- it, sdcv answers with words that look like it: another form of it in many
-- languages ("sensato" for "sensata"), or just another word ("river" for "ripe").
function FloatingDictionary:isSameWord(word, result)
	if result.no_result then
		return false
	elseif result.is_similar_word == false or TextUtil.sameBeginning(word, result.word) then
		return true
	elseif result.is_similar_word == nil then
		-- Not known: sdcv answered alone, as FastDict is off.
		local headword = TextUtil.foldCase(result.word)
		for _, form in ipairs(engine_mod.similar_forms(word)) do
			if headword == TextUtil.foldCase(form) then
				return true
			end
		end
	end
	return false
end

-- The word to save for a lookup: the headword of its entry ("river" for
-- "rivers"), so that a review finds the same entry again; the word itself when
-- the entry is about another word.
function FloatingDictionary:getWordToSave(word, result)
	word = self:getSearchText(word)
	local headword = result and result.word and self:isSameWord(word, result) and self:getSearchText(result.word)
	return headword and headword ~= "" and headword or word
end

-- The same for a whole lookup: from the entry that the card shows first.
function FloatingDictionary:getResolvedLookupWord(word, results)
	local entries = buildPreviewResults(results, word, self:getDictionaryRankMap())
	return self:getWordToSave(word, entries[1] and entries[1].result)
end

local function normalizeResultIndex(index, count)
	if not count or count <= 0 then
		return 1
	end

	index = tonumber(index) or 1

	if index < 1 then
		return count
	elseif index > count then
		return 1
	end

	return index
end

local function reorderResultsFromIndex(results, index)
	local count = getResultCount(results)
	if count <= 1 or index == 1 then
		return results
	end

	local reordered = {}
	for i = index, count do
		table.insert(reordered, results[i])
	end
	for i = 1, index - 1 do
		table.insert(reordered, results[i])
	end
	return reordered
end

-- Entry point called by the patched ReaderDictionary:showDict, for *every*
-- lookup: the original one triggered by selecting/holding text in the book,
-- and any follow-up triggered by tapping a cross-reference link inside a
-- definition we're already showing (KOReader routes both through the same
-- showDict call; the follow-up case is recognizable because `link` is set
-- and a cascade is already in progress). We only decide here whether this
-- is a new root lookup or a continuation of the current cascade; the actual
-- popup construction lives in renderCascadeFrame() so a breadcrumb tap can
-- reuse it without re-running this decision.
function FloatingDictionary:showPreview(dict_self, word, results, boxes, link, dict_close_callback)
	-- Cascading is always on: any follow-up lookup stacks on top of the
	-- previous one instead of just replacing it.
	local is_cascade_step = self.pending_cascade_step and #self.cascade_history > 0
	self.pending_cascade_step = false

	-- A word picked inside an open definition has no selection boxes of its
	-- own, and a link's box is relative to the definition, not the screen.
	-- Reuse the previous card's boxes so the new one keeps exactly the
	-- position the user's settings gave it.
	local selected = self.selection_snapshot and self.selection_snapshot.selected_text
	if is_cascade_step then
		selected = nil -- in the book, but it is another word
		local previous = self.cascade_history[#self.cascade_history]
		if previous and previous.boxes then
			boxes = previous.boxes
		end
	end

	local frame = {
		word = word,
		results = results,
		boxes = boxes,
		link = link,
		selected = selected,
		dict_close_callback = dict_close_callback,
	}

	if is_cascade_step then
		-- Continuing an existing cascade: this new card stacks *on top of*
		-- the one currently shown, which stays open underneath it (renderCascadeFrame
		-- pushes rather than replaces). Don't touch popup_stack here.
		table.insert(self.cascade_history, frame)

		-- Depth cap: rather than growing forever, slide the window forward
		-- by dropping the oldest (bottom-most, most hidden) card.
		if #self.cascade_history > CASCADE_MAX_DEPTH then
			table.remove(self.cascade_history, 1)
			local dropped = table.remove(self.popup_stack, 1)
			if dropped then
				pcall(function()
					UIManager:close(dropped)
				end)
			end
		end
	else
		-- Brand new (non-cascaded) lookup: close the whole stack and start
		-- (or restart) the trail fresh. Its own selection boxes decide
		-- top/bottom anchoring for the whole session.
		self:closeAllCards()
		self.cascade_history = { frame }
		self.cascade_anchor_top = shouldAnchorTop(boxes)
	end

	self.cascade_dict_self = dict_self

	return self:renderCascadeFrame()
end

-- Fired by a popup's onHoldReleaseText when the user selects a word inside an
-- already-open definition. Routes through the same ui:handleEvent("LookupWord")
-- path KOReader's own text selection uses, so it reuses stock sdcv/wiki lookup
-- logic; the patched showDict then picks up the result. pending_cascade_step
-- tells showPreview to push this as a new cascade frame instead of treating it
-- as a fresh root lookup that would wipe the stack.
function FloatingDictionary:lookupSelectedWord(dict_self, text)
	if not text or text == "" then
		return true
	end
	dict_self = dict_self or (self.ui and self.ui.dictionary)
	if not dict_self or type(dict_self.onLookupWord) ~= "function" then
		return true
	end

	local highlight = self.ui and self.ui.highlight

	-- onLookupWord's signature has changed across KOReader versions:
	--   older: (word, box, highlight, link)
	--   newer: (word, is_sane, box, highlight, link, dict_close_callback)
	-- debug.getinfo tells us how many declared params this build has (the
	-- colon-defined method includes an implicit leading `self`), so we call
	-- with the matching shape instead of guessing and risking a double fire.
	local nparams
	local info_ok, info = pcall(debug.getinfo, dict_self.onLookupWord, "u")
	if info_ok and info then
		nparams = info.nparams
	end
	logger.dbg("FloatingDictionary: lookupSelectedWord text=", text, "nparams=", nparams)

	self.pending_cascade_step = true
	local ok, err
	if nparams and nparams >= 6 then
		ok, err = pcall(function()
			dict_self:onLookupWord(text, false, nil, highlight, nil)
		end)
	else
		ok, err = pcall(function()
			dict_self:onLookupWord(text, nil, highlight, nil)
		end)
	end
	if not ok then
		logger.warn("FloatingDictionary: onLookupWord failed:", err)
		self.pending_cascade_step = false
	end

	return true
end

-- A cross-reference tapped in a definition. KOReader looks it up in the
-- dictionary it came from; the flag makes showPreview stack the answer on the
-- open card, like a word selected in the definition.
function FloatingDictionary:followDictionaryLink(dict_self, dictionary, link)
	if dict_self and dict_self.onHtmlDictionaryLinkTapped then
		self.pending_cascade_step = true
		dict_self:onHtmlDictionaryLinkTapped(dictionary, link)
	end
	return true
end

-- Tapping a non-current breadcrumb word: close every card cascaded after it,
-- then re-render that card. The target may or may not still be alive
-- underneath (it survives unless it was dropped by the CASCADE_MAX_DEPTH
-- limit), so this always explicitly re-renders it instead of assuming it's
-- already showing. Tapping the current (bold, last) word is a no-op.
function FloatingDictionary:onBreadcrumbSelect(index)
	if type(index) ~= "number" or index < 1 or index >= #self.cascade_history then
		return true
	end

	while #self.cascade_history > index do
		self:closeStackTop()
	end

	return self:renderCascadeFrame(true)
end

-- Builds and shows a new card for whatever was just pushed onto (or is now
-- the tail of) self.cascade_history, stacking it on top of any earlier
-- cascade cards -- which stay open underneath, untouched. Pure rendering
-- for that one new card: does not itself touch earlier stack entries.
function FloatingDictionary:renderCascadeFrame(open_forward)
	if open_forward == nil then
		open_forward = false
	end
	local depth = #self.cascade_history
	local top = self.cascade_history[depth]
	if not top then
		return true
	end

	local dict_self = self.cascade_dict_self
	local word, results, boxes, link, dict_close_callback =
		top.word, top.results, top.boxes, top.link, top.dict_close_callback

	local preview_results = buildPreviewResults(
		results,
		word,
		self:getDictionaryRankMap()
	)
	local anchor_top = self.cascade_anchor_top
	local preview_count = #preview_results

	if preview_count <= 0 then
		return true
	end

	-- Only from the 2nd step onward.
	local breadcrumb_labels = nil
	if depth > 1 then
		breadcrumb_labels = {}
		for _, cascade_frame in ipairs(self.cascade_history) do
			table.insert(breadcrumb_labels, cascade_frame.word or "")
		end
	end

	local popup
	local opened_full_popup = false
	local current_index = 1
	local stack_had_this_frame = false

	-- Replaces *this* card in place (same cascade level: paging between
	-- dictionary results, changing font size, etc.) -- not a stack push.
	-- On the very first call for this frame, `popup` is still nil, so this
	-- is a no-op and the card below ends up freshly pushed further down.
	local function closeCurrentPopup()
		if popup then
			pcall(function()
				UIManager:close(popup)
			end)
			local stack = self.popup_stack
			if stack[#stack] == popup then
				table.remove(stack)
			end
			popup = nil
		end
	end

	-- Visually hides every other card currently in popup_stack (older cascade
	-- steps) *without* touching cascade_history: that list is the sole source
	-- of truth for the breadcrumb trail and for what gets rebuilt when the
	-- user taps a breadcrumb word or navigates back, so it's left completely
	-- untouched here. This only closes the on-screen widgets so that, now
	-- that cards can be shorter than the configured max height (dynamic
	-- popup height), a short new card never leaves an older, differently
	-- sized card peeking out from behind it.
	--
	-- Since onBreadcrumbSelect / renderCascadeFrame always rebuild the target
	-- card from cascade_history rather than assuming it's still alive
	-- underneath, hiding these older widgets here is safe: going back via the
	-- breadcrumb re-renders that step fresh instead of depending on it having
	-- stayed open.
	local function hideOlderStackCards()
		local stack = self.popup_stack
		if not stack then
			return
		end
		for i = #stack, 1, -1 do
			local old_popup = stack[i]
			pcall(function()
				UIManager:close(old_popup)
			end)
			table.remove(stack, i)
		end
	end

	local function openFullPopup(index)
		opened_full_popup = true
		-- Escalating to the full native dictionary window ends the whole
		-- cascade: close every stacked card (this one and any older ones
		-- still underneath it). Their dict_close_callbacks are skipped;
		-- this frame's own dict_close_callback is handed off below instead.
		self:closeAllCards(false)
		popup = nil

		local preview_index = normalizeResultIndex(index or current_index, preview_count)
		local source_index = preview_results[preview_index] and preview_results[preview_index].source_index or 1
		local selected_results = reorderResultsFromIndex(results, source_index)
		self.cascade_history = {}
		return self:showOriginalDictionaryPopup(dict_self, word, selected_results, boxes, link, dict_close_callback)
	end

	-- Fired by the card's own tap-outside/swipe/Back dismissal. Pops just
	-- this one card; if there's a cascade card underneath, it's simply left
	-- showing (already alive, nothing to rebuild). Only ends the whole
	-- session (clearing highlight/selection) if this was the last card.
	local function closePreview()
		if not opened_full_popup then
			self:popCard()
		end
		return true
	end

	local function showResult(index)
		current_index = normalizeResultIndex(index, preview_count)
		local preview_entry = preview_results[current_index] or preview_results[1] or {}
		local result = preview_entry.result or {}
		local search_text = self:getSearchText(word, result)
		local preview_payload = self:buildPreviewPayload(word, result, current_index, preview_count)

		-- Kindle style only: the fixed "Dictionary | <buttons>" tab row from the
		-- reference screenshot -- see Card.kindle_tabs and
		-- :makeKindleTabsRow above.
		--
		-- "Dictionary" is always the first tab. Right after it, on the very same
		-- row, come the buttons the user marked as shown (text buttons and
		-- buttons from other plugins alike), in exactly the order the user
		-- configured. Hidden buttons never appear, and each button appears
		-- once: none of them is repeated in the footer below.
		--
		-- Resolves an external-plugin action (kind "external_button") to a
		-- function that runs it, or nil when the plugin's button isn't
		-- available for this lookup. Shared by the Kindle tab row and the
		-- regular footer so an external button is wired up exactly the same
		-- way in both places.
		local external_specs
		local function getExternalCallback(action)
			external_specs = external_specs
				or self:discoverExternalButtons(dict_self, word, result, current_index, results, boxes, link)
			for _, candidate in ipairs(external_specs) do
				if self:getExternalButtonKey(candidate) == action.ext_key then
					return function()
						return self:runExternalButtonCallback(dict_self, candidate)
					end
				end
			end
			return nil
		end

		-- After a typed lookup there is nothing to highlight in the book.
		local nothing_selected = not (self.selection_snapshot and self.selection_snapshot.selected_text)

		local kindle_style = (preview_payload.style_id == Card.STYLE_KINDLE)
		-- Under Kindle the button row is ALWAYS the tab row next to
		-- "Dictionary" -- also while the cascade breadcrumb is showing
		-- (the popup draws the breadcrumb above it), so the buttons never
		-- fall back to the bottom section.
		local kindle_tabs_shown = kindle_style
		local kindle_tabs = nil
		if kindle_tabs_shown then
			kindle_tabs = {
				{ label = _("Dictionary"), active = true },
			}
			-- getVisibleActions() already returns every shown button in the
			-- exact order the user configured (text buttons and external
			-- plugin buttons interleaved as they set them). Nothing is
			-- reordered here: Dictionary first, then that order as-is.
			for _, action in ipairs(self:getVisibleActions()) do
				-- The user's own Button Text wins over the default name.
				local tab_label = self:getActionCustomLabel(action.id) or action.label
				if action.id == ACTION_HIGHLIGHT and nothing_selected then
					-- no tab
				elseif not action.kind then
					local tab_action_id = action.id
					table.insert(kindle_tabs, {
						label = tab_label,
						callback = function()
							return self:runAction(
								tab_action_id, dict_self, search_text, top, result)
						end,
					})
				elseif action.kind == "external_button" then
					local ext_callback = getExternalCallback(action)
					if ext_callback then
						table.insert(kindle_tabs, {
							label = tab_label,
							callback = function()
								-- Same as a footer button tap: close this card,
								-- then run the plugin's own callback.
								if popup then
									UIManager:close(popup)
								end
								return ext_callback()
							end,
						})
					end
					-- Nav arrows (prev/next) are the only kind that stays
					-- on the footer.
				end
			end
		end

		local action_specs = {}
		for _, action in ipairs(self:getVisibleActions()) do
			-- Kindle: text buttons AND external-plugin buttons already show
			-- on the tab row next to "Dictionary"; they are never duplicated
			-- down here. Only the prev/next arrows stay on the footer.
			if kindle_tabs_shown and (not action.kind or action.kind == "external_button") then
				-- skip
			elseif action.kind == "nav_prev" then
				local spec = self:getActionIconSpec(action.id)
				spec.disabled = preview_count <= 1
				table.insert(action_specs, {
					spec = spec,
					callback = function()
						if preview_count > 1 then
							return showResult(current_index - 1)
						end
					end,
				})
			elseif action.kind == "nav_next" then
				local spec = self:getActionIconSpec(action.id)
				spec.disabled = preview_count <= 1
				table.insert(action_specs, {
					spec = spec,
					callback = function()
						if preview_count > 1 then
							return showResult(current_index + 1)
						end
					end,
				})
			elseif action.kind == "external_button" then
				local ext_callback = getExternalCallback(action)
				if ext_callback then
					table.insert(action_specs, {
						spec = self:getActionIconSpec(action.id),
						callback = ext_callback,
					})
				end
			else
				local spec = self:getActionIconSpec(action.id)
				spec.disabled = action.id == ACTION_HIGHLIGHT and nothing_selected
				table.insert(action_specs, {
					spec = spec,
					-- Told to onActionButton below so it can hold off closing
					-- this card until NetworkMgr:runWhenOnline confirms the
					-- lookup can actually happen (see runAction).
					needs_network = (action.id == ACTION_WIKIPEDIA or action.id == ACTION_TRANSLATE) or nil,
					callback = function()
						return self:runAction(action.id, dict_self, search_text, top, result)
					end,
				})
			end
		end

		closeCurrentPopup()

		popup = Card:new({
			html_body = preview_payload.html_body,
			css = preview_payload.css,
			html_resource_directory = preview_payload.html_resource_directory,
			button_face = preview_payload.button_face,
			button_icon_size = preview_payload.button_icon_size,
			button_row_height = preview_payload.button_row_height,
			style_id = preview_payload.style_id,
			card_height_ratio = self:getCardHeightRatio(),
			border_thickness = self:getPopupBorderThickness(),
			border_color = self:getPopupBorderColor(),
			doc_font_size = self:getInterfaceFontSize(),
			dialog = dict_self and dict_self.dialog,
			result_count = preview_count,
			anchor_top = anchor_top,
			boxes = boxes,
			popup_position_mode = self:getPopupPositionMode(),
			breadcrumb_labels = breadcrumb_labels,
			breadcrumb_callback = function(index)
				return self:onBreadcrumbSelect(index)
			end,
			kindle_tabs = kindle_tabs,
			lookup_word_callback = function(text)
				return self:lookupSelectedWord(dict_self, text)
			end,
			hold_outside_callback = function(ges)
				return self:restartSelection(ges)
			end,
			link_tapped_callback = function(html_link)
				return self:followDictionaryLink(dict_self, result.dict, html_link)
			end,
			actions = action_specs,
			open_callback = function()
				return openFullPopup(current_index)
			end,
			prev_callback = function()
				return showResult(current_index - 1)
			end,
			next_callback = function()
				return showResult(current_index + 1)
			end,
			close_preview_callback = closePreview,
		})

		local is_new_card = not stack_had_this_frame
		stack_had_this_frame = true

		if is_new_card then
			-- This is a brand new cascade step (a fresh lookup pushed on top,
			-- or the target card after a breadcrumb tap): hide every other
			-- card still sitting in popup_stack first, so this new card is
			-- always the only one visible on screen. Their data stays intact
			-- in cascade_history, so the breadcrumb trail and "go back" both
			-- keep working exactly as before -- only the stale on-screen
			-- widgets (which, with dynamic popup height, could otherwise peek
			-- out from behind a shorter new card) are removed.
			hideOlderStackCards()
		end

		table.insert(self.popup_stack, popup)
		self.current_popup = popup
		if is_new_card then
			-- Brand new card for this cascade frame: left-to-right when it's
			-- a fresh cascade step (root lookup or selecting a word), or
			-- right-to-left when it's re-rendered after going back via the
			-- breadcrumb.
			FloatingDictAnim.animateShow(popup, open_forward)
		else
			-- Same cascade level being redrawn in place (paging results,
			-- font size change, etc.): no transition, just show.
			UIManager:show(popup)
		end

		-- UIManager:show always inserts a new (non-modal) widget on top of
		-- every other non-modal widget already in the window stack -- so
		-- the dictionary card just (re)shown above would otherwise end up
		-- ABOVE the small menu whenever the
		-- card is rebuilt after the menu was already showing (e.g. paging
		-- to another dictionary's result via swipe). That silently buried
		-- the action menu underneath the new card: its buttons stopped
		-- receiving taps at all, and a tap landing where they used to be
		-- instead hit the dictionary card's own "tap outside my card"
		-- handling, closing the whole session (both boxes at once) instead
		-- of running the button's action. Re-showing the action menu right
		-- after moves it back to the top of the stack, restoring the
		-- intended order (dictionary card, action menu on top of it) with
		-- no visual change since it doesn't move or repaint differently.
		self:keepActionMenuOnTop()

		return true
	end

	return showResult(1)
end

-- Backwards-compatible alias for older local edits/references.
FloatingDictionary.showFootnotePreview = FloatingDictionary.showPreview

-- =============================================================================
-- Word review ("Palabra recordada")
-- =============================================================================
--
-- Shows one word from the current book's own lookup history (see
-- wordreview.lua) using the exact same floating popup as a normal lookup --
-- same dictionaries, same order, same max-height/scroll behavior -- but:
--   * no breadcrumb/cascade navigation (this isn't part of any lookup trail)
--   * a left-aligned title identifying it as a review
--   * this lookup itself is never recorded into the history (it would
--     otherwise inflate the reviewed word's own count every time it's shown)
--
-- Entirely independent of cascade_history/popup_stack/cascade_dict_self:
-- a review card is deliberately its own, self-contained little session, so
-- it can never interfere with (or be interfered with by) an in-progress
-- cascade of real lookups, and closing it never needs to touch that state.
function FloatingDictionary:showReviewPopup(word, results)
	local preview_results = buildPreviewResults(
		results,
		word,
		self:getDictionaryRankMap()
	)
	local preview_count = #preview_results
	if preview_count <= 0 then
		return true
	end

	-- Every review card ever shown (e.g. one left over from opening the
	-- book, plus a new one from waking up right after) is tracked in this
	-- single shared stack on self, exactly like the normal lookup's
	-- popup_stack -- so a brand new review popup can hide the previous one
	-- instead of stacking visibly on top of it, and a tap-outside on
	-- whichever one is topmost can tear down the *entire* stack in one go,
	-- leaving nothing behind. Created lazily so existing instances (from
	-- before this stack existed) still work.
	self.review_popup_stack = self.review_popup_stack or {}

	local review_popup
	local current_index = 1

	-- A brand new review card (e.g. one triggered by waking from sleep)
	-- must not stack visibly on top of a previous, still-open one (e.g.
	-- from opening the book) -- it should simply replace it, the same way
	-- a fresh non-cascaded lookup replaces the whole normal popup_stack.
	-- Closing them here, upfront, means only ever one review widget is
	-- actually on screen at a time.
	local function closePreviousReviewCards()
		while #self.review_popup_stack > 0 do
			local old_popup = table.remove(self.review_popup_stack)
			pcall(function()
				UIManager:close(old_popup)
			end)
		end
	end
	closePreviousReviewCards()

	-- Closes and removes just this card's own widget from the shared stack,
	-- without touching any other review card that might also be in it.
	local function closeReviewPopup()
		if review_popup then
			pcall(function()
				UIManager:close(review_popup)
			end)
			for i, p in ipairs(self.review_popup_stack) do
				if p == review_popup then
					table.remove(self.review_popup_stack, i)
					break
				end
			end
			review_popup = nil
		end
	end

	-- Closes and removes every review card currently in the shared stack,
	-- bottom to top -- used on tap-outside so the whole trail of review
	-- popups disappears at once, exactly like the normal dictionary
	-- popup's tap-outside closes its entire popup_stack. Also exposed on
	-- self so onSuspend/destroy (which have no other reference to any of
	-- these cards, since they're deliberately kept outside
	-- popup_stack/cascade_history) can still find and close them all when
	-- the device goes to sleep or the plugin is torn down.
	local function closeAllReviewPopups()
		while #self.review_popup_stack > 0 do
			local popup = table.remove(self.review_popup_stack)
			pcall(function()
				UIManager:close(popup)
			end)
		end
		review_popup = nil
	end
	self.close_review_popup = closeAllReviewPopups

	local function showReviewResult(index)
		current_index = normalizeResultIndex(index, preview_count)
		local preview_entry = preview_results[current_index] or preview_results[1] or {}
		local result = preview_entry.result or {}
		local preview_payload = self:buildPreviewPayload(word, result, current_index, preview_count)

		-- Only paging and font-size actions are offered here: every other
		-- action (highlight, add to vocabulary, translate, search-in-book,
		-- external dictionary buttons) is built around a real text
		-- selection/dict_self context from an actual lookup, which a review
		-- card -- deliberately triggered on book open, with no selection
		-- involved -- never has. Rather than risk a broken or misleading
		-- action, the review card's footer simply doesn't offer them.
		local action_specs = {}
		for _, action in ipairs(self:getVisibleActions()) do
			if action.kind == "nav_prev" then
				local spec = self:getActionIconSpec(action.id)
				spec.disabled = preview_count <= 1
				table.insert(action_specs, {
					spec = spec,
					callback = function()
						if preview_count > 1 then
							return showReviewResult(current_index - 1)
						end
					end,
				})
			elseif action.kind == "nav_next" then
				local spec = self:getActionIconSpec(action.id)
				spec.disabled = preview_count <= 1
				table.insert(action_specs, {
					spec = spec,
					callback = function()
						if preview_count > 1 then
							return showReviewResult(current_index + 1)
						end
					end,
				})
			end
		end

		closeReviewPopup()

		review_popup = Card:new({
			html_body = preview_payload.html_body,
			css = preview_payload.css,
			html_resource_directory = preview_payload.html_resource_directory,
			button_face = preview_payload.button_face,
			button_icon_size = preview_payload.button_icon_size,
			button_row_height = preview_payload.button_row_height,
			style_id = preview_payload.style_id,
			card_height_ratio = self:getCardHeightRatio(),
			border_thickness = self:getPopupBorderThickness(),
			border_color = self:getPopupBorderColor(),
			doc_font_size = self:getInterfaceFontSize(),
			dialog = nil,
			result_count = preview_count,
			anchor_top = false,
			center_on_screen = true,
			custom_title = _("Word to review"),
			actions = action_specs,
			hold_outside_callback = function(ges)
				return self:restartSelection(ges)
			end,
			open_callback = nil,
			prev_callback = function()
				return showReviewResult(current_index - 1)
			end,
			next_callback = function()
				return showReviewResult(current_index + 1)
			end,
			close_preview_callback = function()
				-- Tap-outside must behave exactly like the normal dictionary
				-- popup: it closes the *entire* stack of currently open
				-- review cards (self.review_popup_stack), leaving nothing
				-- visible, rather than only the topmost one. Going through
				-- self.close_review_popup here -- instead of closing just
				-- this card's own widget -- guarantees every review popup
				-- the plugin currently knows about is torn down together, so
				-- none can survive a tap-outside and stay stuck on screen
				-- swallowing taps for the rest of the session.
				if self.close_review_popup then
					pcall(self.close_review_popup)
				else
					closeReviewPopup()
				end
				return true
			end,
		})

		-- Track this card in the shared stack so a later review popup (e.g.
		-- from the next resume) can close it before showing itself, and so
		-- a tap-outside on any review card closes this one too.
		table.insert(self.review_popup_stack, review_popup)

		-- The real, normal-lookup popup always gets a live dialog widget
		-- here (dialog = dict_self.dialog), because ScrollHtmlWidget/
		-- HtmlBoxWidget uses that reference internally whenever a swipe
		-- (change dictionary) or a scroll/pan (long definitions) triggers
		-- one of its own redraw/dirty calls. The review popup has no
		-- dict_self at all (it isn't triggered by a real lookup), so it was
		-- built with dialog = nil; ScrollHtmlWidget reaching into that nil
		-- reference during exactly those two gestures -- swipe between
		-- dictionaries, or pan/scroll a long definition -- is what crashed
		-- the whole reader. See Card:init() in card.lua, which
		-- now falls back to using the popup itself as the dialog whenever
		-- none was supplied, so the html widget is built with a valid,
		-- always-live reference from the start instead of nil.

		UIManager:show(review_popup)
		return true
	end

	return showReviewResult(1)
end

-- =============================================================================
-- FastDict: instant (in-process) dictionary lookups.
--
-- Hooks ReaderDictionary.rawSdcv -- a layer *below* the showDict patch this
-- plugin already installs above -- and answers lookups with the in-process
-- StarDict engine (engine.lua/stardict.lua/dictzip.lua). Special query syntax,
-- dictionaries in a format it cannot read, words that no dictionary has (sdcv
-- then looks for similar ones) and any engine error go to the original sdcv
-- code path, so the showDict patch above always sees the same kind of results,
-- from whichever path produced them.
--
-- Kept as its own clearly-delimited section so it can be read/maintained
-- independently of the popup/rendering code above: nothing in this section
-- touches popup_stack, cascade state, or any display-mode logic, and
-- nothing above this line depends on FastDict being present.
-- =============================================================================

-- Shared across FloatingDictionary instances (a new instance is created per
-- document, but the rawSdcv hook -- like the showDict one above -- must
-- only ever be installed once per app run).
local fastdict_shared = {
	engine = nil,
	orig_rawSdcv = nil,
	session_disabled = false,
}

function FloatingDictionary:isFastDictEnabled()
	return G_reader_settings:nilOrTrue(SETTING_FASTDICT_ENABLED)
end

function FloatingDictionary:setFastDictEnabled(enabled)
	G_reader_settings:saveSetting(SETTING_FASTDICT_ENABLED, enabled and true or false)
	fastdict_shared.session_disabled = false
end

-- The engine, which reads the same folders as KOReader's own lookup: the
-- dictionaries, and a sibling "_ext" folder for those of lower priority.
function FloatingDictionary:getFastDictEngine(rd)
	if not fastdict_shared.engine then
		local cache_dir = DataStorage:getDataDir() .. "/cache"
		util.makePath(cache_dir)
		fastdict_shared.engine = engine_mod.new({
			dict_dirs = { rd.data_dir, rd.data_dir .. "_ext" },
			cache_dir = cache_dir,
		})
	end
	return fastdict_shared.engine
end

-- Notes on each entry whether its word is another one that sdcv only found
-- similar to words[index]; `known` holds the entries for the word itself.
local function markSimilarWords(results, known)
	for index, entries in ipairs(results or {}) do
		local is_known = {}
		for _, entry in ipairs(known and known[index] or {}) do
			is_known[entry.dict .. "\n" .. entry.word] = true
		end
		for _, entry in ipairs(entries) do
			entry.is_similar_word = known ~= nil and not is_known[entry.dict .. "\n" .. entry.word]
		end
	end
end

-- Adds what sdcv finds in the dictionaries that FastDict cannot read. sdcv is
-- not left to look for similar words here: it would do so although another
-- dictionary has the word. So it gets all the forms of each word, and every
-- dictionary answers with the first one it knows, like FastDict's do.
local function addSdcvResults(sdcv, found, words, dict_names, unread, similar, progress_msg)
	local queries, word_index = {}, {}
	for index, word in ipairs(words) do
		local forms = similar and engine_mod.similar_forms(word) or {}
		table.insert(forms, 1, word)
		for _, form in ipairs(forms) do
			table.insert(queries, form)
			word_index[#queries] = index
		end
	end

	local cancelled, answers = sdcv(queries, unread, false, progress_msg)
	local answered_by = {}
	for query_index, entries in ipairs(answers or {}) do
		local index = word_index[query_index]
		for _, entry in ipairs(index and entries or {}) do
			local key = index .. "\n" .. entry.dict
			answered_by[key] = answered_by[key] or query_index
			if answered_by[key] == query_index then
				table.insert(found[index], entry)
			end
		end
	end

	-- Back into the order in which the dictionaries were asked for.
	for index, entries in ipairs(dict_names and found or {}) do
		local ordered, seen = {}, {}
		for _, name in ipairs(dict_names) do
			for _, entry in ipairs(entries) do
				if entry.dict == name and not seen[name] then
					table.insert(ordered, entry)
				end
			end
			seen[name] = true
		end
		found[index] = ordered
	end
	return cancelled
end

-- Installs the rawSdcv hook exactly once per app run (idempotent, like
-- patchDictionary above), regardless of how many FloatingDictionary
-- instances get init()ed across documents.
function FloatingDictionary:patchFastDict()
	if fastdict_shared.orig_rawSdcv then
		return
	end

	local ReaderDictionary = self.ui and self.ui.dictionary and self.ui.dictionary.class
	if not ReaderDictionary then
		-- Fall back to requiring the module directly: works whether or not
		-- self.ui.dictionary exposes its own class table.
		local ok, mod = pcall(require, "apps/reader/modules/readerdictionary")
		if not ok or not mod then
			logger.warn("FastDict: ReaderDictionary module not available, instant lookups disabled.")
			return
		end
		ReaderDictionary = mod
	end

	if type(ReaderDictionary.rawSdcv) ~= "function" then
		logger.warn("FastDict: ReaderDictionary.rawSdcv not found, instant lookups disabled.")
		return
	end
	fastdict_shared.orig_rawSdcv = ReaderDictionary.rawSdcv
	local plugin = self

	ReaderDictionary.rawSdcv = function(rd, words, dict_names, fuzzy_search, lookup_progress_msg)
		local function sdcv(...)
			return fastdict_shared.orig_rawSdcv(rd, ...)
		end

		local found, unread
		if plugin:isFastDictEnabled() and not fastdict_shared.session_disabled then
			local ok, results, more = pcall(function()
				return plugin:getFastDictEngine(rd):lookup_words(words, dict_names, fuzzy_search)
			end)
			if not ok then
				logger.warn("FastDict: engine error, disabled for this session:", results)
				fastdict_shared.session_disabled = true
			elseif results then
				found, unread = results, more
			else
				logger.dbg("FastDict: deferring to sdcv:", more)
			end
		end
		if not found then
			local cancelled, results = sdcv(words, dict_names, fuzzy_search, lookup_progress_msg)
			-- A pattern such as "riv*" asked for whatever it found.
			if not fuzzy_search or engine_mod.is_special_query(words[1] or "") then
				markSimilarWords(results)
			end
			return cancelled, results
		end

		local cancelled = #unread > 0 and addSdcvResults(
			sdcv, found, words, dict_names, unread, fuzzy_search, lookup_progress_msg)
		markSimilarWords(found)
		local all_found = true
		for _, entries in ipairs(found) do
			all_found = all_found and #entries > 0
		end
		if cancelled or all_found or not fuzzy_search then
			return cancelled, found
		end

		-- No dictionary has the word: sdcv looks for words that are like it.
		local results
		cancelled, results = sdcv(words, dict_names, true, lookup_progress_msg)
		markSimilarWords(results, found)
		return cancelled, results
	end
end

-- Builds (or rebuilds) the sidecar offset caches for every installed
-- dictionary. Runs on UIManager:nextTick so the "building…" InfoMessage
-- actually gets painted before the (potentially slow, first-run-only) scan
-- blocks the UI thread.
function FloatingDictionary:buildFastDictCaches(rebuild)
	local rd = self.ui and self.ui.dictionary
	if not rd then
		return
	end
	local info = InfoMessage:new({ text = _("FastDict: building dictionary index caches…") })
	UIManager:show(info)
	UIManager:forceRePaint()
	UIManager:nextTick(function()
		local t0 = os.clock()
		-- pcall so an unexpected error can never leave the "building…"
		-- message stuck on screen.
		local ok_call, ok, err = pcall(function()
			local engine = self:getFastDictEngine(rd)
			if rebuild then
				return engine:rebuild_all()
			end
			return engine:build_all()
		end)
		if not ok_call then
			ok, err = nil, ok
		end
		UIManager:close(info)
		if ok then
			UIManager:show(InfoMessage:new({
				text = T(_("FastDict: caches ready (%1 s)."),
					string.format("%.1f", os.clock() - t0)),
			}))
		else
			UIManager:show(InfoMessage:new({
				text = T(_("FastDict: cache build failed: %1"), tostring(err)),
			}))
		end
	end)
end

-- Radio-free (independent) submenu for FastDict, nested under "Floating
-- Dictionary" in the KOReader menu: FastDict is a lookup-speed optimization
-- layered underneath the popup/display-mode features above it, not another
-- exclusive display mode, so it gets its own toggle rather than joining the
-- Display mode radio group.
function FloatingDictionary:genFastDictMenu()
	return {
		{
			text = _("Enable instant lookups"),
			checked_func = function()
				return self:isFastDictEnabled()
			end,
			callback = function()
				self:setFastDictEnabled(not self:isFastDictEnabled())
			end,
		},
		{
			text = _("Build index caches now"),
			callback = function()
				self:buildFastDictCaches(false)
			end,
		},
		{
			text = _("Rebuild index caches"),
			callback = function()
				self:buildFastDictCaches(true)
			end,
			separator = true,
		},
		{
			text_func = function()
				if fastdict_shared.session_disabled then
					return _("Status: error — using sdcv (see log)")
				end
				if not fastdict_shared.engine then
					return _("Status: idle (loads on first lookup)")
				end
				local n_ok, n_bad = 0, 0
				for _, s in ipairs(fastdict_shared.engine:status()) do
					if s.supported then
						n_ok = n_ok + 1
					else
						n_bad = n_bad + 1
					end
				end
				return T(_("Status: %1 dictionaries via FastDict, %2 via sdcv"), n_ok, n_bad)
			end,
			keep_menu_open = true,
			callback = function() end,
		},
	}
end

return FloatingDictionary