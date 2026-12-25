local Device = require("device")
local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local datetime = require("datetime")
local DictQuickLookup = require("ui/widget/dictquicklookup")
local Dispatcher = require("dispatcher")
local FontList = require("fontlist")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local Size = require("ui/size")
local SpinWidget = require("ui/widget/spinwidget")
local TextWidget = require("ui/widget/textwidget")
local Event = require("ui/event")
local util = require("util")
local T = require("ffi/util").template
local time = require("ui/time")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local Notification = require("ui/widget/notification")
local userpatch = require("userpatch")
-- The plugin's own modules. KOReader keeps the modules of all plugins in one
-- list, by name, and others have an "updater" or an "l10n" too: ours are loaded
-- without looking at theirs, and theirs are put back afterwards.
local L10n, TextUtil, CardHtml, Card, EntryMenu, LookupHelp, PluginButtons, Arrange, HighlightStyles, Icons, Updater, About, WordStore, WordReview, engine_mod
do
	local names = { "l10n", "textutil", "cardhtml", "card", "entrymenu", "lookuphelp", "pluginbuttons", "arrange", "highlightstyles", "dictzip", "stardict", "engine", "updater", "floatingdictionary_about", "floatingdictionary_icons", "wordstore", "wordexport", "wordscreens", "wordreview" }
	local others = {}
	for _, name in ipairs(names) do
		others[name], package.loaded[name] = package.loaded[name], nil
	end
	L10n = require("l10n")
	TextUtil = require("textutil")
	-- The dictionary card and the small menu, and the page that shows an entry.
	CardHtml = require("cardhtml")
	Card = require("card")
	-- The entries of a look-up in a list, and what to do without a dictionary.
	EntryMenu = require("entrymenu")
	LookupHelp = require("lookuphelp")
	-- The buttons that other plugins add to KOReader's dictionary window.
	PluginButtons = require("pluginbuttons")
	-- The lists of the settings that the reader puts in order.
	Arrange = require("arrange")
	-- The extra highlight styles, their settings and their menu.
	HighlightStyles = require("highlightstyles")
	-- The icons for the buttons, ours and the reader's.
	Icons = require("floatingdictionary_icons")
	-- Checks GitHub Releases for a newer version and installs it.
	Updater = require("updater")
	-- The page about the plugin and the reader who created it.
	About = require("floatingdictionary_about")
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

local SETTING_ANIMATIONS_ENABLED = "floatingdictionary_animations_enabled"

-- There is a new FloatingDictionary instance for every book, but the patches to
-- KOReader's dictionary are installed once per run of KOReader. What they need is
-- kept here, see patchFastDict().
local fastdict_shared = {
	engine = nil,
	orig_rawSdcv = nil,
	session_disabled = false,
	no_look_alikes = false, -- during a look-up that has no use for words that are only spelt like the one asked for
}

-- KOReader's page-turn animation, for the card. Some Kindles draw it, and a user patch can teach it to other devices.
local FloatingDictAnim = {}

function FloatingDictAnim.isPossible()
	return Device.canDoSwipeAnimation ~= nil and Device:canDoSwipeAnimation()
end

-- On, unless the reader has switched it off.
function FloatingDictAnim.isEnabled()
	return FloatingDictAnim.isPossible() and G_reader_settings:nilOrTrue(SETTING_ANIMATIONS_ENABLED)
end

-- The next refresh of the screen is animated: from left to right (forward) or from right to left.
local function animateNextRefresh(forward)
	if FloatingDictAnim.isEnabled() then
		Screen:setSwipeDirection(forward)
		Screen:setSwipeAnimations(true)
	end
end

function FloatingDictAnim.animateShow(widget, forward)
	animateNextRefresh(forward)
	UIManager:show(widget)
end

function FloatingDictAnim.animateClose(widget, forward)
	animateNextRefresh(forward)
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
	is_doc_only = false, -- the file browser gets a short menu, see addToMainMenu()
})

-- Settings --------------------------------------------------------------------

-- The card, and the small menu with the buttons beside a word that was selected.
-- Each of the two can be used without the other.
local SETTING_ENABLED = "floatingdictionary_enabled"
local SETTING_SMALL_MENU_ENABLED = "floatingdictionary_small_menu_enabled"
-- Highlights several words at once instead of asking what to do with them, see
-- patchHoldRelease().
local SETTING_SMART_HIGHLIGHT_ENABLED = "floatingdictionary_smart_highlight_enabled"
-- FastDict answers look-ups inside KOReader, see patchFastDict(). What it cannot
-- answer goes to sdcv as before.
local SETTING_FASTDICT_ENABLED = "floatingdictionary_fastdict_enabled"

-- The buttons of the card: { [id] = false } for hidden ones, the ids in their
-- order, and the reader's own texts and icons by id. An icon is the name of a file
-- in the folder below, and hides the text as long as the file is there.
local SETTING_VISIBLE_ACTIONS = "floatingdictionary_visible_actions"
local SETTING_ACTIONS_ORDER = "floatingdictionary_actions_order"
local SETTING_ACTION_CUSTOM_LABELS = "floatingdictionary_action_custom_labels"
local SETTING_ACTION_CUSTOM_ICONS = "floatingdictionary_action_custom_icons"
local SETTING_SHOW_EXTERNAL_BUTTONS = "floatingdictionary_show_external_buttons"
-- The ids of the buttons of the small menu, in their order.
local SETTING_SMALL_MENU_BUTTONS = "floatingdictionary_smallmenu_buttons"
-- The names of the dictionaries, the preferred one first.
local SETTING_DICTIONARY_ORDER = "floatingdictionary_dictionary_order"

-- The most that the card may take of the height of the screen.
local SETTING_CARD_HEIGHT_RATIO = "floatingdictionary_card_height_ratio"
local PANEL_MAX_HEIGHT_RATIO = 0.38
local CARD_HEIGHT_RATIO_MIN = 0.20
local CARD_HEIGHT_RATIO_MAX = 0.70
local SETTING_POPUP_BORDER_THICKNESS = "floatingdictionary_popup_border_thickness"
local POPUP_BORDER_THICKNESS_DEFAULT = Size.border.thin
local POPUP_BORDER_THICKNESS_MIN = 0
local POPUP_BORDER_THICKNESS_MAX = 10
local SETTING_POPUP_BORDER_DARKNESS = "floatingdictionary_popup_border_darkness"
local POPUP_BORDER_DARKNESS_DEFAULT = 1.0
local POPUP_BORDER_DARKNESS_MIN = 0.0
local POPUP_BORDER_DARKNESS_MAX = 1.0
-- Whether the card stands right beside the word, or always at the edge of the
-- screen. The small menu is always beside the word.
local SETTING_POPUP_POSITION_MODE = "floatingdictionary_popup_position_mode"
local POPUP_POSITION_NEAR_WORD = "near_word"
local POPUP_POSITION_SCREEN_EDGE = "screen_edge"
local VALID_POPUP_POSITION_MODES = {
	[POPUP_POSITION_NEAR_WORD] = true,
	[POPUP_POSITION_SCREEN_EDGE] = true,
}
-- The name of a font for the card. Without one, it has the font of the book.
local SETTING_FONT_FAMILY = "floatingdictionary_font_family"
local SETTING_POPUP_FONT_SIZE = "floatingdictionary_popup_font_size"
-- The sizes for the text of the card. The buttons grow with it.
local POPUP_FONT_SIZES = { 12, 16, 20, 22, 24, 26, 28, 30, 34, 38, 44 }

local ACTION_HIGHLIGHT = "highlight"
local ACTION_SEARCH_BOOK = "search_book"
local ACTION_WIKIPEDIA = "wikipedia"
local ACTION_VOCABULARY = "vocabulary"
local ACTION_TRANSLATE = "translate"
local ACTION_NAV_PREV = "nav_prev"
local ACTION_NAV_NEXT = "nav_next"
local ACTION_EXTERNAL = "external_plugins"

-- Order here is also the default order buttons are drawn in the footer.
-- "kind" marks the entries that are no text buttons: the arrows, and
-- ACTION_EXTERNAL, the place where the buttons of other plugins go.
-- ACTION_VOCABULARY is "Save": see saveWord(). For the names see nameActions().
local ACTIONS = {
	{ id = ACTION_NAV_PREV, kind = "nav_prev" },
	{ id = ACTION_HIGHLIGHT },
	{ id = ACTION_SEARCH_BOOK },
	{ id = ACTION_WIKIPEDIA },
	{ id = ACTION_VOCABULARY },
	{ id = ACTION_TRANSLATE },
	{ id = ACTION_EXTERNAL, kind = "external" },
	{ id = ACTION_NAV_NEXT, kind = "nav_next" },
}

local ACTION_BY_ID = {}
for _, action in ipairs(ACTIONS) do
	ACTION_BY_ID[action.id] = action
end

-- The small menu has the text buttons of the card, those of other plugins, and
-- one of its own: Add Note.
local SMALL_MENU_ACTION_ADD_NOTE = "sm_add_note"
-- What the others were called up to version 6.1.1 (false: that version was the last to have them).
local OLD_SMALL_MENU_IDS = {
	sm_highlight = ACTION_HIGHLIGHT,
	sm_word_review = ACTION_VOCABULARY,
	sm_wikipedia = ACTION_WIKIPEDIA,
	sm_translate = ACTION_TRANSLATE,
	sm_search_book = ACTION_SEARCH_BOOK,
	sm_select_mode = false,
	sm_extend_last = false,
}
local ADD_NOTE = { id = SMALL_MENU_ACTION_ADD_NOTE }

-- Gives the actions their names, as the settings have them (label) and as they
-- stand on the buttons (short_label). Also called when the language has changed.
local function nameActions()
	local names = {
		[ACTION_NAV_PREV] = { _("Previous result"), "‹" },
		[ACTION_HIGHLIGHT] = { _("Highlight"), _("Highlight") },
		[ACTION_SEARCH_BOOK] = { _("Fulltext search"), _("Search") },
		[ACTION_WIKIPEDIA] = { _("Wikipedia"), _("Wiki") },
		[ACTION_VOCABULARY] = { _("Save for review"), _("Save") },
		[ACTION_TRANSLATE] = { _("Translate"), _("Translate") },
		[ACTION_NAV_NEXT] = { _("Next result"), "›" },
	}
	for id, name in pairs(names) do
		ACTION_BY_ID[id].label, ACTION_BY_ID[id].short_label = name[1], name[2]
	end
	ADD_NOTE.label, ADD_NOTE.short_label = _("Add Note"), _("Note")
end
nameActions()

-- The most that fit beside each other.
local SMALL_MENU_MAX_BUTTONS = 5
-- A selection that is longer is not something to learn by heart.
local SAVED_PHRASE_MAX_CHARS = 100
local SMALL_MENU_DEFAULT_BUTTONS = {
	ACTION_HIGHLIGHT,
	SMALL_MENU_ACTION_ADD_NOTE,
	ACTION_VOCABULARY,
}

-- The icons that take the place of the names of the buttons when the card is too narrow for them.
local ACTION_ICONS = {
	[ACTION_HIGHLIGHT] = "RESALTADOR.svg",
	[ACTION_SEARCH_BOOK] = "LUPA.svg",
	[ACTION_WIKIPEDIA] = "WIKIPEDIA.svg",
	[ACTION_VOCABULARY] = "VOCABULARIO.svg",
	[ACTION_TRANSLATE] = "TRADUCTOR.svg",
}

-- Small helpers --------------------------------------------------------------

local function trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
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

-- The place of an item in a list, or 1.
local function indexOf(list, item)
	for i, other in ipairs(list) do
		if other == item then
			return i
		end
	end
	return 1
end

-- To become larger, when two fingers are spread on it, KOReader's dictionary window looks its word up once more, for a new
-- window that has not started yet.
local function isWindowGrowing()
	local request = DictQuickLookup.temp_large_window_request
	return request ~= nil and request.dict_index ~= nil
end

-- Whether KOReader's own dictionary window is open.
local function isDictionaryWindowOpen()
	if isWindowGrowing() then
		return true
	end
	for _, window in ipairs(DictQuickLookup.window_list) do
		if not window.is_wiki then
			return true
		end
	end
	return false
end

-- Plugin lifecycle -----------------------------------------------------------

