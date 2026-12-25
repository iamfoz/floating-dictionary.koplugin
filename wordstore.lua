--[[--
wordstore.lua -- the words saved for review, of all books.

They are kept in one file in KOReader's settings folder, each with the book it
comes from. A book is recognised by the checksum KOReader makes of its content,
so its words stay with it when the file is renamed or moved, or when KOReader's
folder for book metadata is changed. They also outlive the book itself.

Up to version 6.2.4 every book had a file of its own in its metadata folder, and
the words were lost with that folder. Those files are read once and then left
as they are, for anyone who goes back to an older version.
--]]--

local DataStorage = require("datastorage")
local DocSettings = require("docsettings")
local dump = require("dump")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local sha2 = require("ffi/sha2")
local util = require("util")

local WordStore = {}

local OLD_FILE_NAME = "wordreview_history.lua"

-- Everything that is in the file:
--   books     a list of { md5, file, title, authors, words = { [word] = entry } }
--   imported  [path of an older version's file] = { modified, digest, at }: when
--             that file was written, what is in it, and when it was read
--   cleared   when all words were deleted
-- An entry is { word, count, last_ts, context, context_word, mastered }: the word
-- once more, how often and when it was last saved, its sentence, the word as it
-- stands in that sentence, and whether it has been learnt. Words that differ in a
-- capital are two words: "Weg" and "weg", "Polish" and "polish". Entries are
-- replaced and never altered, so that a change can be taken back.
local store
local n_words_in_file = 0
local file_stamp -- of the file, when it was last read or written here
local unreadable = {} -- [path of an older version's file] = when it was written
local has_looked_everywhere = false -- whether importAllOldFiles() has run in this session

local function filePath()
	return DataStorage:getSettingsDir() .. "/floatingdictionary_words.lua"
end

local function isFile(path)
	return lfs.attributes(path, "mode") == "file"
end

local function namesIn(folder)
	local names = {}
	pcall(function()
		for name in lfs.dir(folder) do
			names[#names + 1] = name
		end
	end)
	return names
end

-- A file that holds nothing but a Lua table. Whatever else may be in it cannot
-- reach anything: metadata folders travel with books.
local function readTable(path)
	local chunk, err = loadfile(path, "t", {})
	if not chunk then
		return nil, err
	end
	local ok, data = pcall(chunk)
	if ok and type(data) == "table" then
		return data
	end
	return nil, ok and "not a table" or data
end

-- Changes when somebody else has written the file.
local function getFileStamp()
	local file = lfs.attributes(filePath())
	return file and file.modification .. "/" .. file.size
end

-- An entry as it should be, whatever was read. Nil if there is no word in it.
local function cleanEntry(entry, key)
	if type(entry) ~= "table" then
		return nil
	end
	local function text(value)
		return type(value) == "string" and value ~= "" and value or nil
	end
	local word = util.trim(text(entry.word) or text(key) or "")
	if word == "" then
		return nil
	end
	local context = text(entry.context)
	return {
		word = word,
		count = tonumber(entry.count) or 1,
		last_ts = tonumber(entry.last_ts) or 0,
		context = context,
		context_word = context and text(entry.context_word),
		mastered = entry.mastered == true or nil,
	}
end

local function cleanWords(words)
	local clean = {}
	for key, entry in pairs(type(words) == "table" and words or {}) do
		entry = cleanEntry(entry, key)
		if entry then
			clean[entry.word] = entry
		end
	end
	return clean
end

-- One entry from two of the same word. It has only been learnt if both say so.
local function mergeEntries(a, b, count)
	if not a then
		return b
	end
	local later, earlier = a, b
	if b.last_ts > a.last_ts then
		later, earlier = b, a
	end
	local with_context = later.context and later or earlier
	return {
		word = later.word,
		count = count,
		last_ts = later.last_ts,
		context = with_context.context,
		context_word = with_context.context_word,
		mastered = a.mastered and b.mastered,
	}
end

local function countWords(books)
	local n = 0
	for _, book in ipairs(books) do
		for _ in pairs(book.words) do
			n = n + 1
		end
	end
	return n
end

-- Writes a file so that it is either complete or not there at all.
-- Returns whether all of it is in the file, or the error.
local function writeCompletely(path, text)
	local file, err = io.open(path, "wb")
	if not file then
		return false, err
	end
	local written, write_err = file:write(text)
	local flushed, flush_err = file:flush()
	local synced, sync_err = ffiUtil.fsyncOpenedFile(file)
	local closed, close_err = file:close()
	if not synced then -- some file systems cannot do it
		logger.dbg("FloatingDictionary: could not sync", path, sync_err)
	end
	if written and flushed and closed and lfs.attributes(path, "size") == #text then
		return true
	end
	os.remove(path)
	return false, write_err or flush_err or close_err or "incomplete"
end

WordStore.writeFile = writeCompletely

-- Saves all words. The file from before is kept as a second copy, and takes over
-- if this one should ever be unreadable. Returns whether it worked.
local function save(may_get_shorter)
	local books = {}
	for _, book in ipairs(store.books) do
		if next(book.words) then
			books[#books + 1] = book
		end
	end
	local n_words = countWords(books)
	if n_words < n_words_in_file and not may_get_shorter then
		logger.err("FloatingDictionary: not saving", n_words, "words over", n_words_in_file)
		return false
	end

	local text = "return " .. dump({
		version = 1,
		books = books,
		imported = store.imported,
		cleared = store.cleared,
	}) .. "\n"
	-- Lua cannot load a file with more than about 32000 words.
	local loadable, err = loadstring(text)
	local path = filePath()
	local new_path, old_path = path .. ".new", path .. ".old"
	local ok = loadable and true or false
	if ok then
		ok, err = writeCompletely(new_path, text)
	end
	if ok then
		if isFile(path) then
			os.rename(path, old_path)
		end
		ok, err = os.rename(new_path, path)
		if not ok then
			os.remove(new_path)
			if not isFile(path) then
				os.rename(old_path, path)
			end
		end
	end
	if not ok then
		logger.warn("FloatingDictionary: could not save the words:", err)
		return false
	end
	pcall(ffiUtil.fsyncDirectory, path)
	n_words_in_file = n_words
	file_stamp = getFileStamp()
	return true
end

-- Puts entries in place of others, and saves. Each change is { book, key, entry },
-- without an entry to remove the word. If it cannot be saved, nothing changes:
-- the list never shows what would be gone after a restart.
local function applyChanges(changes)
	local before = {}
	local removes = false
	for i, change in ipairs(changes) do
		before[i] = change.book.words[change.key]
		change.book.words[change.key] = change.entry
		removes = removes or change.entry == nil
	end
	if save(removes) then
		return true
	end
	for i = #changes, 1, -1 do
		changes[i].book.words[changes[i].key] = before[i]
	end
	return false
end

-- The record of a book, made if needed. Two files with the same checksum are the
-- same book; the path only counts for a book whose checksum is not known.
local function findBook(id, may_create)
	local by_path
	for _, book in ipairs(store.books) do
		if id.md5 and book.md5 == id.md5 then
			return book
		end
		if id.file and book.file == id.file and not (id.md5 and book.md5) then
			by_path = by_path or book
		end
	end
	if by_path or not may_create then
		return by_path
	end
	local book = { md5 = id.md5, file = id.file, title = id.title, authors = id.authors, words = {} }
	table.insert(store.books, book)
	return book
end

-- Reads a file of an older version, and returns whether that brought anything new.
-- Nothing in it may undo what was done here since: words that were deleted stay
-- deleted. A file that was read before and has changed since was written by an older
-- version in the meantime, and only what that one added counts. The same file in
-- another place comes from a folder that was renamed or copied.
local function importFile(path, id)
	local modified = lfs.attributes(path, "modification")
	local known = store.imported[path]
	if not modified or known and known.modified == modified or unreadable[path] == modified then
		return false
	end
	local data, err = readTable(path)
	local file = data and io.open(path, "rb")
	if not file then
		logger.warn("FloatingDictionary: cannot read", path, err)
		unreadable[path] = modified
		return false
	end
	local digest = sha2.sha256(file:read("*a"))
	file:close()
	for _, other in pairs(store.imported) do
		if not known and other.digest == digest then
			store.imported[path] = { modified = modified, digest = digest, at = other.at }
			return false
		end
	end

	local read_until = math.max(known and known.at or 0, store.cleared or 0)
	local book
	for key, old_entry in pairs(type(data.words) == "table" and data.words or {}) do
		local entry = cleanEntry(old_entry, key)
		if entry and (read_until == 0 or entry.last_ts > read_until) then
			book = book or findBook(type(id) == "function" and id() or id, true)
			local present = book.words[entry.word]
			book.words[entry.word] = mergeEntries(present, entry,
				present and (known and math.max(present.count, entry.count) or present.count + entry.count))
		end
	end
	store.imported[path] = { modified = modified, digest = digest, at = os.time() }
	return true
end

-- The title and the authors of a book as KOReader shows them, with the user's own
-- corrections. Without readable metadata, the title is the name of the file.
local function describeContent(settings, file)
	local ok, props = pcall(function()
		local BookInfo = require("apps/filemanager/filemanagerbookinfo")
		return BookInfo.extendProps(settings and settings:readSetting("doc_props"), file)
	end)
	if ok then
		return props.display_title, props.authors
	end
	return file:match("([^/]+)%.[^./]+$") or file:match("[^/]*$")
end

-- What a metadata folder says about its book. `file` is the book it seems to
-- belong to.
local function describeBook(folder, file)
	local metadata = file and DocSettings.getSidecarFilename(file)
	if not (metadata and isFile(folder .. "/" .. metadata)) then
		metadata = nil
		for _, name in ipairs(namesIn(folder)) do
			local extension = name:match("^metadata%.(.+)%.lua$")
			if extension then
				metadata = name
				file = folder:gsub("%.sdr$", "") .. "." .. extension
			end
		end
	end
	local ok, settings = false, nil
	if metadata then
		ok, settings = pcall(DocSettings.openSettingsFile, folder .. "/" .. metadata)
	end
	settings = ok and settings or nil
	local hash_folder = DataStorage:getDocSettingsHashDir()
	if not settings and folder:sub(1, #hash_folder) == hash_folder then
		return { md5 = folder:match("([^/]+)%.sdr$") } -- all that is known of a book that was reset
	end
	if not (file and isFile(file)) then
		file = settings and settings:readSetting("doc_path") or file or folder:gsub("%.sdr$", "")
	end
	local title, authors = describeContent(settings, file)
	return {
		md5 = settings and settings:readSetting("partial_md5_checksum"),
		file = file,
		title = title,
		authors = authors,
	}
end

-- Finds the files of older versions: in KOReader's two folders for metadata, and
-- in the folders that hold the books of its history. Any others are found when
-- their book is opened. Returns whether there was anything new.
local function importAllOldFiles()
	has_looked_everywhere = true
	local has_new_words = false
	local folders = {}
	for _, root in ipairs({ DataStorage:getDocSettingsDir(), DataStorage:getDocSettingsHashDir() }) do
		util.findFiles(root, function(path, name)
			if name == OLD_FILE_NAME then
				folders[#folders + 1] = path:sub(1, -#name - 2)
			end
		end)
	end
	local book_of, seen = {}, {}
	for _, item in ipairs(require("readhistory").hist or {}) do
		book_of[DocSettings:getSidecarDir(item.file, "doc")] = item.file
		book_of[DocSettings:getSidecarDir(item.file, "dir")] = item.file
	end
	for _, file in pairs(book_of) do
		local parent = ffiUtil.dirname(file)
		if not seen[parent] then
			seen[parent] = true
			for _, name in ipairs(namesIn(parent)) do
				if name:match("%.sdr$") and isFile(parent .. "/" .. name .. "/" .. OLD_FILE_NAME) then
					folders[#folders + 1] = parent .. "/" .. name
				end
			end
		end
	end
	for _, folder in ipairs(folders) do
		local ok, is_new = pcall(importFile, folder .. "/" .. OLD_FILE_NAME, function()
			return describeBook(folder, book_of[folder])
		end)
		if not ok then
			logger.warn("FloatingDictionary: could not import the words in", folder, is_new)
		end
		has_new_words = has_new_words or ok and is_new
	end
	return has_new_words
end

-- What KOReader knows about the book that is open, if any.
local function describeOpenBook(ui)
	local document = ui and ui.document
	if not (document and document.file) then
		return nil
	end
	return {
		md5 = ui.doc_settings and ui.doc_settings:readSetting("partial_md5_checksum"),
		file = document.file,
		title = ui.doc_props and ui.doc_props.display_title,
		authors = ui.doc_props and ui.doc_props.authors,
	}
end

-- Reads what an older version has left in the metadata folders of one book.
-- Returns whether there was anything new.
local function importOldFilesOf(id)
	local folders = {
		DocSettings:getSidecarDir(id.file, "doc"),
		DocSettings:getSidecarDir(id.file, "dir"),
	}
	if id.md5 then
		folders[3] = ("%s/%s/%s.sdr"):format(DataStorage:getDocSettingsHashDir(), id.md5:sub(1, 2), id.md5)
	end
	local has_new_words = false
	for _, folder in ipairs(folders) do
		has_new_words = importFile(folder .. "/" .. OLD_FILE_NAME, id) or has_new_words
	end
	return has_new_words
end

-- Reads the file once more if somebody else has written it since: KOReader in a
-- second window, or a program that keeps two devices alike. Every change made
-- here is in the file already. The records of the books stay the same tables,
-- because the rows of a list refer to them.
local function readChanges()
	local stamp = getFileStamp()
	local data = stamp and stamp ~= file_stamp and readTable(filePath())
	if not data or type(data.books) ~= "table" then
		return -- nothing new, or not complete yet
	end
	file_stamp = stamp
	for _, book in ipairs(store.books) do
		book.words = {}
	end
	for _, book in ipairs(data.books) do
		local words = findBook(book, true).words
		for word, entry in pairs(cleanWords(book.words)) do
			words[word] = entry -- one by one: two records in the file may be one here
		end
	end
	store.imported = type(data.imported) == "table" and data.imported or {}
	store.cleared = data.cleared
	n_words_in_file = countWords(store.books)
end

local function load(ui)
	if store then
		return readChanges()
	end
	local path = filePath()
	for _, candidate in ipairs({ path, path .. ".old" }) do
		if isFile(candidate) then
			local data, err = readTable(candidate)
			if data and type(data.books) == "table" then
				store = data
				break
			end
			logger.err("FloatingDictionary: cannot read", candidate, err)
			os.rename(candidate, candidate .. ".corrupt")
		end
	end
	local is_first_time = not store
	store = store or {}
	store.books = store.books or {}
	store.imported = type(store.imported) == "table" and store.imported or {}
	for _, book in ipairs(store.books) do
		book.words = cleanWords(book.words)
	end
	n_words_in_file = countWords(store.books)
	file_stamp = getFileStamp()
	if is_first_time then
		local open_book = describeOpenBook(ui)
		if open_book then
			importOldFilesOf(open_book)
		end
		importAllOldFiles()
		-- If this fails, the words are still in the files they came from.
		save()
	end
end

-- A record that is this book's although its checksum is another one or not known: the file was replaced by a new edition
-- and the book reset, or an older version has left no more than a folder of that name.
local function findFormerRecord(id)
	local by_folder = {}
	for _, place in ipairs({ "doc", "dir" }) do
		by_folder[DocSettings:getSidecarDir(id.file, place):match("^(.*)%.sdr$") or ""] = true
	end
	for _, book in ipairs(store.books) do
		if book.file and (book.file == id.file and book.title and book.title == id.title
			or not book.md5 and by_folder[book.file]) then
			return book
		end
	end
end

-- The record of the book that is open, if any.
local function openBook(ui, may_create)
	local id = describeOpenBook(ui)
	if not id then
		return nil
	end
	if importOldFilesOf(id) then
		save()
	end
	local known = findBook(id)
	local former = not known and findFormerRecord(id)
	local book = known or former or findBook(id, may_create)
	if book then
		book.md5, book.file = id.md5 or book.md5, id.file
		book.title, book.authors = id.title or book.title, id.authors or book.authors
	end
	if former then
		save() -- otherwise the file would go on giving these words to another book, see readChanges
	end
	return book
end

-- What the list and the cards show of a word. It stands for the word in the calls
-- below as well.
local function makeRow(book, key, entry, is_this_book)
	return {
		book = book,
		key = key,
		word = entry.word,
		count = entry.count,
		last_ts = entry.last_ts,
		context = entry.context,
		context_word = entry.context_word,
		mastered = entry.mastered == true,
		is_this_book = is_this_book,
	}
end

--- Saves a word for review. Saving it again makes it count for more, and brings
-- it back if it was marked as learnt.
-- @param ui the reader, with the book that the word is saved for
-- @string word
-- @string context the sentence it stands in, if there is one
-- @string context_word the word as it is written there ("rivers" for "river")
-- @treturn function takes this back, and returns whether that worked; or nil if
-- the word could not be saved
function WordStore.add(ui, word, context, context_word)
	load(ui)
	word = util.trim(word)
	local book = word ~= "" and openBook(ui, true)
	if not book then
		return nil
	end
	local before = book.words[word]
	local entry = cleanEntry({
		word = word,
		count = before and before.count + 1,
		last_ts = os.time(),
		context = context,
		context_word = context_word,
	})
	if before and not entry.context then
		entry.context, entry.context_word = before.context, before.context_word
	end
	if not applyChanges({ { book = book, key = word, entry = entry } }) then
		return nil
	end
	return function()
		load()
		return applyChanges({ { book = book, key = word, entry = before } })
	end
end

--- Whether a word is saved for the book that is open.
function WordStore.has(ui, word)
	load(ui)
	local book = openBook(ui)
	return book ~= nil and book.words[word] ~= nil
end

--- All saved words, the last saved one first.
-- @param ui the reader or the file browser
-- @bool only_this_book leaves out the words of the other books
-- @string word leaves out all other words
function WordStore.rows(ui, only_this_book, word)
	load(ui)
	-- Once in every session: some books may have been out of reach the first time, on a memory card for example.
	if not only_this_book and not word and not has_looked_everywhere and importAllOldFiles() then
		save()
	end
	local this_book = openBook(ui)
	local rows = {}
	for _, book in ipairs(only_this_book and { this_book } or store.books) do
		for key, entry in pairs(book.words) do
			if not word or key == word then
				rows[#rows + 1] = makeRow(book, key, entry, book == this_book)
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.last_ts ~= b.last_ts then
			return a.last_ts > b.last_ts
		end
		return a.key < b.key
	end)
	return rows
end

--- The last time a word was saved, in any book, or nil. It is asked for in every look-up, so it does not start the search
-- for the files of older versions, which can take a while.
function WordStore.lastSave(ui, word)
	if not store and not isFile(filePath()) then
		return nil
	end
	return WordStore.rows(ui, false, word)[1]
end

--- The number of words that have been learnt.
function WordStore.countMastered()
	load()
	local n = 0
	for _, book in ipairs(store.books) do
		for _, entry in pairs(book.words) do
			n = n + (entry.mastered and 1 or 0)
		end
	end
	return n
end

--- Marks a word as learnt, or not.
-- @treturn bool whether it is saved
function WordStore.setMastered(row, mastered)
	load()
	local before = row.book.words[row.key]
	if not before then
		return false
	end
	local entry = util.tableDeepCopy(before)
	entry.mastered = mastered and true or nil
	if not applyChanges({ { book = row.book, key = row.key, entry = entry } }) then
		return false
	end
	row.mastered = mastered and true or false
	return true
end

--- Deletes words.
-- @treturn bool whether they are gone
function WordStore.remove(rows)
	load()
	local changes = {}
	for i, row in ipairs(rows) do
		changes[i] = { book = row.book, key = row.key }
	end
	return applyChanges(changes)
end

--- Deletes all words, those in the files of older versions included.
-- @treturn bool whether they are gone
function WordStore.removeAll()
	load()
	local before = store.cleared
	store.cleared = os.time() -- for old files that have not been found yet
	if not WordStore.remove(WordStore.rows()) then
		store.cleared = before
		return false
	end
	for path in pairs(store.imported) do
		os.remove(path)
		if not isFile(path) then
			store.imported[path] = nil
		end
	end
	-- The second time puts an empty list in the place of the second copy too.
	save(true)
	return true
end

--- The title and the authors of a word's book, as KOReader shows them now. For a
-- book that is gone: as they were.
function WordStore.titleOf(row)
	local book = row.book
	if book.file and isFile(book.file) and DocSettings:hasSidecarFile(book.file) then
		local ok, settings = pcall(DocSettings.open, DocSettings, book.file)
		local md5 = ok and settings:readSetting("partial_md5_checksum")
		if ok and not (md5 and book.md5 and md5 ~= book.md5) then -- or another book has taken its place
			book.title, book.authors = describeContent(settings, book.file)
		end
	end
	return book.title, book.authors
end

return WordStore
