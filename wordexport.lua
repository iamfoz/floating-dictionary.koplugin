--[[--
wordexport.lua -- writes the saved words to a file for Anki, or for a spreadsheet: one line for each word, with its
definition, its sentence and its book, separated by tabs. The lines at the beginning tell Anki how to read it.
--]]--

local CardHtml = require("cardhtml")
local DataStorage = require("datastorage")
local InfoMessage = require("ui/widget/infomessage")
local T = require("ffi/util").template
local TextUtil = require("textutil")
local UIManager = require("ui/uimanager")
local WordStore = require("wordstore")
local util = require("util")
local _ = require("l10n").gettext

local WordExport = {}

local FILE_NAME = "floatingdictionary_words.tsv"
-- Without the names of the columns: with them, Anki leaves the back of its usual cards empty, as it has no "Definition".
local HEADER = "#separator:tab\n#html:true\n"
local SECONDS_AT_A_TIME = 1 -- between two looks at whether the reader wants to stop

-- A field of the file. text is HTML already.
local function newField(text)
	text = text:gsub("[\r\n\t]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
	return text:find('"', 1, true) and '"' .. text:gsub('"', '""') .. '"' or text
end

-- A quotation mark needs no escape in a text, and would look odd in a spreadsheet.
local function escape(text)
	return (CardHtml.escape(text):gsub("&quot;", '"'))
end

-- The entry without what is of no use outside KOReader: pictures, sounds, and links to other entries.
local function getDefinition(entry)
	local definition = CardHtml.withoutSounds(entry.definition)
	if not entry.is_html then
		return (escape(definition):gsub("%s+$", ""):gsub("\r?\n", "<br>"))
	end
	return (definition:gsub("<!%-%-.-%-%->", ""):gsub("<[sS][tT][yY][lL][eE][^<>]*>.-</[sS][tT][yY][lL][eE]>", "")
		:gsub("</?(%a+)[^<>]*>", function(name)
			name = name:lower()
			if name == "a" or name == "img" or name == "link" or name == "html" or name == "body" then
				return ""
			end
		end))
end

-- The same word may have been saved in several books. Anki knows a card by its first field, so there is one line for all.
local function mergeRows(rows)
	local words, by_word = {}, {}
	for _i, row in ipairs(rows) do
		if not by_word[row.word] then
			by_word[row.word] = {}
			table.insert(words, by_word[row.word])
		end
		table.insert(by_word[row.word], row)
	end
	for _i, same in ipairs(words) do
		table.sort(same, function(a, b) return a.last_ts > b.last_ts end)
	end
	return words
end

-- books: { [book] = { title, authors } } of those that the export has come across
local function newLine(plugin, rows, books)
	local sentences, titles, authors = {}, {}, {}
	local is_of_this_book = false
	local function add(list, text)
		if text and text ~= "" and not util.arrayContains(list, text) then
			table.insert(list, text)
		end
	end
	for _i, row in ipairs(rows) do
		is_of_this_book = is_of_this_book or row.is_this_book
		add(sentences, row.context and TextUtil.mark(row.context, row.context_word or row.word, function(found)
			return "<b>" .. escape(found) .. "</b>"
		end, escape))
		books[row.book] = books[row.book] or { WordStore.titleOf(row) }
		local title, author = books[row.book][1], books[row.book][2]
		add(titles, title and escape(title))
		add(authors, author and escape((author:gsub("\n", ", "))))
	end
	local entries = plugin:findEntries(rows[1].word, not is_of_this_book)
	local fields = {
		escape(rows[1].word),
		entries and getDefinition(entries[1]) or "",
		table.concat(sentences, "<br>"),
		table.concat(titles, "; "),
		table.concat(authors, "; "),
		rows[1].last_ts > 0 and os.date("%Y-%m-%d", rows[1].last_ts) or "",
	}
	for i, field in ipairs(fields) do
		fields[i] = newField(field)
	end
	return table.concat(fields, "\t") .. "\n"
end

--- Writes the file, and says where it is. The last one is replaced. A tap on the message about the progress stops it.
-- @param plugin the FloatingDictionary
-- @param rows the words, as wordstore.lua has them
-- @param window the list of the words; the export ends with it
function WordExport.run(plugin, rows, window)
	local words = mergeRows(rows)
	local lines, books = { HEADER }, {}
	local path = DataStorage:getFullDataDir() .. "/" .. FILE_NAME
	local message, is_stopped

	local function show(text, is_progress)
		if message then
			message.dismiss_callback = nil
			UIManager:close(message)
		end
		message = InfoMessage:new({
			text = text,
			dismiss_callback = is_progress and function()
				message, is_stopped = nil, true
			end or nil,
		})
		UIManager:show(message)
	end

	local index = 1
	local function goOn()
		if is_stopped or not UIManager:isWidgetShown(window) then
			return
		end
		local began = os.time()
		while words[index] and os.time() - began <= SECONDS_AT_A_TIME do
			lines[index + 1] = newLine(plugin, words[index], books)
			index = index + 1
		end
		if words[index] then
			show(T(_("Looking up the saved words: %1 of %2.\nTap to stop."), index - 1, #words), true)
			UIManager:scheduleIn(0.1, goOn)
		elseif WordStore.writeFile(path, table.concat(lines)) then
			show(T(_("%1 word(s) exported to this file:\n%2\n\nCopy it to a computer and open it with File > Import in Anki, or in a spreadsheet."), #words, path))
		else
			show(T(_("The file could not be written:\n%1"), path))
		end
	end
	show(T(_("Looking up the saved words: %1 of %2.\nTap to stop."), 0, #words), true)
	UIManager:scheduleIn(0.1, goOn)
end

return WordExport