function FloatingDictionary:init()
	Icons.moveOwn(self.path)
	-- For KOReader's list of plugins, which has them from _meta.lua, where only KOReader's own translations are at hand.
	FloatingDictionary.fullname = _("Floating Dictionary")
	FloatingDictionary.description = _("Long-press a word to read what your dictionaries say about it, in a small card beside the word.")
	self.enabled = self:isPreviewEnabled()
	self.current_popup = nil -- the card on the screen
	self.original_showDict = nil
	self.patched_dictionary = nil
	self.selection_snapshot = nil
	self.review_card = nil
	self._suspended = false
	self.pending_word_review_task = nil
	self.action_menu_popup = nil -- the small menu, while it is open

	-- See "The look-up session" below.
	self.cascade_history = {}
	self.cascade_anchor_top = false -- whether the cards of the session stand above the selected text
	self.cascade_dict_self = nil -- KOReader's ReaderDictionary
	self.pending_cascade_step = false -- a word in the definition is being looked up: the answer goes on with the session
	self.saves = {} -- [word] = what "Save" did in this session, see getSave()
	self.earlier_saves = {} -- [word] = where it was saved before, see getEarlierSave()
	self.sent_to_vocab_builder = {} -- [word] = true if Vocabulary Builder got it in this session
	self.entry_menu = nil -- what a tap on the heading has opened

	if self.ui and self.ui.menu then
		self.ui.menu:registerToMainMenu(self)
	end
	self:onDispatcherRegisterActions()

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
		self:addToHighlightMenu()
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

-- KOReader also loads the book that is open once more by itself, after a change of the font size for example.
local reloaded_file

function FloatingDictionary:onPreserveCurrentSession()
	reloaded_file = self.ui.document and self.ui.document.file
end

-- Fired when a book has been opened and its first page is ready.
function FloatingDictionary:onReaderReady()
	local is_reload = reloaded_file == self.ui.document.file
	reloaded_file = nil
	if not is_reload then
		self:scheduleWordReview(false)
	end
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
	self:closeReviewCard()
	if #self.cascade_history > 0 then
		self:popCard()
	else
		self:closeActionMenu() -- a selection without a card belongs to a window or a menu of KOReader's
	end
end

-- True while the user is looking at the plain page, or at the plain file browser:
-- nothing is open over it and no word is being selected.
function FloatingDictionary:isPageUndisturbed()
	if self.ui.highlight and self.ui.highlight.hold_pos then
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
		if Device.screen_saver_mode and not self._suspended then
			-- KOReader waits for a tap or a gesture that ends the sleep screen, and does not always tell when it came.
			return UIManager:scheduleIn(1, self.pending_word_review_task)
		end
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
	-- In the search menu, KOReader has its own tools for dictionaries, and in the settings the list is hard to find.
	menu_items.floatingdictionary_words = {
		text = _("Word Review"), -- for plugins that build menus of their own and only look at this
		text_func = function() return _("Word Review") end,
		sorting_hint = "search",
		callback = function()
			self:onShowFloatingDictionaryWords()
		end,
	}

	if not (self.ui and self.ui.document) then
		-- Docless (file browser) context: a much simpler menu than the full
		-- reader one below, with the entries that need no book.
		--
		-- text_func (not a static text string) so this label re-translates
		-- live on every menu open, the same way the sub_item_table_func
		-- submenus below already do -- addToMainMenu itself only runs once
		-- per reading session, so a plain `text = _(...)` would freeze on
		-- whatever language was active the first time the menu was built,
		-- even after switching languages from the settings menu.
		menu_items.floatingdictionary = {
			text = _("Floating Dictionary"),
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
					callback = function()
						Updater.checkForUpdates()
					end,
				},
				{
					text_func = function() return _("About") end,
					keep_menu_open = true,
					callback = function()
						UIManager:show(About:new())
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
		text = _("Floating Dictionary"),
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
				sub_item_table_func = function()
					return WordReview:genMenu(self)
				end,
				separator = true,
			},
			{
				text_func = function() return _("About") end,
				keep_menu_open = true,
				callback = function()
					UIManager:show(About:new())
				end,
			},
		},
	}
end

-- Gestures and KOReader's own menu for several words -----------------------------

-- Actions for gestures, quick menus and profiles. The settings of the readers have their ids.
-- is_new_language: gives them their names once more, because KOReader keeps the first ones.
function FloatingDictionary:onDispatcherRegisterActions(is_new_language)
	for _i, action in ipairs({
		{ "floatingdictionary_words", "ShowFloatingDictionaryWords", _("Floating Dictionary: saved words"), "general" },
		{ "floatingdictionary_flashcards", "ShowFloatingDictionaryFlashcards", _("Floating Dictionary: flashcards"), "general" },
		{ "floatingdictionary_toggle", "ToggleFloatingDictionary", _("Floating Dictionary: on/off"), "reader" },
	}) do
		local id, event, title, section = unpack(action)
		if is_new_language then
			Dispatcher:removeAction(id)
		end
		Dispatcher:registerAction(id, { category = "none", event = event, title = title, [section] = true })
	end
end

function FloatingDictionary:onShowFloatingDictionaryWords()
	WordReview:showManageWordsScreen(self)
	return true
end

function FloatingDictionary:onShowFloatingDictionaryFlashcards()
	WordReview:showFlashcards(self)
	return true
end

function FloatingDictionary:onToggleFloatingDictionary()
	self:setPreviewEnabled(not self:isPreviewEnabled())
	return self:notify(self:isPreviewEnabled() and _("Floating Dictionary: on") or _("Floating Dictionary: off"))
end

-- KOReader's menu for several words gets a button that saves them for review. It is there as long as the card or the small
-- menu has one: who has removed it from both does not want it here either.
function FloatingDictionary:addToHighlightMenu()
	local function isWanted()
		return self:isPreviewEnabled() and self:isActionVisible(ACTION_VOCABULARY)
			or self:isSmallMenuEnabled() and util.arrayContains(self:getSmallMenuButtonIds(), ACTION_VOCABULARY)
	end
	local function isShort(phrase)
		return #phrase <= 4 * SAVED_PHRASE_MAX_CHARS -- bytes: a selection of many pages is not taken apart
			and #TextUtil.chars(phrase) <= SAVED_PHRASE_MAX_CHARS
	end
	self.ui.highlight:addToHighlightDialog("12_floatingdictionary_save", function(highlight)
		local selected = highlight.selected_text
		local phrase = TextUtil.trimPunctuation((util.cleanupSelectedText(selected.text or ""):gsub("%s+", " ")))
		return {
			text = self:getSave(phrase) and _("Saved ✓") or _("Save for review"),
			show_in_highlight_dialog_func = function()
				return phrase ~= "" and isShort(phrase) and isWanted()
			end,
			callback = function()
				self:toggleSaved(phrase, selected, true)
				highlight:onClose()
				highlight.selected_text = nil -- in the menu of a highlight, KOReader leaves it behind
			end,
		}
	end)
end

-- Settings menu ---------------------------------------------------------------

