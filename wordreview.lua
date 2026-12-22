--[[--
wordreview.lua -- picks the word that is shown for review when a book is opened
or the device wakes up, and has the menu for all of this. The words themselves
are kept by wordstore.lua, and wordscreens.lua shows the list of them.
--]]--

local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local T = require("ffi/util").template
local WordScreens = require("wordscreens")
local WordStore = require("wordstore")
local _ = require("l10n").gettext

-- Without this, the "random" words are the same ones in the same order every time that KOReader is started.
math.randomseed(os.time())

local WordReview = {}

-- Persisted, user-facing toggles: whether the review popup should be shown
-- automatically when a book is opened, and/or whenever KOReader wakes up
-- from suspend. Two fully independent settings -- either, both, or neither
-- can be on at once. Off by default would defeat the point of a discovery
-- feature, so both default to *on* (nilOrTrue), same convention as every
-- other boolean setting in this plugin.
WordReview.SETTING_ENABLED_ON_OPEN = "floatingdictionary_wordreview_on_open"
WordReview.SETTING_ENABLED_ON_RESUME = "floatingdictionary_wordreview_on_resume"

-- Where the words come from: "saved" for those that the reader saved in this book, "random" for any word of the
-- dictionaries, "both" for a random one when there is no saved one.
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
	return self.SOURCE_MODE_SAVED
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
		},
		{
			text = _("Flashcards"),
			keep_menu_open = true,
			callback = function()
				self:showFlashcards(plugin)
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
	-- tap (see main.lua:saveWord).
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

-- The word to review now, or nil if there is none: a saved one as wordstore.lua has it, or only { word = "..." } for a
-- random one. The source mode decides where it comes from: "saved" never falls back to a random word.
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

-- Shows the card with a word to review, if there is one and the reader wants it.
-- trigger: "open" when a book has been opened, "resume" when the device has woken up
function WordReview:maybeShowReview(plugin, trigger)
	local is_wanted = trigger == "resume" and self:isEnabledOnResume() or trigger == "open" and self:isEnabledOnOpen()
	if not is_wanted then
		return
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
			-- Only a word that the reader has met before is worth a question.
			plugin:showReviewCard(choice, entries, choice.book and 0 or 1)
			return
		end
	end
end

-------------------------------------------------------------------------------
-- The screens, see wordscreens.lua
-------------------------------------------------------------------------------

function WordReview:showManageWordsScreen(plugin)
	return WordScreens.showWords(plugin)
end

function WordReview:showFlashcards(plugin)
	return WordScreens.showFlashcards(plugin)
end

return WordReview
