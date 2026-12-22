--[[--
What the card says and offers when there is no dictionary to look a word up in.
--]]--

local IsoLanguage = require("ui/data/isolanguage")
local Menu = require("ui/widget/menu")
local UIManager = require("ui/uimanager")
local _ = require("l10n").gettext

local LookupHelp = {}

-- KOReader's list of the languages that it has dictionaries for. It is long, so it opens at the language of the book, or
-- else at that of KOReader.
local function getLanguages(dictionary)
	local languages = dictionary:_genDownloadDictionariesMenu()
	local names = {} -- of the languages in that list, by their code
	for __, download in ipairs(require("ui/data/dictionaries")) do
		local language = (download.ifo_lang or ""):match("^%a+")
		if language then
			names[language] = download.lang_in
		end
	end
	local book = dictionary.ui and dictionary.ui.doc_props
	for __, language in ipairs({ book and book.language or "", G_reader_settings:readSetting("language") or "C" }) do
		language = language == "C" and "en" or IsoLanguage:getBCPLanguageTag(language:lower():match("^%a*"))
		for index, item in ipairs(languages) do
			if item.text == names[language] then
				languages.current = index
				return languages
			end
		end
	end
	return languages
end

--- Finds out whether any dictionary is missing or switched off.
-- @param dictionary KOReader's ReaderDictionary
-- @param try_again function that looks the word up again; it is called once there is a dictionary
-- @treturn string what to say, or nil if there are dictionaries
-- @treturn table a button for the card
function LookupHelp.find(dictionary, try_again)
	local installed, enabled = dictionary:getNumberOfDictionaries()
	local function onChange()
		if select(2, dictionary:getNumberOfDictionaries()) > 0 then
			try_again()
		end
	end

	if installed == 0 then
		return _("No dictionary is installed yet. KOReader can download free ones for many languages."), {
			id = "download_dictionaries",
			label = _("Download dictionaries"),
			callback = function()
				local list
				list = Menu:new({
					title = _("Download dictionaries"),
					item_table = getLanguages(dictionary),
					covers_fullscreen = true,
					is_borderless = true,
					is_popout = false,
					close_callback = function()
						if not UIManager:isWidgetShown(list) then -- it is called for a tap on a language as well
							onChange()
						end
					end,
				})
				UIManager:show(list)
				return true
			end,
		}
	elseif enabled == 0 then
		return _("All dictionaries are switched off."), {
			id = "choose_dictionaries",
			label = _("Choose dictionaries"),
			callback = function()
				dictionary:showDictionariesMenu(onChange)
				return true
			end,
		}
	end
end

return LookupHelp