-- Appearance: the language, and how the card and the highlights look.
function FloatingDictionary:genAppearanceMenu()
	local items = {
		{
			text_func = function()
				local code = L10n.getLanguage()
				for _i, lang in ipairs(L10n.AVAILABLE_LANGUAGES) do
					if lang.code == code then
						return T(_("Language: %1"), lang.name)
					end
				end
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
				local id = self:getPopupStyle()
				for _i, style in ipairs(Card.getStyles()) do
					if style.id == id then
						return T(_("Popup style: %1"), style.text)
					end
				end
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
			enabled_func = function() -- the Kindle style has only one place
				return self:getPopupStyle() ~= Card.STYLE_KINDLE
			end,
			sub_item_table_func = function()
				local function newRow(text, mode)
					return {
						text = text,
						radio = true,
						checked_func = function()
							return self:getPopupPositionMode() == mode
						end,
						callback = function()
							self:setPopupPositionMode(mode)
						end,
					}
				end
				return {
					newRow(_("Near word (hug the selection)"), POPUP_POSITION_NEAR_WORD),
					newRow(_("Screen edge (top/bottom, always)"), POPUP_POSITION_SCREEN_EDGE),
				}
			end,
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
	}
	if FloatingDictAnim.isPossible() then
		table.insert(items, {
			text = _("Enable card transition animations"),
			checked_func = function()
				return self:areAnimationsEnabled()
			end,
			callback = function()
				self:setAnimationsEnabled(not self:areAnimationsEnabled())
			end,
		})
	end
	return items
end

-- Dictionary: which dictionary comes first, and FastDict.
function FloatingDictionary:genDictionaryMenu()
	return {
		{
			text = _("Dictionary order"),
			keep_menu_open = true,
			callback = function()
				self:arrangeDictionaries()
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

-- Context menu: the buttons of the card and of the small menu, and what
-- happens when several words are selected.
function FloatingDictionary:genContextMenuSettingsMenu()
	return {
		{
			text = _("Buttons shown in preview"),
			keep_menu_open = true,
			callback = function()
				self:getExternalActions(true)
				self:arrangeActions(_("Buttons shown in preview"), function(action)
					return action.kind ~= "external_button" or self:isShowExternalButtonsEnabled()
				end)
			end,
		},
		{
			text = _("Button texts and icons"),
			sub_item_table_func = function()
				self:getExternalActions(true)
				return self:genButtonLooksMenu()
			end,
		},
		{
			text = _("Other plugins"),
			sub_item_table = {
				{
					text = _("Show buttons from other plugins"),
					checked_func = function()
						return self:isShowExternalButtonsEnabled()
					end,
					callback = function()
						self:setShowExternalButtonsEnabled(not self:isShowExternalButtonsEnabled())
					end,
				},
				{
					text = _("Buttons from other plugins"),
					enabled_func = function()
						return self:isShowExternalButtonsEnabled()
					end,
					keep_menu_open = true,
					callback = function()
						self:getExternalActions(true)
						self:arrangeActions(_("Buttons from other plugins"), function(action)
							return action.kind == "external_button"
						end)
					end,
				},
			},
			separator = true,
		},
		{
			text = _("Enable small menu"),
			checked_func = function()
				return self:isSmallMenuEnabled()
			end,
			callback = function()
				self:setSmallMenuEnabled(not self:isSmallMenuEnabled())
			end,
			help_text = _("A small row of buttons beside a word that you long-press in the book. It works with and without the card. For several words, KOReader shows its own menu instead, unless you have set it to do something else."),
		},
		{
			text = _("Small menu buttons"),
			enabled_func = function()
				return self:isSmallMenuEnabled()
			end,
			keep_menu_open = true,
			callback = function()
				self:arrangeSmallMenu()
			end,
			separator = true,
		},
		{
			text = _("Smart Highlight"),
			enabled_func = function() -- see patchHoldRelease()
				return self:isPreviewEnabled()
			end,
			checked_func = function()
				return self:isSmartHighlightEnabled()
			end,
			callback = function()
				self:setSmartHighlightEnabled(not self:isSmartHighlightEnabled())
			end,
			help_text = _("When you drag your finger over two or more words, they are highlighted at once, with your current highlight settings and without a question. Hold the finger still at the end, and KOReader's own menu comes instead. In a language without spaces between words, only punctuation tells one word from the next."),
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

-- The size for those who have not chosen one: the closest to the one that they have for KOReader's dictionary window.
local function getDefaultFontSize()
	local wanted = tonumber(G_reader_settings:readSetting("dict_font_size")) or Card.FONT_SIZE
	local closest = POPUP_FONT_SIZES[1]
	for _, size in ipairs(POPUP_FONT_SIZES) do
		if math.abs(size - wanted) <= math.abs(closest - wanted) then
			closest = size
		end
	end
	return closest
end

-- The size of the text on the card. The buttons grow with it.
function FloatingDictionary:getPopupFontSize()
	local saved = G_reader_settings:readSetting(SETTING_POPUP_FONT_SIZE)
	return util.arrayContains(POPUP_FONT_SIZES, saved) and saved or getDefaultFontSize()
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

-- The border of the card, in pixels, and from 0.0 (white) to 1.0 (black).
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

function FloatingDictionary:genLanguageMenu()
	local function newRow(text, code)
		return {
			text = text,
			radio = true,
			checked_func = function()
				return L10n.getChosenLanguage() == code
			end,
			check_callback_updates_menu = true, -- there is nothing for KOReader to redraw
			callback = function(touchmenu_instance)
				L10n.setLanguage(code)
				nameActions()
				HighlightStyles.refreshNames()
				self:onDispatcherRegisterActions(true)
				touchmenu_instance:closeMenu() -- it has texts in the old language
			end,
		}
	end
	local items = { newRow(_("Same as KOReader (default)")) }
	for _i, lang in ipairs(L10n.AVAILABLE_LANGUAGES) do
		table.insert(items, newRow(lang.name, lang.code))
	end
	return items
end

-- Popup style -------------------------------------------------------------

function FloatingDictionary:getPopupStyle()
	local saved = G_reader_settings:readSetting("floatingdictionary_popup_style")
	return Card.hasStyle(saved) and saved or Card.STYLE_DEFAULT
end

-- The styles of the card. A new choice shows on the next card.
function FloatingDictionary:genPopupStyleMenu()
	local items = {}
	for _i, style in ipairs(Card.getStyles()) do
		table.insert(items, {
			text = style.text,
			radio = true,
			checked_func = function()
				return self:getPopupStyle() == style.id
			end,
			callback = function()
				G_reader_settings:saveSetting("floatingdictionary_popup_style", style.id)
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
	if type(name) == "string" and name ~= "" then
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

-- Asks for a number in KOReader's dialog for that. fields: see SpinWidget; default_value offers a way back to it.
-- save: function(value)
local function askForNumber(touchmenu_instance, fields, save)
	fields.cancel_text, fields.ok_text = _("Close"), _("Set")
	fields.precision = "%d"
	fields.callback = function(spin)
		save(spin.value)
		touchmenu_instance:updateItems()
	end
	UIManager:show(SpinWidget:new(fields))
end

function FloatingDictionary:showCardHeightDialog(touchmenu_instance)
	askForNumber(touchmenu_instance, {
		title_text = _("Card height"),
		info_text = _("The most that the card may take of the height of the screen. It is only as high as its text needs, and as the room beside the word allows."),
		value = math.floor(self:getCardHeightRatio() * 100 + 0.5),
		value_min = CARD_HEIGHT_RATIO_MIN * 100,
		value_max = CARD_HEIGHT_RATIO_MAX * 100,
		value_hold_step = 5,
		default_value = PANEL_MAX_HEIGHT_RATIO * 100,
		unit = "%",
	}, function(percent)
		self:setCardHeightRatio(percent / 100)
	end)
end

function FloatingDictionary:showPopupFontSizeDialog(touchmenu_instance)
	askForNumber(touchmenu_instance, {
		title_text = _("Popup font size"),
		info_text = _("The size of the text on the card. Without a choice of yours, it follows the size that is set for KOReader's dictionary window."),
		value_table = POPUP_FONT_SIZES,
		value_index = util.arrayContains(POPUP_FONT_SIZES, self:getPopupFontSize()),
		value_hold_step = 2,
		default_value = util.arrayContains(POPUP_FONT_SIZES, getDefaultFontSize()),
	}, function(size)
		if size == getDefaultFontSize() then
			G_reader_settings:delSetting(SETTING_POPUP_FONT_SIZE)
		else
			G_reader_settings:saveSetting(SETTING_POPUP_FONT_SIZE, size)
		end
	end)
end

function FloatingDictionary:showPopupBorderThicknessDialog(touchmenu_instance)
	askForNumber(touchmenu_instance, {
		title_text = _("Popup border thickness"),
		info_text = _("The thickness of the border around the card, in pixels."),
		value = self:getPopupBorderThickness(),
		value_min = POPUP_BORDER_THICKNESS_MIN,
		value_max = POPUP_BORDER_THICKNESS_MAX,
		value_hold_step = 2,
		default_value = POPUP_BORDER_THICKNESS_DEFAULT,
	}, function(thickness)
		self:setPopupBorderThickness(thickness)
	end)
end

function FloatingDictionary:showPopupBorderDarknessDialog(touchmenu_instance)
	askForNumber(touchmenu_instance, {
		title_text = _("Popup border darkness"),
		info_text = _("The colour of the border around the card, from 0 % (white) to 100 % (black)."),
		value = math.floor(self:getPopupBorderDarkness() * 100 + 0.5),
		value_min = 0,
		value_max = 100,
		value_step = 10,
		value_hold_step = 20,
		default_value = POPUP_BORDER_DARKNESS_DEFAULT * 100,
		unit = "%",
	}, function(percent)
		self:setPopupBorderDarkness(percent / 100)
	end)
end

-- Whether the reader wants the button of an action on the card. The buttons of other plugins also have a common switch,
-- see isShowExternalButtonsEnabled().
function FloatingDictionary:isActionVisible(action_id)
	if FloatingDictionary.isExternalActionId(action_id) then
		return self:isExternalButtonVisible(action_id:sub(5))
	end
	local saved = G_reader_settings:readSetting(SETTING_VISIBLE_ACTIONS)
	return type(saved) ~= "table" or saved[action_id] ~= false
end

function FloatingDictionary:setActionVisible(action_id, visible)
	if FloatingDictionary.isExternalActionId(action_id) then
		return self:setExternalButtonVisible(action_id:sub(5), visible)
	end
	local saved = G_reader_settings:readSetting(SETTING_VISIBLE_ACTIONS)
	saved = type(saved) == "table" and saved or {}
	saved[action_id] = visible and true or false
	G_reader_settings:saveSetting(SETTING_VISIBLE_ACTIONS, saved)
end

-- The buttons of other plugins, as actions with the id "ext:<key>": they get the same settings as the plugin's own.
-- The plugins are asked without any look-up here. A button that is only offered for certain words joins the list when it
-- is seen for the first time.
function FloatingDictionary:getExternalActions(asks_again)
	if asks_again or not self._ext_actions then
		self._ext_actions = self._ext_actions or {}
		local entry = { dict = "Lorem ipsum", word = "lorem", definition = "ipsum" }
		local fields = { ui = self.ui, word = entry.word, results = { entry }, dict_index = 1 }
		self:addExternalActions(PluginButtons.find(PluginButtons.newWindow(fields, entry, function() end), true))
	end
	return self._ext_actions
end

function FloatingDictionary:addExternalActions(buttons)
	for _, button in ipairs(buttons) do
		local id = "ext:" .. button.key
		if not button.is_transient and not self._ext_actions[id] then
			local action = { id = id, label = button.name, short_label = button.label, kind = "external_button" }
			self._ext_actions[id] = action
			table.insert(self._ext_actions, action)
		end
	end
end

-- The reader's own text for a button of another plugin in the small menu. It has
-- a setting of its own: the text for the card does not change with it.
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
	if FloatingDictionary.isExternalActionId(action_id) then
		return self:getExternalActions()[action_id]
	end
	return ACTION_BY_ID[action_id] or action_id == SMALL_MENU_ACTION_ADD_NOTE and ADD_NOTE or nil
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
	-- external buttons are inserted the first time. A saved one that is not
	-- known keeps its place: it may only be offered for certain words.
	local seen = {}
	local order = {}
	local ext_insert_pos
	for _, action_id in ipairs(saved) do
		if action_id == ACTION_EXTERNAL then
			ext_insert_pos = ext_insert_pos or (#order + 1)
		elseif (ACTION_BY_ID[action_id] or FloatingDictionary.isExternalActionId(action_id)) and not seen[action_id] then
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
	for _, action in ipairs(self:getExternalActions()) do
		if not seen[action.id] then
			seen[action.id] = true
			table.insert(order, pos, action.id)
			pos = pos + 1
		end
	end

	return order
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

-- Lets the reader choose buttons of the card and put them in order: those for which wants(action) is true.
function FloatingDictionary:arrangeActions(title, wants)
	local items = {}
	for _, action in ipairs(self:getOrderedActions()) do
		if wants(action) then
			table.insert(items, { id = action.id, text = action.label, is_ticked = self:isActionVisible(action.id) })
		end
	end
	if #items == 0 then -- only those of other plugins can be missing
		return UIManager:show(InfoMessage:new({ text = _("No other dictionary plugins detected.") }))
	end
	Arrange.show({
		title = title,
		items = items,
		save = function(ids, ticked)
			G_reader_settings:saveSetting(SETTING_ACTIONS_ORDER, Arrange.merge(self:getActionOrderSetting(), ids))
			for _, id in ipairs(ids) do
				local is_wanted = ticked[id] == true
				if is_wanted ~= self:isActionVisible(id) then
					self:setActionVisible(id, is_wanted)
				end
			end
		end,
	})
end

function FloatingDictionary.isExternalActionId(id)
	return type(id) == "string" and id:sub(1, 4) == "ext:"
end

-- Small selection menu buttons ------------------------------------------------

-- Gives a choice of buttons that was saved by version 6.1.1 or older the names that they have now.
function FloatingDictionary:renameSmallMenuButtons()
	local saved = G_reader_settings:readSetting(SETTING_SMALL_MENU_BUTTONS)
	local ids, has_old_names = {}, false
	for _, id in ipairs(type(saved) == "table" and saved or {}) do
		local name = OLD_SMALL_MENU_IDS[id]
		has_old_names = has_old_names or name ~= nil
		if name ~= false then
			table.insert(ids, name or id)
		end
	end
	if has_old_names then
		G_reader_settings:saveSetting(SETTING_SMALL_MENU_BUTTONS, #ids > 0 and ids or nil)
	end
end

-- The buttons of the small menu that there are at the moment, in their order.
-- As long as the reader has not chosen any, they are the usual ones.
function FloatingDictionary:getSmallMenuButtonIds()
	self:renameSmallMenuButtons()
	local saved = G_reader_settings:readSetting(SETTING_SMALL_MENU_BUTTONS)
	local ids, seen = {}, {}
	for _, id in ipairs(type(saved) == "table" and saved or SMALL_MENU_DEFAULT_BUTTONS) do
		local action = not seen[id] and self:getActionById(id)
		seen[id] = true
		if action and #ids < SMALL_MENU_MAX_BUTTONS
			and (action.kind ~= "external_button" or self:isShowExternalButtonsEnabled()) then
			table.insert(ids, id)
		end
	end
	return ids
end

-- Lets the reader choose the buttons of the small menu and put them in order.
function FloatingDictionary:arrangeSmallMenu()
	local items, is_listed = {}, {}
	local function add(action, is_ticked)
		if not is_listed[action.id] then
			is_listed[action.id] = true
			table.insert(items, { id = action.id, text = action.label, is_ticked = is_ticked })
		end
	end
	local external_actions = self:getExternalActions(true)
	for _, id in ipairs(self:getSmallMenuButtonIds()) do
		add(self:getActionById(id), true)
	end
	for _, action in ipairs(ACTIONS) do
		if not action.kind then
			add(action, false)
		end
	end
	add(ADD_NOTE, false)
	for _, action in ipairs(self:isShowExternalButtonsEnabled() and external_actions or {}) do
		add(action, false)
	end

	Arrange.show({
		title = T(_("Small menu: up to %1 buttons"), SMALL_MENU_MAX_BUTTONS),
		items = items,
		max = SMALL_MENU_MAX_BUTTONS,
		save = function(ids, ticked)
			local chosen = {}
			for _, id in ipairs(ids) do
				if ticked[id] then
					table.insert(chosen, id)
				end
			end
			-- A button that is not on the list is switched off, or only there for certain words.
			local saved, kept = G_reader_settings:readSetting(SETTING_SMALL_MENU_BUTTONS), {}
			for _, id in ipairs(type(saved) == "table" and saved or {}) do
				if ticked[id] or not is_listed[id] then
					table.insert(kept, id)
				end
			end
			G_reader_settings:saveSetting(SETTING_SMALL_MENU_BUTTONS, Arrange.merge(kept, chosen))
		end,
	})
end

-- The reader's own text for a button of the card, kept as { action_id = text }.
-- Without one, the button shows the name of its action.
function FloatingDictionary:getActionCustomLabelsSetting()
	local saved = G_reader_settings:readSetting(SETTING_ACTION_CUSTOM_LABELS)
	if type(saved) ~= "table" then
		saved = {}
	end
	return saved
end

-- The reader's own text for an action, or nil without one.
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

function FloatingDictionary:getActionCustomIconsSetting()
	local saved = G_reader_settings:readSetting(SETTING_ACTION_CUSTOM_ICONS)
	if type(saved) ~= "table" then
		saved = {}
	end
	return saved
end

-- The path of the icon that the reader has chosen for a button, or nil if there is none or its file is gone. The choice is
-- kept, so it holds again when the file is back. An icon hides the reader's own text, which shows again once "None (use
-- text)" is chosen.
function FloatingDictionary:getActionCustomIcon(action_id)
	local file = self:getActionCustomIconsSetting()[action_id]
	return type(file) == "string" and file ~= "" and Icons.find(self.path, file) or nil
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

-- Lets the reader put the dictionaries in order. Those that are switched off at the moment keep their rank.
function FloatingDictionary:arrangeDictionaries()
	local items = {}
	for i, name in ipairs(self:getDictionaryOrderSetting()) do
		items[i] = { id = name, text = name }
	end
	if #items == 0 then
		return UIManager:show(InfoMessage:new({ text = _("No dictionaries found. Install or enable a dictionary first.") }))
	end
	Arrange.show({
		title = _("Dictionary order"),
		items = items,
		save = function(names)
			local saved = G_reader_settings:readSetting(SETTING_DICTIONARY_ORDER)
			G_reader_settings:saveSetting(SETTING_DICTIONARY_ORDER, Arrange.merge(type(saved) == "table" and saved or {}, names))
		end,
	})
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

function FloatingDictionary:isShowExternalButtonsEnabled()
	return G_reader_settings:nilOrTrue(SETTING_SHOW_EXTERNAL_BUTTONS)
end

function FloatingDictionary:setShowExternalButtonsEnabled(enabled)
	G_reader_settings:saveSetting(SETTING_SHOW_EXTERNAL_BUTTONS, enabled and true or false)
end

-- Whether the reader wants a certain button of another plugin. Without a choice,
-- all are shown, except that of the Assistant plugin's many buttons only
-- "Dictionary (AI)" is.
function FloatingDictionary:isAssistantButtonId(id)
	return type(id) == "string" and id:sub(1, 10) == "assistant_"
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
-- Returns whether that window is there to wait for.
function FloatingDictionary:armAssistantHighlightCleanup(dict_self, has_ended)
	local ok, Viewer = pcall(require, "assistant_viewer")
	if not ok or type(Viewer) ~= "table" or type(Viewer.onCloseWidget) ~= "function" then
		return false
	end

	self.assistant_cleanup = { dict_self = dict_self, has_ended = has_ended }
	Viewer._floatingdictionary_owner = self

	if Viewer._floatingdictionary_close_patched then
		return true
	end
	Viewer._floatingdictionary_close_patched = true

	local original_onCloseWidget = Viewer.onCloseWidget
	Viewer.onCloseWidget = function(viewer, ...)
		local result = original_onCloseWidget(viewer, ...)
		local owner = Viewer._floatingdictionary_owner
		local cleanup = owner and owner.assistant_cleanup
		if cleanup then
			owner.assistant_cleanup = nil
			pcall(owner.endLookup, owner, cleanup.dict_self, cleanup.has_ended)
		end
		return result
	end
	return true
end

-- Runs a button of another plugin that was tapped on the card. That closes the card. The word in the book stays selected,
-- as the plugin may need it, until the window that the plugin opens is closed again.
function FloatingDictionary:runExternalButtonCallback(dict_self, button)
	-- Widgets already on screen: whatever appears after the callback and is
	-- not in this set belongs to the external plugin.
	local before = {}
	for _, entry in ipairs(UIManager._window_stack or {}) do
		if entry.widget then
			before[entry.widget] = true
		end
	end

	local has_ended = self:closeSession()

	local waits_for_assistant = self:isAssistantButtonId(button.key)
		and self:armAssistantHighlightCleanup(dict_self, has_ended)

	local ok, err = pcall(button.callback)
	if not ok then
		logger.warn("FloatingDictionary: external dict button failed:", err)
	end

	-- The word stays selected for the other plugin until its window is closed.
	-- Without hold_pos KOReader does not take a tap on the page for the end of
	-- the long-press meanwhile, which would look the word up again.
	if self.ui and self.ui.highlight then
		self.ui.highlight.hold_pos = nil
	end

	if not waits_for_assistant then
		self:armExternalHighlightCleanup(dict_self, before, has_ended)
	end
	return true
end

-- Clears the selection/highlight of the original word once the window the
-- external plugin opened is closed. If no new window shows up (the plugin
-- did something without one), clears it after a short wait instead.
function FloatingDictionary:armExternalHighlightCleanup(dict_self, before, has_ended)
	local snapshot = self.selection_snapshot
	local attempts = 8
	local function poll()
		if self.selection_snapshot ~= snapshot or self.ui.highlight and self.ui.highlight.hold_pos then
			return has_ended() -- the reader has selected something else since: that is not ours to clear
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
					-- Perhaps it was only a "please wait" message. One that goes away by itself may do so long before
					-- the real window opens.
					attempts = w.timeout and 8 or 2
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
			self:endLookup(dict_self, has_ended)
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

-- KOReader tells its plugins about each look-up before it has an answer. With "Auto add new words" on, Vocabulary Builder
-- takes the word at once, and "Save" need not offer it again.
function FloatingDictionary:onWordLookedUp(word, _title, is_manual)
	local settings = G_reader_settings:readSetting("vocabulary_builder")
	if not is_manual then
		self.word_taken_by_vocab_builder = settings and settings.enabled and self:hasVocabBuilder() and word or nil
	end
end

-- Saves a word in Vocabulary Builder as well, as its own "Add to vocabulary
-- builder" button does (is_manual makes it save the word even when its "auto add
-- new words" is off). Returns whether Vocabulary Builder has got it.
function FloatingDictionary:mirrorWordToVocabBuilder(word, selected)
	if not self:hasVocabBuilder() then
		return false
	end

	-- It reads the sentence from the current selection, which can belong to
	-- another word by now, or be gone.
	local highlight = self.ui.highlight
	local current = highlight and highlight.selected_text
	if highlight then
		highlight.selected_text = selected
	end
	local book_title = (self.ui.doc_props and self.ui.doc_props.display_title) or require("gettext")("Dictionary lookup") -- as KOReader calls it
	local ok, err = pcall(function()
		self.ui:handleEvent(Event:new("WordLookedUp", word, book_title, true)) -- is_manual: true
	end)
	if highlight then
		highlight.selected_text = current
	end
	if not ok then
		logger.warn("FloatingDictionary: mirroring word to vocabulary builder failed:", err)
	end
	return ok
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

-- The buttons of the card that the reader wants, in their order.
function FloatingDictionary:getVisibleActions()
	local visible = {}
	for _, action in ipairs(self:getOrderedActions()) do
		if self:isActionVisible(action.id)
			and (action.kind ~= "external_button" or self:isShowExternalButtonsEnabled()) then
			table.insert(visible, action)
		end
	end
	return visible
end

-- What stands on the button for an action: the icon or the text that the reader chose for it, or else its name. If the
-- row is too narrow for the names, an icon can take their place, or a shorter name in the tab row of the Kindle style.
-- step, entry: what the card shows, see "The look-up session". is_saved: only used in here.
function FloatingDictionary:newButton(action, is_tab, step, entry, is_saved)
	local icon = self:getActionCustomIcon(action.id) or Icons.findForButton(self.path, action.id)
	local text = self:getActionCustomLabel(action.id)
	if action.id == ACTION_VOCABULARY and is_saved == nil then
		is_saved = self:getSave(self:getWordToSave(step, entry)) ~= nil
		local button = self:newButton(action, is_tab, step, entry, is_saved)
		button.other_state = self:newButton(action, is_tab, step, entry, not is_saved)
		return button
	elseif is_saved then
		return { id = action.id, label = icon and "✓" or text and text .. " ✓" or _("Saved ✓"), short_label = "✓" }
	elseif icon then
		return { id = action.id, icon_file = icon, icon_first = true }
	elseif text then
		return { id = action.id, label = text }
	elseif action.kind == "nav_prev" or action.kind == "nav_next" then
		local points_left = (action.kind == "nav_prev") ~= BD.mirroredUILayout()
		return { id = action.id, icon = points_left and "chevron.left" or "chevron.right", icon_first = true }
	elseif is_tab then
		return { id = action.id, label = action.label, short_label = action.short_label }
	end
	return {
		id = action.id,
		label = action.short_label or action.label,
		icon_file = ACTION_ICONS[action.id] and Icons.find(self.path, ACTION_ICONS[action.id]),
	}
end

-- Button texts and icons --------------------------------------------------------

-- What an icon file is called in the menu. Those that come with the plugin keep their Spanish names, because the settings
-- of the readers refer to them.
local function getIconName(file)
	file = file:match("[^/]+$")
	local names = {
		["A+.svg"] = _("Larger text"),
		["A.svg"] = _("Smaller text"),
		["CAJA.svg"] = _("Box"),
		["FLECHA DERECHA.svg"] = _("Arrow to the right"),
		["FLECHA IZQUIERDA.svg"] = _("Arrow to the left"),
		["FULLTEXT.svg"] = _("Page of text"),
		["LUPA.svg"] = _("Magnifying glass"),
		["RESALTADOR.svg"] = _("Highlighter"),
		["TRADUCTOR.svg"] = _("Translation"),
		["VOCABULARIO.svg"] = _("Dictionary"),
		["WIKIPEDIA.svg"] = _("Wikipedia"),
	}
	return names[file] or (file:gsub("%.%w+$", ""))
end

-- Asks for the text of a button. Without one, it has its usual text.
local function askForButtonText(touchmenu_instance, action, description, text, save)
	local dialog
	local function finish(new_text)
		save(new_text)
		UIManager:close(dialog)
		touchmenu_instance:updateItems()
	end
	dialog = InputDialog:new({
		title = T(_("Button text: %1"), action.label),
		description = description,
		input = text or "",
		input_hint = action.short_label,
		buttons = { {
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
					finish(nil)
				end,
			},
			{
				text = _("Save"),
				is_enter_default = true,
				callback = function()
					finish(dialog:getInputText())
				end,
			},
		} },
	})
	UIManager:show(dialog)
	dialog:onShowKeyboard()
end

-- A row for each button of the card, with what the reader has chosen for it.
function FloatingDictionary:genButtonLooksMenu()
	local items = {}
	for _i, action in ipairs(self:getOrderedActions()) do
		table.insert(items, {
			text_func = function()
				local icon = self:getActionCustomIcon(action.id)
				local own = icon and getIconName(icon) or self:getActionCustomLabel(action.id)
				return own and T("%1: %2", action.label, own) or action.label
			end,
			sub_item_table_func = function()
				return self:genButtonLookMenu(action)
			end,
		})
	end
	return items
end

function FloatingDictionary:genButtonLookMenu(action)
	local items = {
		{
			text_func = function()
				return T(_("Text: %1"), self:getActionCustomLabel(action.id) or action.short_label)
			end,
			enabled_func = function() -- an icon takes the place of the text
				return self:getActionCustomIcon(action.id) == nil
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				askForButtonText(touchmenu_instance, action,
					_("Text for this button of the card. Leave it empty to show the name of the action."),
					self:getActionCustomLabel(action.id),
					function(text) self:setActionCustomLabel(action.id, text) end)
			end,
		},
		{
			text_func = function()
				local icon = self:getActionCustomIcon(action.id)
				return T(_("Icon: %1"), icon and getIconName(icon) or _("none"))
			end,
			sub_item_table_func = function()
				return self:genButtonIconMenu(action)
			end,
		},
	}
	if action.kind == "external_button" then
		table.insert(items, {
			text_func = function()
				return T(_("Text in the small menu: %1"), self:getSmallMenuCustomLabel(action.id) or action.short_label)
			end,
			keep_menu_open = true,
			callback = function(touchmenu_instance)
				askForButtonText(touchmenu_instance, action,
					_("Text shown on this button. Leave blank to use the plugin's own name."),
					self:getSmallMenuCustomLabel(action.id),
					function(text) self:setSmallMenuCustomLabel(action.id, text) end)
			end,
		})
	end
	return items
end

-- The icons to choose from. Their folders are read every time.
function FloatingDictionary:genButtonIconMenu(action)
	local items = {
		{
			text = _("None (use text)"),
			radio = true,
			checked_func = function()
				return self:getActionCustomIcon(action.id) == nil
			end,
			callback = function()
				self:setActionCustomIcon(action.id, nil)
			end,
		},
		max_per_page = 8,
	}
	for _i, file in ipairs(Icons.getNames(self.path)) do
		table.insert(items, {
			text = getIconName(file),
			radio = true,
			checked_func = function()
				local icon = self:getActionCustomIcon(action.id)
				return icon ~= nil and icon:match("[^/]+$") == file
			end,
			callback = function()
				self:setActionCustomIcon(action.id, file)
			end,
		})
	end
	if #items == 1 then
		table.insert(items, {
			text = T(_("No .svg files found in %1"), Icons.OWN_FOLDER),
			enabled = false,
		})
	end
	return items
end

-- The look-up session ---------------------------------------------------------
-- A look-up in the book begins a session, and a word looked up in the definition goes on with it.
-- self.cascade_history holds its steps, and self.current_popup is the card of the last one; there is never more than one
-- card on the screen. A step:
--   word, results, link   what KOReader's showDict() was called with
--   dict_close_callback   for KOReader or a plugin that wants to know when the look-up is over, or nil
--   entries, index        the results that the card pages through, and the number of the one that it shows
--   start_at              the page of that entry, see Card.start_at
--   selected, boxes       the selection in the book, and where it is on the screen

function FloatingDictionary:closeCard(is_animated)
	local card = self.current_popup
	self.current_popup = nil
	if card and is_animated then
		FloatingDictAnim.animateClose(card, true)
	elseif card then
		UIManager:close(card)
	end
end

-- Closes the card and the small menu, and forgets the steps. The word stays selected in the book, as some actions still
-- need it; endLookup() ends that. Returns what is to be called then: a function that tells those who wait for the end of
-- one of the look-ups.
function FloatingDictionary:closeSession()
	if self.entry_menu and UIManager:isWidgetShown(self.entry_menu) then
		UIManager:close(self.entry_menu)
	end
	self.entry_menu = nil
	self:closeActionMenu()
	self:closeCard(true)
	local steps = self.cascade_history
	self.cascade_history = {}
	self.pending_cascade_step = false
	return function()
		for i = #steps, 1, -1 do
			if steps[i].dict_close_callback then
				pcall(steps[i].dict_close_callback)
			end
		end
	end
end

function FloatingDictionary:closeActionMenu()
	if self.action_menu_popup then
		local popup = self.action_menu_popup
		self.action_menu_popup = nil
		pcall(function()
			FloatingDictAnim.animateClose(popup, true)
		end)
	end
end

-- A new card comes up on top of the small menu, where the menu would not get any taps.
function FloatingDictionary:keepActionMenuOnTop()
	local menu, card = self.action_menu_popup, self.current_popup
	if not menu then
		return
	end
	if menu:moveAside(card.area) then -- the new card is higher than the last one
		UIManager:close(menu)
		return UIManager:show(menu)
	end
	-- Only its place among the windows is wrong. Showing it again would make the screen flash there.
	local windows = UIManager._window_stack
	local card_at, menu_at
	for i, window in ipairs(windows) do
		if window.widget == card then
			card_at = i
		elseif window.widget == menu then
			menu_at = i
		end
	end
	if card_at and menu_at and menu_at < card_at then
		table.insert(windows, card_at, table.remove(windows, menu_at))
	end
end

-- Ends the session: a tap beside the card, a swipe or Back.
function FloatingDictionary:popCard()
	self:endLookup(self.cascade_dict_self, self:closeSession())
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
-- had never been there. It is for the page, or for the footnote or Wikipedia
-- article that lies over it. The drag and the release that follow find their
-- way there by themselves.
function FloatingDictionary:restartSelection(ges)
	self:closeEverything()
	UIManager:sendEvent(Event:new("Gesture", ges))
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

	self.original_showDict = dictionary.showDict
	self.patched_dictionary = dictionary

	local plugin = self

	dictionary.showDict = function(dict_self, word, results, boxes, link, dict_close_callback)
		plugin.enabled = plugin:isPreviewEnabled()
		if not plugin.pending_cascade_step then
			plugin.saves, plugin.earlier_saves, plugin.sent_to_vocab_builder = {}, {}, {}
		end
		if plugin.word_taken_by_vocab_builder then
			plugin.sent_to_vocab_builder[plugin.word_taken_by_vocab_builder] = true
			plugin.word_taken_by_vocab_builder = nil
		end

		-- Nothing to show, or the example that shows how KOReader's own buttons are arranged ("Test button layout").
		if not results or not results[1] or results[1].dict == require("gettext")("Layout preview") then
			return plugin.original_showDict(dict_self, word, results, boxes, link, dict_close_callback)
		end

		-- The small menu has a switch of its own, so it also stands beside KOReader's window while the card is turned off.
		-- For a word that was typed, or picked in a footnote or an article, there is nothing to highlight or annotate, but
		-- the word can be saved or translated. A word in a definition on the card has the buttons of the card.
		local has_window = isDictionaryWindowOpen()
		local has_small_menu = plugin:isSmallMenuEnabled() and not plugin.pending_cascade_step
			and not isWindowGrowing() and not (plugin.enabled and has_window)

		if not plugin.enabled or has_window then -- what is looked up in KOReader's window stays there
			plugin.original_showDict(dict_self, word, results, boxes, link, dict_close_callback)
		else
			if not plugin.pending_cascade_step then -- otherwise it is still the one of the first step
				plugin:rememberSelection(dict_self, word)
			end
			dict_self:dismissLookupInfo()
			plugin:showPreview(dict_self, word, results, boxes, link, dict_close_callback)

			-- A tap made out of impatience during a long look-up is not meant for the card. KOReader does the same.
			local started_at = dict_self._lookup_start_time
			if started_at and not results.lookup_cancelled
				and time.now() - started_at > dict_self.quick_dismiss_before_delay then
				Device.input:inhibitInputUntil(true)
			end
		end
		if has_small_menu then
			plugin:showSmallMenu(dict_self, plugin.enabled and plugin.cascade_history[1]
				or plugin:newLookup(dict_self, word, boxes, results))
		end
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
					plugin.hold_timer_started_at = time.now()
				end
				return original_resetHoldTimer(hl_self, clear, ...)
			end
			highlight._floatingdictionary_holdtimer_patched = true
		end
	end

	highlight.onHoldRelease = function(hl_self, ...)
		-- Smart Highlight only takes over a selection of two or more words that
		-- the finger was dragged over, and only while it and the card are turned
		-- on (read on every call, so a change in the menu applies at once).
		-- Everything else is KOReader's: a long-press on one place is always a
		-- look-up, even if the book has "mill—pond" for a word.
		if plugin:isPreviewEnabled()
			and plugin:isSmartHighlightEnabled()
			and not hl_self.clear_id
			and not hl_self.select_mode
			and not hl_self.is_word_selection
			and hl_self.selected_text
			and hl_self.selected_text.text
			and TextUtil.countWords(hl_self.selected_text.text) > 1 then
			-- Read before anything clears the hold timer.
			local long_final_hold = hl_self.long_hold_reached or plugin.hold_timer_started_at
				and time.now() - plugin.hold_timer_started_at >= time.s(getLongHoldThresholdSeconds())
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

-- Where KOReader's dictionary window is going to be painted. KOReader has a function for that, which takes x for y when
-- the window is in the middle of the screen.
local function getDictionaryWindowArea(window)
	local area = window:getInitialVisibleArea()
	if window.align == "center" then
		area.x = window.region.x + math.floor((window.region.w - area.w) / 2)
		area.y = window.region.y + math.floor((window.region.h - area.h) / 2)
	end
	return area
end

-- A look-up while the card is turned off, like a step of the session.
function FloatingDictionary:newLookup(dict_self, word, boxes, results)
	-- KOReader may have forgotten the selection when a button is tapped.
	local snapshot = self:rememberSelection(dict_self, word)
	local selected = snapshot and snapshot.selected_text
	return {
		word = word,
		text = self:getPrintedText(dict_self, word, selected),
		results = results,
		entries = self:sortEntries(results, word),
		index = 1,
		selected = selected,
		highlight = dict_self.highlight,
		boxes = boxes,
	}
end

-- The small menu beside the word that was looked up, with the buttons that the reader chose for it. The card is open
-- already, or KOReader's own window if the card is turned off.
-- lookup: the first step of the session, or what newLookup() makes
function FloatingDictionary:showSmallMenu(dict_self, lookup)
	self:closeActionMenu()

	local from_plugins = self:findPluginButtons(dict_self, lookup)
	local actions, is_useful = {}, false
	for __, id in ipairs(self:getSmallMenuButtonIds()) do
		local action, button = self:getActionById(id), from_plugins[id]
		if button or action.kind ~= "external_button" then
			local is_disabled = button and button.is_disabled
				or not lookup.selected and (id == ACTION_HIGHLIGHT or id == SMALL_MENU_ACTION_ADD_NOTE)
			is_useful = is_useful or not is_disabled
			table.insert(actions, {
				id = id,
				text = button and (self:getSmallMenuCustomLabel(id) or button.label) or action.short_label or action.label,
				other_text = id == ACTION_VOCABULARY and _("Saved ✓") or nil,
				disabled = is_disabled,
				callback = function()
					self:runSmallMenuAction(id, dict_self, lookup)
				end,
			})
		end
	end
	if not is_useful then
		return
	end

	local window = dict_self.dict_window -- KOReader's
	self.action_menu_popup = Card.SmallMenu:new({
		plugin = self,
		lookup = lookup,
		boxes = lookup.boxes,
		neighbour = self.current_popup and self.current_popup.area
			or window and UIManager:isWidgetShown(window) and getDictionaryWindowArea(window) or nil,
		actions = actions,
		style_id = self:getPopupStyle(),
		border_thickness = self:getPopupBorderThickness(),
		border_color = self:getPopupBorderColor(),
		font_size = self:getPopupFontSize(),
		close_callback = function()
			self.action_menu_popup = nil
		end,
	})
	FloatingDictAnim.animateShow(self.action_menu_popup, false)
	self:updateSaveButtons()
end

-- A button of the small menu. The menu closes, but for "Save". The card beside it stays open, but for a search.
function FloatingDictionary:runSmallMenuAction(action_id, dict_self, lookup)
	local step = self.cascade_history[1] or lookup -- the card may show another entry by now
	if action_id == ACTION_VOCABULARY then
		return self:toggleSaved(self:getWordToSave(step, step.entries[step.index]), lookup.selected)
	elseif action_id == ACTION_WIKIPEDIA or action_id == ACTION_TRANSLATE then
		-- If there is no connection and the reader does not want one, the menu stays as it is.
		local menu = self.action_menu_popup
		require("ui/network/manager"):runWhenOnline(function()
			if self.action_menu_popup ~= menu then
				return -- closed while the device was connecting
			end
			self:closeActionMenu()
			if action_id == ACTION_WIKIPEDIA then
				self:lookupWikipedia(dict_self, lookup.text, lookup.boxes)
			else
				self:translateText(lookup.text)
			end
		end)
		return true
	end

	self:closeActionMenu()
	if FloatingDictionary.isExternalActionId(action_id) then
		local button = self:findPluginButtons(dict_self, step)[action_id]
		if button and not button.is_disabled then
			local ok, err = pcall(button.callback)
			if not ok then
				logger.warn("FloatingDictionary: external small-menu button failed:", err)
			end
		end
	elseif action_id == ACTION_HIGHLIGHT then
		-- Do not clear the selection before highlighting -- ReaderHighlight
		-- needs the original selected_text/hold_pos to create the annotation.
		return self:highlightSelection(dict_self)
	elseif action_id == SMALL_MENU_ACTION_ADD_NOTE then
		return self:addNoteForSelection(dict_self)
	elseif action_id == ACTION_SEARCH_BOOK then
		return self:searchBook(dict_self, lookup.text)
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

-- Saves a word where the reader wants it ("Save destination" in the menu): for Word Review, in Vocabulary Builder, or in
-- both. selected: KOReader's selected text if the word was selected in the book, to save its sentence as well.
-- Returns what getSave() returns, or nil if it failed; and a message, if there is something to say about it.
function FloatingDictionary:saveWord(word, selected)
	local destination = self:getSaveDestination()
	if selected and self.ui.paging then
		-- KOReader looks for the sentence in the page of the last long-press. This makes it the page of the word, which can
		-- come from the menu of a highlight.
		pcall(self.ui.document.getWordFromPosition, self.ui.document, selected.pos0)
	end
	local undo
	if destination ~= SAVE_DESTINATION_VOCAB_BUILDER then
		-- Without its sentence, the word is still worth saving.
		local ok, context, context_word = pcall(self.getSelectionContext, self, selected)
		if not ok then
			logger.warn("FloatingDictionary: no sentence for the saved word:", context)
			context, context_word = nil, nil
		end
		ok, undo = pcall(WordStore.add, self.ui, word, context, context_word)
		if not ok then
			logger.warn("FloatingDictionary: could not save the word:", undo)
			undo = nil
		end
	end
	-- It has no function to remove a word from outside. So when the reader changes their mind twice, it has the word
	-- already, and would ask what to do with it.
	local is_in_vocab_builder = self.sent_to_vocab_builder[word]
	if destination ~= SAVE_DESTINATION_WORD_REVIEW and not is_in_vocab_builder then
		is_in_vocab_builder = self:mirrorWordToVocabBuilder(word, selected)
		self.sent_to_vocab_builder[word] = is_in_vocab_builder
	end

	if not undo and not is_in_vocab_builder then
		return nil, _("Could not save word for review.")
	end
	return {
		is_for_review = undo ~= nil,
		take_back = function()
			if undo and not undo() then
				return false, _("The change could not be saved.")
			elseif undo and WordStore.has(self.ui, word) then
				return true, _("It stays on your list, as it was before.")
			end
			return undo ~= nil, is_in_vocab_builder and _("Vocabulary Builder keeps the word until you delete it there.")
		end,
	}, not undo and destination ~= SAVE_DESTINATION_VOCAB_BUILDER
		and T(_("Added \"%1\" to Vocabulary Builder. Word Review could not save it."), word)
end

-- What "Save" did with a word since the look-up began, or nil: the reader may have deleted the word from the list since.
-- take_back: undoes it, and returns whether it is undone, and a message if there is something to say about it.
-- is_for_review: whether Word Review has the word.
function FloatingDictionary:getSave(word)
	local save = self.saves[word]
	if save and save.is_for_review and not WordStore.has(self.ui, word) then
		self.saves[word], save = nil, nil
	end
	return save
end

-- Where a word was saved for review before this look-up began, in this book or in another one: the last time, as
-- wordstore.lua has it, or nil.
function FloatingDictionary:getEarlierSave(word)
	if self.earlier_saves[word] == nil then
		local ok, row = pcall(WordStore.lastSave, self.ui, word)
		if not ok then -- never get in the way of the card
			logger.warn("FloatingDictionary: could not look for a saved word:", row)
		end
		self.earlier_saves[word] = ok and row or false
	end
	return self.earlier_saves[word] or nil
end

-- The reader has deleted a saved word from its flashcard, which stood in front of the card.
function FloatingDictionary:onSavedWordDeleted(word)
	self.earlier_saves[word] = nil
	if self.current_popup then
		self:showStep()
	end
end

-- "Save" on the card and in the small menu. The button then says that the word is saved, and a second tap takes it back.
-- is_button_gone: it is closed by the tap, so there is a message in any case.
function FloatingDictionary:toggleSaved(word, selected, is_button_gone)
	if word == "" then
		return self:notify(_("Nothing to save."))
	end
	self:getEarlierSave(word) -- as long as it is not the new one
	local save, message = self:getSave(word), nil
	if save then
		local is_undone
		is_undone, message = save.take_back()
		self.saves[word] = not is_undone and save or nil
	else
		self.saves[word], message = self:saveWord(word, selected)
	end
	self:updateSaveButtons()
	if message or is_button_gone then
		self:notify(message or save and _("No longer saved.") or _("Saved ✓"))
	end
	return true
end

function FloatingDictionary:updateSaveButtons()
	local card, menu = self.current_popup, self.action_menu_popup
	local step = self.cascade_history[#self.cascade_history] or menu and menu.lookup
	if not step then
		return
	end
	local entry = step.entries[step.index]
	if card then
		local is_tab = card.kindle_tabs ~= nil
		card:updateButton(self:newButton(self:getActionById(ACTION_VOCABULARY), is_tab, step, entry))
	end
	if menu then
		menu:updateButton(ACTION_VOCABULARY, self:getSave(self:getWordToSave(step, entry)) ~= nil)
	end
end

-- "Add Note" counterpart to the existing highlightSelection above: restores
-- the snapshotted selection and calls straight into KOReader's own
-- ReaderHighlight:addNote, exactly the same native entry point the stock
-- "Highlight / Add Note / Search" prompt itself uses for its own "Add Note"
-- option, so note-taking behaves identically (same edit dialog, same
-- storage) whether it was reached from there or from this card.
function FloatingDictionary:addNoteForSelection(dict_self)
	local highlight = self:restoreSelection(dict_self)
	local selected = highlight and highlight.selected_text
	if not (selected and selected.pos0 and selected.pos1 and highlight.addNote) then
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
			-- KOReader may first ask for the style, and needs the selection for that. Up to v2025.10 it never asks.
			self.selection_in_use = highlight.showHighlightPrompt and highlight.selected_text
		end)
		self:forgetSelection()

		if not ok then
			logger.warn("FloatingDictionary: addNoteForSelection failed:", err)
		end
	end)

	return true
end

-- Reader interactions --------------------------------------------------------

function FloatingDictionary:clearOriginalHighlight(dict_self)
	-- Not dict_self.highlight: KOReader drops that reference when a
	-- cross-reference is followed, while the word is still marked in the book.
	local highlight = self.ui and self.ui.highlight
	local selected = highlight and highlight.selected_text
	-- KOReader may still be asking for the style of the highlight that it is to become.
	if highlight and not (selected and selected == self.selection_in_use) then
		-- KOReader only forgets the selection while this is set.
		highlight.hold_pos = highlight.hold_pos or highlight.selected_text
		pcall(highlight.clear, highlight)
	end
	if dict_self then
		dict_self.highlight = nil
	end
end

-- What to search for, to translate or to save: the word that was looked up, or the text as it is printed, if that differs.
-- For its dictionaries, KOReader takes all dashes and typographic quotation marks out of a selection: "river—which" becomes
-- "riverwhich", which is nowhere in the book. But "l'eau" is looked up as "eau", which is also the better word to save.
-- selected: KOReader's selected text, if the word was selected in the book
function FloatingDictionary:getPrintedText(dict_self, word, selected)
	local text = util.cleanupSelectedText(selected and selected.text or "")
	if text:find(word, 1, true) or dict_self:cleanSelection(text) ~= word then -- not that: the reader has changed the word
		text = word
	end
	return TextUtil.trimPunctuation((text:gsub("%s+", " ")))
end

-- Marks the text everywhere in the book, with KOReader's bar of arrows for going from one place to the next, or lists the
-- places, if the reader has chosen that for KOReader's own search. The magnifier on the bar opens the form for the search.
-- This ends the look-up. Windows of KOReader's would hide the places, and take the marks away when they are closed.
function FloatingDictionary:searchBook(dict_self, text)
	local has_ended = self:closeSession()
	DictQuickLookup:onHoldClose(true) -- all of them, without touching the selection
	self:endLookup(dict_self, has_ended)
	local search = self.ui.search
	local ticked, usual = search.current_search_type or {}, search.default_search_type or {}
	if text == "" then
		return true
	elseif G_reader_settings:has("fulltext_search_type") then
		-- KOReader since the end of 2026 remembers what is ticked, and any search goes by it.
		search:searchText(text)
	elseif search.whole_words or search.case_insensitive == false or search.use_regex -- up to v2025
		or ticked.flags ~= usual.flags or ticked.regex ~= usual.regex then
		-- A search from outside the form would take away what the reader has ticked there.
		search:onShowFulltextSearchInput(text)
	else
		search:searchText(text)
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

-- word: what is looked up. KOReader says if it has been selected in the book; only older versions do not for a phrase. Any
-- other selection is a leftover, such as the text of a highlight after "Copy" in its menu, or the place of a long-press
-- that did not hit a word: it has nothing to do with a word that was typed in.
function FloatingDictionary:rememberSelection(dict_self, word)
	local highlight = self:getActiveHighlight(dict_self)
	local selected = highlight and highlight.selected_text
	if not highlight or not dict_self.highlight
		and not (selected and dict_self:cleanSelection(util.cleanupSelectedText(selected.text or "")) == word) then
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

-- For when the selection has become a highlight. The card may still be open beside it, if that was done from the small
-- menu: there is nothing left to do for its own "Highlight".
function FloatingDictionary:forgetSelection()
	self.selection_snapshot = nil
	local card = self.current_popup
	if card then
		local button = self:newButton(self:getActionById(ACTION_HIGHLIGHT), card.kindle_tabs ~= nil)
		button.disabled = true
		card:updateButton(button)
	end
end

-- KOReader's window for short messages has a single line, and cuts off what does not fit.
function FloatingDictionary:notify(message)
	local line = TextWidget:new({ text = message, face = Notification.face })
	local room = Screen:getWidth() - 2 * (Notification.margin + Notification.padding)
	local fits = line:getSize().w <= room
	line:free()
	UIManager:show(fits and Notification:new({ text = message }) or InfoMessage:new({ text = message, timeout = 4 }))
	return true
end

function FloatingDictionary:highlightSelection(dict_self, dict_close_callback)
	local highlight = self:restoreSelection(dict_self)
	local selected = highlight and highlight.selected_text
	if not (selected and selected.pos0 and selected.pos1) then
		if dict_close_callback then
			self:endLookup(dict_self, dict_close_callback)
		end
		return self:notify(_("No selection to highlight."))
	end

	UIManager:scheduleIn(0.05, function()
		local ok, err = pcall(function()
			if type(highlight.showHighlightPrompt) == "function" then
				highlight:showHighlightPrompt(function(...)
					self:forgetSelection()
					if dict_close_callback then
						pcall(dict_close_callback, ...)
					end
				end)
				self.selection_in_use = highlight.selected_text -- nil, unless KOReader asks for the style first
			elseif type(highlight.saveHighlight) == "function" then
				local index = highlight:saveHighlight(true)
				if type(highlight.clear) == "function" then
					highlight:clear()
				end
				self:forgetSelection()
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

-- Opens the Wikipedia articles found for the card's word, in a window that leaves the selected word in the book visible
-- (boxes: its place on the screen). KOReader calls the function given with its LookupWikipedia event when they are
-- closed: the word stays marked in the book until then.
function FloatingDictionary:lookupWikipedia(dict_self, search_text, boxes, dict_close_callback)
	local function finish()
		-- From the small menu, the card is still open, or KOReader's window if the card is turned off. Both end the lookup
		-- themselves, and their "Highlight" needs the selection.
		if not self.current_popup and not isDictionaryWindowOpen() then
			self:endLookup(dict_self, dict_close_callback)
		elseif dict_close_callback then
			pcall(dict_close_callback)
		end
	end

	search_text = trim(search_text)
	if search_text ~= "" and self.ui and self.ui.wikipedia then
		self:restoreSelection(dict_self)
		-- true: it is clean already, and KOReader is not to take its dashes out.
		self.ui:handleEvent(Event:new("LookupWikipedia", search_text, true, boxes, false, nil, finish))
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

-- What other plugins offer for the entry that a step of the look-up shows: a list of buttons (see pluginbuttons.lua),
-- which has them by the id of their action as well.
function FloatingDictionary:findPluginButtons(dict_self, step)
	if not self:isShowExternalButtonsEnabled() then
		return {}
	end
	local entry, session = step.entries[step.index], self.cascade_history
	local window = PluginButtons.newWindow({
		ui = self.ui,
		dialog = dict_self.dialog,
		highlight = step.highlight,
		word = step.word,
		results = step.results,
		dict_index = indexOf(step.results, entry),
		word_boxes = step.boxes,
		selected_link = step.link,
	}, entry, function(no_clear)
		if #session == 0 and UIManager:isWidgetShown(dict_self.dict_window) then
			dict_self.dict_window:onClose(no_clear) -- the card is turned off
		elseif #session > 0 and self.cascade_history == session then -- and not closed yet
			if no_clear and self.ui.highlight then
				self.ui.highlight.hold_pos = nil -- see runExternalButtonCallback
				self:closeSession()()
			else
				self:popCard()
			end
		end
	end)
	local buttons = PluginButtons.find(window)
	self:getExternalActions()
	self:addExternalActions(buttons)
	for i = 1, #buttons do
		buttons["ext:" .. buttons[i].key] = buttons[i]
	end
	return buttons
end

-- A button of the card. All of them close it, but "Save".
function FloatingDictionary:runAction(action_id, step, entry)
	local dict_self = self.cascade_dict_self
	if action_id == ACTION_VOCABULARY then
		return self:toggleSaved(self:getWordToSave(step, entry), step.selected)
	elseif action_id == ACTION_SEARCH_BOOK then
		return self:searchBook(dict_self, step.text)
	end

	local function proceed()
		local has_ended = self:closeSession()
		if action_id == ACTION_HIGHLIGHT then
			return self:highlightSelection(dict_self, has_ended)
		elseif action_id == ACTION_WIKIPEDIA then
			return self:lookupWikipedia(dict_self, step.text, step.boxes, has_ended)
		end
		self:endLookup(dict_self, has_ended)
		return self:translateText(step.text)
	end

	if action_id == ACTION_WIKIPEDIA or action_id == ACTION_TRANSLATE then
		-- If there is no connection and the reader does not want one, the card stays as it is. If there is one after a while,
		-- the card may be closed, or another one open.
		local session = self.cascade_history
		require("ui/network/manager"):runWhenOnline(function()
			if self.cascade_history == session then
				proceed()
			end
		end)
		return true
	end
	return proceed()
end

-- The buttons of the card for one entry: those at the bottom; those in the tab row of the Kindle style, which has all of
-- them but the arrows; and those that another plugin has for this look-up only.
function FloatingDictionary:newCardButtons(step, entry)
	local dict_self = self.cascade_dict_self
	local tabs = self:getPopupStyle() == Card.STYLE_KINDLE and { { id = "dictionary", label = _("Dictionary"), active = true } } or nil
	local at_bottom, transient = {}, {}
	local from_plugins = self:findPluginButtons(dict_self, step)
	local function newPluginButton(id, is_tab)
		local found = from_plugins[id]
		local button = found and self:newButton({ id = id, label = found.label }, is_tab, step, entry)
		if button then
			button.disabled = found.is_disabled
			button.callback = function()
				return self:runExternalButtonCallback(dict_self, found)
			end
		end
		return button
	end
	for _, found in ipairs(from_plugins) do
		if found.is_transient then
			table.insert(transient, newPluginButton("ext:" .. found.key))
		end
	end
	for _, action in ipairs(self:getVisibleActions()) do
		local is_arrow = action.kind == "nav_prev" or action.kind == "nav_next"
		local is_tab = tabs and not is_arrow
		local button
		if action.kind == "external_button" then
			button = newPluginButton(action.id, is_tab) -- nil if it is not for this word
		else
			button = self:newButton(action, is_tab, step, entry)
			button.callback = function()
				if is_arrow then
					return self:showEntry(step.index + (action.kind == "nav_next" and 1 or -1))
				end
				return self:runAction(action.id, step, entry)
			end
			if is_arrow then
				button.disabled = #step.entries < 2
			elseif action.id == ACTION_HIGHLIGHT then -- a word that was typed is nowhere to be highlighted
				button.disabled = not (self.selection_snapshot and self.selection_snapshot.selected_text)
			end
		end
		if button and not is_tab then
			table.insert(at_bottom, button)
		elseif button and not button.disabled then
			table.insert(tabs, button)
		end
	end
	table.insert(transient, step.help_button)
	return at_bottom, tabs, transient
end

-- The names of the dictionaries that are switched on for this book, in the reader's order.
function FloatingDictionary:getDictionariesOfBook()
	local disabled, names = self.ui.dictionary.doc_disabled_dicts or {}, {}
	for _, name in ipairs(self:getDictionaryOrderSetting()) do
		if not disabled[name] then
			table.insert(names, name)
		end
	end
	return names
end

-- What the dictionaries say about a word, without showing anything: the entries as a look-up in the book would get
-- them, or nil. Asks the dictionaries that are switched on for this book, or all of them for a word of another one.
-- "rivers" is answered with "river", but not "ripe", which happens to look like it.
function FloatingDictionary:findEntries(word, is_of_another_book)
	local dictionary = self.ui.dictionary
	local names = is_of_another_book and self:getDictionaryOrderSetting() or self:getDictionariesOfBook()
	if #names == 0 then
		return nil -- to KOReader, an empty list means all of them
	end

	local message = dictionary.lookup_progress_msg
	dictionary.lookup_progress_msg = nil
	fastdict_shared.no_look_alikes = true
	local ok, results = pcall(dictionary.startSdcv, dictionary, word, names, true)
	fastdict_shared.no_look_alikes = false
	dictionary.lookup_progress_msg = message
	if not ok then
		logger.warn("FloatingDictionary: look-up failed:", results)
		return nil
	end
	local entries = {}
	for _, entry in ipairs(results or {}) do
		if entry.definition and entry.definition ~= "" and self:isSameWord(word, entry) then
			table.insert(entries, entry)
		end
	end
	if #entries == 0 then
		-- Most dictionaries have "don't", which KOReader makes of the "don’t" of a book when it looks a word up.
		local plain = word:gsub("’", "'")
		return plain ~= word and self:findEntries(plain, is_of_another_book) or nil
	end

	-- KOReader prepares entries for its window (style sheets, markup in dictionaries of plain text) with a function
	-- that it keeps to itself.
	local tidyMarkup = userpatch.getUpValue(dictionary.stardictLookup, "tidyMarkup")
	if tidyMarkup then
		return tidyMarkup(entries)
	end
	for _, entry in ipairs(entries) do
		entry.is_html = CardHtml.isHtml(entry.definition)
	end
	return entries
end

-- A card for one entry, as the reader's settings want it. number and count: which of the entries it is. fields: where
-- it stands, and what its buttons do.
function FloatingDictionary:newCard(word, result, number, count, fields)
	local definition, is_html = CardHtml.withoutSounds(result.definition), result.is_html
	if not definition:find("%S") then
		definition, is_html = _("No definition."), false
	end

	local pronunciation
	local html = is_html and definition or CardHtml.fromText(definition)
	if is_html and self:getPopupStyle() == Card.STYLE_KINDLE then
		pronunciation, html = CardHtml.takePronunciation(html)
	end

	-- The reader sees when the entry is not for the very word that they asked for.
	local headword, asked_word, note = trim((result.word or word or ""):gsub("%s+", " ")), trim((word or ""):gsub("%s+", " ")), nil
	if result.no_result or TextUtil.hasWord(headword, asked_word) then
		asked_word = nil
	elseif result.is_similar_word and not TextUtil.sameBeginning(asked_word, headword) then
		local chars = TextUtil.chars(asked_word)
		local shown = #chars > 30 and table.concat(chars, "", 1, 30) .. "…" or asked_word
		asked_word, note = nil, T(_("No entry for “%1”. Similar word:"), BD.wrap(shown))
	end

	local card = self:getPage(html, is_html and result.css, result.dictionary_resource_directory)
	for name, value in pairs({
		word = headword,
		asked_word = asked_word,
		is_similar_word = result.is_similar_word or not self:isSameWord(word, result),
		note = note,
		pronunciation = pronunciation and util.htmlEntitiesToUtf8(pronunciation),
		counter = number > 0 and count > 1 and number .. "/" .. count or nil,
		dictionary_name = not result.no_result and result.dict ~= "" and result.dict or nil,
		result_number = number,
		result_count = count,
		card_height_ratio = self:getCardHeightRatio(),
		border_thickness = self:getPopupBorderThickness(),
		border_color = self:getPopupBorderColor(),
	}) do
		card[name] = value
	end
	for name, value in pairs(fields) do
		card[name] = value
	end
	return Card:new(card)
end

-- The text of an entry in the look that the reader has chosen, as Card.newPage() takes it.
-- css, folder: the style sheet and the pictures of its dictionary, if it has any
function FloatingDictionary:getPage(html, css, folder)
	local style_id, font_family = self:getPopupStyle(), Card.getFontFamily(self)
	local face_css, face = Card.getFontCss(font_family)
	return {
		html_body = html,
		css = CardHtml.getCss({
			face_css = face_css,
			face = face,
			list_indent = Card.getListIndent(font_family),
			style_id = style_id,
			justify = G_reader_settings:nilOrTrue("dict_justify"),
			html = html,
			css = css,
		}),
		html_resource_directory = folder,
		style_id = style_id,
		font_family = font_family,
		font_size = self:getPopupFontSize(),
	}
end

-- The results of a look-up that the card pages through: by the rank of their
-- dictionary (see getDictionaryRankMap) and, within one dictionary, the entry for
-- the word itself before entries that only list it as a synonym ("the" also leads
-- to "jukes, the"). If no dictionary has the word, the one that says so.
function FloatingDictionary:sortEntries(results, word)
	local rank_map = self:getDictionaryRankMap()
	local folded_word = TextUtil.foldCase(word)
	local items = {}
	for index, entry in ipairs(results or {}) do
		if not entry.no_result then
			table.insert(items, {
				entry = entry,
				index = index,
				rank = rank_map[entry.dict] or math.huge,
				closeness = (entry.word == word and 0)
					or (TextUtil.foldCase(entry.word) == folded_word and 1)
					or 2,
			})
		end
	end
	table.sort(items, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.closeness ~= b.closeness then
			return a.closeness < b.closeness
		end
		return a.index < b.index
	end)
	local entries = {}
	for i, item in ipairs(items) do
		entries[i] = item.entry
	end
	return #entries > 0 and entries or { results and results[1] }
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

-- The word to save for a step of the look-up: the headword of its entry
-- ("river" for "rivers"), as the dictionary writes it, so that a review finds
-- the same entry again; what was looked up when the entry is about another word.
function FloatingDictionary:getWordToSave(step, entry)
	if entry and entry.word and self:isSameWord(step.word, entry) then
		-- Some dictionaries number the words that are spelt alike: "light(1)", "light(2)".
		local headword = trim((entry.word:gsub("%s*%(%d+%)%s*$", "")))
		if headword ~= "" then
			return headword
		end
	end
	return step.text
end

-- Shows the answer to a look-up in place of KOReader's window: called by the patched showDict (see patchDictionary) for
-- a word in the book as well as for one in the definition on the card.
function FloatingDictionary:showPreview(dict_self, word, results, boxes, link, dict_close_callback)
	if self.pending_cascade_step and self.cascade_history[1] then
		dict_self.highlight = dict_self.highlight or self.cascade_history[1].highlight
	end
	local step = {
		word = word,
		results = results,
		link = link,
		dict_close_callback = dict_close_callback,
		entries = self:sortEntries(results, word),
		index = 1,
		start_at = 0,
		highlight = dict_self.highlight, -- KOReader's, if the word can be highlighted
	}
	local steps = self.cascade_history
	if self.pending_cascade_step and #steps > 0 then
		self.pending_cascade_step = false
		-- The card stays where it is: `boxes` can only be the place of a link in the definition. The small menu goes until
		-- the reader comes back, because it is about the word in the book.
		step.boxes = steps[#steps].boxes
		steps[#steps].start_at = self.current_popup and self.current_popup:getPosition() or 0
		if #steps == 1 then
			steps[1].has_small_menu = self.action_menu_popup ~= nil
		end
		self:closeActionMenu()
	else
		self:closeSession()()
		if self.assistant_cleanup then -- its answer has never come, or is still open
			self.assistant_cleanup.has_ended()
			self.assistant_cleanup = nil
		end
		steps = self.cascade_history
		step.boxes = boxes
		step.selected = self.selection_snapshot and self.selection_snapshot.selected_text
		self.cascade_dict_self = dict_self
		self.cascade_anchor_top = Card.hasMoreRoomAbove(boxes)
	end
	step.text = self:getPrintedText(dict_self, word, step.selected)
	table.insert(steps, step)
	if step.entries[1].no_result or step.entries[1].dict == "" then
		self:addHelp(step)
	end
	return self:showStep(false)
end

-- Nothing was found: says why, if that is the lack of a dictionary, and offers what may help.
function FloatingDictionary:addHelp(step)
	local dict_self = self.cascade_dict_self
	local text, button = LookupHelp.find(dict_self, function()
		if self.cascade_history[#self.cascade_history] == step then
			self.pending_cascade_step = false -- it takes the place of this one
			dict_self:onLookupWord(step.word, true, step.boxes, step.highlight, step.link)
		end
	end)
	if text then
		step.entries = { { dict = "", word = step.word, definition = text, no_result = true } }
	end
	step.help_button = button or {
		id = "change_word",
		label = _("Change the word…"),
		callback = function()
			return self:changeWord(step.word)
		end,
	}
end

-- Shows the card of the last step in the place of the one that is open. direction: as animateShow() takes it; without
-- one there is no animation.
function FloatingDictionary:showStep(direction)
	local steps = self.cascade_history
	local step = steps[#steps]
	local entry = step.entries[step.index]
	local trail = {}
	for i, earlier in ipairs(steps) do
		trail[i] = earlier.word
	end
	local actions, tabs, transient = self:newCardButtons(step, entry)
	local saved = not entry.no_result and self:getEarlierSave(self:getWordToSave(step, entry))
	local saved_note
	if saved and saved.last_ts > 0 then
		local date = datetime.secondsToDate(saved.last_ts)
		local title = not saved.is_this_book and WordStore.titleOf(saved)
		saved_note = title and T(_("Saved on %1 in “%2”"), date, BD.wrap(title)) or T(_("Saved on %1"), date)
	end
	local card = self:newCard(step.word, entry, step.index, #step.entries, {
		saved_note = saved_note,
		boxes = step.boxes,
		anchor_top = self.cascade_anchor_top,
		popup_position_mode = self:getPopupPositionMode(),
		start_at = step.start_at,
		breadcrumb_labels = trail,
		kindle_tabs = tabs,
		actions = actions,
		extra_actions = transient,
		breadcrumb_callback = function(index)
			return self:goBackTo(index)
		end,
		heading_callback = function(area)
			return self:showEntryMenu(step, area)
		end,
		prev_callback = #step.entries > 1 and function(start_at)
			return self:showEntry(step.index - 1, start_at)
		end or nil,
		next_callback = #step.entries > 1 and function()
			return self:showEntry(step.index + 1)
		end or nil,
		lookup_word_callback = function(text)
			return self:lookupInDefinition(text)
		end,
		link_tapped_callback = function(link)
			return self:followDictionaryLink(entry.dict, link)
		end,
		hold_outside_callback = function(ges)
			return self:restartSelection(ges)
		end,
		close_preview_callback = function()
			return self:popCard()
		end,
	})

	self:closeCard()
	self.current_popup = card
	if direction == nil then
		UIManager:show(card)
	else
		FloatingDictAnim.animateShow(card, direction)
	end
	self:keepActionMenuOnTop()
	self:updateSaveButtons()
	return true
end

-- Another entry for the same word. After the last one comes the first.
function FloatingDictionary:showEntry(index, start_at)
	local step = self.cascade_history[#self.cascade_history]
	step.index = (index - 1) % #step.entries + 1
	step.start_at = start_at or 0
	return self:showStep()
end

-- Back to an earlier word of the trail, as the reader left it.
function FloatingDictionary:goBackTo(index)
	local steps = self.cascade_history
	while #steps > index do
		local step = table.remove(steps)
		if step.dict_close_callback then
			pcall(step.dict_close_callback)
		end
	end
	self:showStep(true)
	if #steps == 1 and steps[1].has_small_menu then
		self:showSmallMenu(self.cascade_dict_self, steps[1])
	end
	return true
end

-- What a tap on the heading opens.
function FloatingDictionary:showEntryMenu(step, area)
	local word = self:getWordToSave(step, step.entries[step.index])
	local actions = {
		{
			text = _("Change the word…"),
			callback = function()
				return self:changeWord(step.word)
			end,
		},
		{
			text = _("Open in KOReader's window"),
			callback = function()
				return self:openInFullWindow()
			end,
		},
	}
	if self:getEarlierSave(word) then
		table.insert(actions, 1, {
			text = _("Show the saved word"),
			callback = function()
				return WordReview:showWord(self, word)
			end,
		})
	end
	if not Device:isTouchDevice() then -- the keys do not reach the buttons of the card
		local is_reached = { [ACTION_NAV_PREV] = true, [ACTION_NAV_NEXT] = true, change_word = true }
		for __, buttons in ipairs({ self:newCardButtons(step, step.entries[step.index]) }) do
			for __, button in ipairs(buttons) do
				if button.callback and not button.disabled and not is_reached[button.id] then
					local text = button.label or self:getActionById(button.id).label
					table.insert(actions, { text = text, callback = button.callback })
				end
			end
		end
	end
	self.entry_menu = EntryMenu.show(area, step.entries, step.index, function(index)
		return self:showEntry(index)
	end, actions)
	return true
end

-- The word in KOReader's box for look-ups, to be put right there. What is found for it becomes the next step.
function FloatingDictionary:changeWord(word)
	local dict_self = self.cascade_dict_self
	self.pending_cascade_step = #self.cascade_history > 0
	dict_self:onShowDictionaryLookup(word)
	local dialog = dict_self.dictionary_lookup_dialog
	if dialog and dialog:getInputText() == "" then -- older versions of KOReader do not take the word
		dialog:setInputText(word)
	end
	return true
end

-- The entry in KOReader's own window instead, with all that this can do.
function FloatingDictionary:openInFullWindow()
	local step = self.cascade_history[#self.cascade_history]
	local dict_self, selection = self.cascade_dict_self, self.selection_snapshot
	local results, first = {}, indexOf(step.results, step.entries[step.index])
	for i = 1, #step.results do
		results[i] = step.results[(first + i - 2) % #step.results + 1]
	end
	-- The window takes the mark off the word in the book when it is closed, if it knows of it.
	dict_self.highlight = dict_self.highlight or selection and selection.selected_text and selection.highlight or nil
	return self.original_showDict(dict_self, step.word, results, step.boxes, step.link, self:closeSession())
end

-- A word selected in the definition. KOReader looks it up as if it had been selected in the book, and the flag tells
-- showPreview() that it was not. With the review card, there is no session to go on with.
function FloatingDictionary:lookupInDefinition(text)
	local dict_self = self.ui and self.ui.dictionary
	if not text or text == "" or not dict_self then
		return true
	end

	local n_steps = #self.cascade_history
	self.pending_cascade_step = n_steps > 0
	-- KOReader calls this when the look-up is cancelled, by a tap or in its form for a word without results. It would also
	-- take the mark off the word in the book, whose card is still open: so it is not told about the selection.
	local function hasEnded()
		if #self.cascade_history == n_steps then
			self.pending_cascade_step = false
		end
	end

	-- onLookupWord's signature has changed across KOReader versions:
	--   older: (word, box, highlight, link)
	--   newer: (word, is_sane, box, highlight, link)
	--   newest: (word, is_sane, box, highlight, link, dict_close_callback)
	-- debug.getinfo tells us how many declared params this build has (the
	-- colon-defined method includes an implicit leading `self`), so we call
	-- with the matching shape instead of guessing and risking a double fire.
	local nparams
	local info_ok, info = pcall(debug.getinfo, dict_self.onLookupWord, "u")
	if info_ok and info then
		nparams = info.nparams
	end
	logger.dbg("FloatingDictionary: lookupInDefinition text=", text, "nparams=", nparams)

	local ok, err
	if nparams and nparams >= 6 then
		ok, err = pcall(function()
			dict_self:onLookupWord(text, false, nil, nil, nil, nparams > 6 and n_steps > 0 and hasEnded or nil)
		end)
	else
		ok, err = pcall(function()
			dict_self:onLookupWord(text, nil, nil, nil)
		end)
	end
	if not ok then
		logger.warn("FloatingDictionary: onLookupWord failed:", err)
		self.pending_cascade_step = false
	end

	return true
end

-- A cross-reference tapped in a definition. KOReader looks it up in the same dictionary only.
function FloatingDictionary:followDictionaryLink(dictionary, link)
	local dict_self = self.ui and self.ui.dictionary
	if dict_self and dict_self.onHtmlDictionaryLinkTapped then
		self.pending_cascade_step = #self.cascade_history > 0
		dict_self:onHtmlDictionaryLinkTapped(dictionary, link)
	end
	return true
end

-- Word review -----------------------------------------------------------------

function FloatingDictionary:closeReviewCard()
	local card = self.review_card
	self.review_card = nil
	if card then
		UIManager:close(card)
	end
	return true
end

-- A card in the middle of the page with a word to remember. A saved word comes as a question first, in the sentence that
-- it was found in, and its meaning when the reader asks for it.
-- row: the word as wordstore.lua has it, or only { word = } for one from a dictionary
-- index: which of the entries to show, or 0 for the question
function FloatingDictionary:showReviewCard(row, entries, index, start_at)
	local function show(new_index, new_start_at)
		return self:showReviewCard(row, entries, new_index, new_start_at)
	end
	local function showNext()
		return show(index % #entries + 1)
	end
	local function showPrevious(previous_starts_at)
		return show((index - 2) % #entries + 1, previous_starts_at)
	end

	local entry, buttons = entries[index], {}
	if index == 0 then
		entry = {
			word = row.word,
			definition = CardHtml.fromSentence(row.context or _("Do you remember what it means?"), row.context_word or row.word),
			is_html = true,
		}
		table.insert(buttons, { id = "show_meaning", label = _("Show meaning"), callback = showNext })
	else
		local function newArrow(id, callback)
			local button = self:newButton(self:getActionById(id))
			button.callback = callback
			return #entries > 1 and self:isActionVisible(id) and button or nil
		end
		table.insert(buttons, newArrow(ACTION_NAV_PREV, showPrevious))
		if row.book then
			table.insert(buttons, {
				id = "mastered",
				label = row.mastered and _("Mastered ✓") or _("Mark as Mastered"),
				callback = function()
					if not WordStore.setMastered(row, not row.mastered) then
						return self:notify(_("The change could not be saved."))
					end
					self.review_card:updateButton({
						id = "mastered",
						label = row.mastered and _("Mastered ✓") or _("Mark as Mastered"),
					})
					return true
				end,
			})
		end
		table.insert(buttons, newArrow(ACTION_NAV_NEXT, showNext))
	end

	local card = self:newCard(row.word, entry, index, #entries, {
		center_on_screen = true,
		custom_title = _("Word to review"),
		start_at = start_at,
		actions = buttons,
		next_callback = (index == 0 or #entries > 1) and showNext or nil,
		prev_callback = index > 0 and #entries > 1 and showPrevious or nil,
		lookup_word_callback = function(text)
			self:closeReviewCard()
			return self:lookupInDefinition(text)
		end,
		link_tapped_callback = function(link)
			self:closeReviewCard()
			return self:followDictionaryLink(entry.dict, link)
		end,
		hold_outside_callback = function(ges)
			return self:restartSelection(ges)
		end,
		close_preview_callback = function()
			return self:closeReviewCard()
		end,
	})
	self:closeReviewCard()
	self.review_card = card
	UIManager:show(card)
	return true
end

-- =============================================================================
-- FastDict: instant (in-process) dictionary lookups.
--
-- After the plugin FastDict by asxelot, https://github.com/asxelot/fastdict.koplugin,
-- GNU General Public License, version 3: see LICENSES/GPL-3.0.txt.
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
-- touches the look-up session or the card.
-- =============================================================================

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

	-- Once a dictionary was downloaded, KOReader calls this a second time, to read
	-- the list of the dictionaries anew.
	local init = ReaderDictionary.init
	ReaderDictionary.init = function(rd, ...)
		if rd.data_dir and fastdict_shared.engine then
			fastdict_shared.engine:reset()
		end
		return init(rd, ...)
	end

	-- It outlives this book, so it does not hold on to `self`.
	ReaderDictionary.rawSdcv = function(rd, words, dict_names, fuzzy_search, lookup_progress_msg)
		local function sdcv(...)
			return fastdict_shared.orig_rawSdcv(rd, ...)
		end

		local found, unread
		local names_in_order = dict_names
		if FloatingDictionary:isFastDictEnabled() and not fastdict_shared.session_disabled then
			local ok, results, more = pcall(function()
				local engine = FloatingDictionary:getFastDictEngine(rd)
				names_in_order = dict_names and engine:order_names(dict_names)
				return engine:lookup_words(words, dict_names, fuzzy_search)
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
		if not found and fastdict_shared.no_look_alikes then
			found, unread = {}, dict_names
			for index = 1, #words do
				found[index] = {}
			end
		elseif not found then
			local cancelled, results = sdcv(words, dict_names, fuzzy_search, lookup_progress_msg)
			-- A pattern such as "riv*" asked for whatever it found.
			if not fuzzy_search or engine_mod.is_special_query(words[1] or "") then
				markSimilarWords(results)
			end
			return cancelled, results
		end

		local cancelled = #unread > 0 and addSdcvResults(
			sdcv, found, words, names_in_order, unread, fuzzy_search, lookup_progress_msg)
		markSimilarWords(found)
		local all_found = true
		for _, entries in ipairs(found) do
			all_found = all_found and #entries > 0
		end
		if cancelled or all_found or not fuzzy_search or fastdict_shared.no_look_alikes then
			return cancelled, found
		end

		-- No dictionary has the word: sdcv looks for words that are like it.
		local results
		cancelled, results = sdcv(words, dict_names, true, lookup_progress_msg)
		markSimilarWords(results, found)
		return cancelled, results
	end
end

-- Makes the index files of all dictionaries. rebuild: also those that are there already.
function FloatingDictionary:buildFastDictCaches(rebuild)
	local rd = self.ui and self.ui.dictionary
	if not rd then
		return
	end
	local info = InfoMessage:new({ text = _("FastDict: building dictionary index caches…") })
	UIManager:show(info)
	UIManager:forceRePaint() -- the first time takes a while
	UIManager:nextTick(function()
		local started = time.now()
		local ok, unread = pcall(function()
			local engine = self:getFastDictEngine(rd)
			return rebuild and engine:rebuild_all() or engine:build_all()
		end)
		UIManager:close(info)
		local text
		if ok then
			text = T(_("FastDict: caches ready (%1 s)."), string.format("%.1f", time.to_s(time.now() - started)))
			if #unread > 0 then
				text = text .. "\n\n" .. T(_("KOReader's own search (sdcv) still answers for: %1"), table.concat(unread, ", "))
			end
		else
			logger.warn("FastDict: building the caches failed:", unread)
			text = T(_("FastDict: cache build failed: %1"), tostring(unread))
		end
		UIManager:show(InfoMessage:new({ text = text }))
	end)
end

function FloatingDictionary:genFastDictMenu()
	local function isEnabled()
		return self:isFastDictEnabled()
	end
	return {
		{
			text = _("Enable instant lookups"),
			checked_func = isEnabled,
			callback = function()
				self:setFastDictEnabled(not self:isFastDictEnabled())
			end,
		},
		{
			text = _("Build index caches now"),
			enabled_func = isEnabled,
			callback = function()
				self:buildFastDictCaches(false)
			end,
		},
		{
			text = _("Rebuild index caches"),
			enabled_func = isEnabled,
			callback = function()
				self:buildFastDictCaches(true)
			end,
			separator = true,
		},
		{
			text_func = function()
				if not self:isFastDictEnabled() then
					return _("Status: off — using sdcv")
				elseif fastdict_shared.session_disabled then
					return _("Status: error — using sdcv (see log)")
				elseif not fastdict_shared.engine then
					return _("Status: idle (loads on first lookup)")
				end
				local n_ok, n_bad = 0, 0
				for _i, dictionary in ipairs(fastdict_shared.engine:status()) do
					if dictionary.supported then
						n_ok = n_ok + 1
					else
						n_bad = n_bad + 1
					end
				end
				return T(_("Dictionaries: %1 via FastDict, %2 via sdcv"), n_ok, n_bad)
			end,
			keep_menu_open = true,
			callback = function() end,
		},
	}
end

return FloatingDictionary
