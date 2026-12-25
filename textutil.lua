--[[--
Text helpers shared by the card, the look-ups and Word Review.

They work on characters, not on bytes, so that accented and non-Latin text is
neither cut in the middle of a letter nor compared wrongly. Without KOReader's
utf8proc library (as in run_tests.lua) only ASCII letters have a case.
--]]--

local TextUtil = {}

local ok_utf8proc, Utf8Proc = pcall(require, "ffi/utf8proc")

-- The second bytes that UTF-8 allows, for the first bytes that do not go with all of them.
local SECOND_BYTES = { [224] = "[\160-\191]", [237] = "[\128-\159]", [240] = "[\144-\191]", [244] = "[\128-\143]" }

-- The characters of a text. Bytes that are not UTF-8 are left out: utf8proc would crash on them, and an older version
-- may have cut a sentence in the middle of a letter.
function TextUtil.chars(text)
	local chars = {}
	for char in tostring(text or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		local first = char:byte()
		local length = first < 128 and 1 or first < 224 and 2 or first < 240 and 3 or 4
		if #char >= length and char:find("^." .. (SECOND_BYTES[first] or "")) then
			chars[#chars + 1] = char:sub(1, length)
		end
	end
	return chars
end

local chars_of = TextUtil.chars

function TextUtil.lower(text)
	text = table.concat(chars_of(text))
	return ok_utf8proc and Utf8Proc.lowercase(text, false) or text:lower()
end

function TextUtil.upper(text)
	text = table.concat(chars_of(text))
	return ok_utf8proc and Utf8Proc.uppercase_dumb(text) or text:upper()
end

-- The form in which two spellings of a word are compared: without upper case,
-- and with composed and decomposed accents made equal.
function TextUtil.foldCase(text)
	text = table.concat(chars_of(text))
	return ok_utf8proc and Utf8Proc.lowercase(text) or text:lower()
end

local BASE_LETTERS = {}
for base, letters in pairs({
	a = "àáâãäåāăąảạắằẳẵặấầẩẫậ", ae = "æ", c = "çćĉċč", d = "ďđð", e = "èéêëēĕėęěẻẽẹếềểễệ", g = "ĝğġģ", h = "ĥħ", i = "ìíîïĩīĭįıỉị", j = "ĵ",
	k = "ķ", l = "ĺļľŀł", n = "ñńņňŋ", o = "òóôõöøōŏőỏọốồổỗộơớờởỡợ", oe = "œ", r = "ŕŗř", s = "śŝşšș", ss = "ß", t = "ţťŧț", th = "þ",
	u = "ùúûüũūŭůűųủụưứừửữự", w = "ŵ", y = "ýÿŷỳỷỹỵ", z = "źżž",
	["α"] = "ά", ["ε"] = "έ", ["η"] = "ή", ["ι"] = "ίϊΐ", ["ο"] = "ό", ["υ"] = "ύϋΰ", ["ω"] = "ώ", ["σ"] = "ς",
	["е"] = "ё", -- as in a Russian dictionary
}) do
	for _, letter in ipairs(chars_of(letters)) do
		BASE_LETTERS[letter] = base
	end
end

-- Letters of their own that Unicode has at the end of the Cyrillic ones: they come after the letter before the "=". The number
-- is a byte that no text has, higher than any letter that can follow, so that "ґ" is after all words with "г".
for letters in ("г=ґѓ д=ђ е=є з=ѕ и=ії и=ј л=љ н=њ т=ћќ у=ў ч=џ"):gmatch("%S+") do
	local before, after = letters:match("^(.-)=(.*)$")
	for i, letter in ipairs(chars_of(after)) do
		BASE_LETTERS[letter] = before .. string.char(252 + i)
	end
end
BASE_LETTERS["й"] = "и\255" -- after "і" and "ї"

-- What a word is sorted by in an alphabetical list: "Éxito" stands among the words
-- with "e". The devices themselves have no such rules.
function TextUtil.sortKey(text)
	local chars = chars_of(TextUtil.foldCase(text))
	for i, char in ipairs(chars) do
		chars[i] = BASE_LETTERS[char] or char
	end
	return table.concat(chars)
end

-- Whether two words only differ in their endings, like the forms of one word do
-- ("sensata" and "sensato"): two thirds of the longer one are the same.
function TextUtil.sameBeginning(a, b)
	a, b = chars_of(TextUtil.foldCase(a)), chars_of(TextUtil.foldCase(b))
	local same = 0
	while a[same + 1] and a[same + 1] == b[same + 1] do
		same = same + 1
	end
	return same > 0 and same * 3 >= math.max(#a, #b) * 2
end

local function set(text)
	local members = {}
	for _, char in ipairs(chars_of(text)) do
		members[char] = true
	end
	return members
end

local ENDS_SENTENCE = set(".!?…。！？")
local FULL_WIDTH_END = set("。！？") -- not followed by a space
local CLOSING = set([["')]}»›”’」』）]])
local OPENING = set([["'([{«‹“‘„‚「『（¿¡—–-]])
local SPACES = set(" \t\r\n\194\160\226\128\175")
local BETWEEN_WORDS = set("—–…　。、，．！？：；「」『』（）《》〈〉【】") -- without any space

--- How many words a text has: "well-known" is one, and so is "river." with its mark. Chinese, Japanese and Thai do not
-- put anything between words, so that a text in these languages counts as one up to the next punctuation mark.
function TextUtil.countWords(text)
	local count, is_inside_word = 0, false
	for _, char in ipairs(chars_of(text)) do
		if SPACES[char] or BETWEEN_WORDS[char] then
			is_inside_word = false
		elseif not is_inside_word and not char:match("^[%p%c]$") and not OPENING[char] and not CLOSING[char] then
			is_inside_word = true
			count = count + 1
		end
	end
	return count
end

-- Titles that stand before a name, in the languages of the plugin and some more.
local TITLES = {}
for title in ("mr mrs ms dr prof st jr rev capt col gen lt sgt sr sra srta dra profa ud uds mme mlle hr"):gmatch("%a+") do
	TITLES[title] = true
end

local function isLowerCase(char)
	return char ~= nil and TextUtil.upper(char) ~= char
end

-- The word that ends just before the character at `index`.
local function wordBefore(chars, index)
	local first = index
	while chars[first - 1] and not SPACES[chars[first - 1]] and not OPENING[chars[first - 1]] do
		first = first - 1
	end
	return table.concat(chars, "", first, index - 1)
end

-- When a sentence ends with the character at `index`: the position of its last
-- character, closing quotes included.
local function sentenceEnd(chars, index)
	local char = chars[index]
	if char == "\n" then
		return index -- a heading or a paragraph
	end
	if not ENDS_SENTENCE[char] then
		return nil
	end
	local last = index
	while ENDS_SENTENCE[chars[last + 1]] do
		last = last + 1
	end
	local is_single_dot = char == "." and last == index
	while CLOSING[chars[last + 1]] do
		last = last + 1
	end
	if FULL_WIDTH_END[char] or not chars[last + 1] then
		return last
	end
	if not SPACES[chars[last + 1]] then
		return nil -- 3.14
	end
	local next_letter = last + 1
	while SPACES[chars[next_letter]] or OPENING[chars[next_letter]] do
		next_letter = next_letter + 1
	end
	if isLowerCase(chars[next_letter]) then
		return nil -- "Why?" she asked
	end
	if is_single_dot then
		local word = wordBefore(chars, index)
		if TITLES[word:lower()] or word:match("^%u$") and word ~= "I" then
			return nil -- Dr. Watson, J. R. R. Tolkien
		end
	end
	return last
end

local RAISED_DIGITS = set("⁰¹²³⁴⁵⁶⁷⁸⁹") -- the mark of a footnote, or of one of several entries

local function isInsideWord(char)
	return char ~= nil and not (char:match("^[%c%s%p]$") or SPACES[char] or OPENING[char] or CLOSING[char]
		or ENDS_SENTENCE[char] or RAISED_DIGITS[char])
end

--- A text without the punctuation and the spaces at both ends: “The river,” he said. as The river,” he said
function TextUtil.trimPunctuation(text)
	local chars = chars_of(text)
	local first, last = 1, #chars
	while first <= last and not isInsideWord(chars[first]) do
		first = first + 1
	end
	while last > first and not isInsideWord(chars[last]) do
		last = last - 1
	end
	return table.concat(chars, "", first, last)
end

--- Finds a word in a sentence, whatever its case. A whole word goes before a part of one: "set" stands at the end of
-- "The sunset is set.".
-- @bool only_whole do not take a part of a word
-- @treturn string the text before it, the word as it is written there, and the text after it; or nil if it is not there
function TextUtil.splitAt(sentence, word, only_whole)
	local chars, wanted = chars_of(sentence), chars_of(word)
	local function matchesAt(first)
		for i, char in ipairs(wanted) do
			local other = chars[first + i - 1]
			if other ~= char and TextUtil.lower(other) ~= TextUtil.lower(char) then
				return false
			end
		end
		return true
	end

	local found
	for first = 1, #wanted > 0 and #chars - #wanted + 1 or 0 do
		if matchesAt(first) then
			local is_whole = not isInsideWord(chars[first - 1]) and not isInsideWord(chars[first + #wanted])
			found = (is_whole or not found and not only_whole) and first or found
			if is_whole then
				break
			end
		end
	end
	if not found then
		-- Versions up to 6.2.4 saved "don't" also where the book has "don’t".
		local printed, count = tostring(word):gsub("'", "’")
		if count > 0 then
			return TextUtil.splitAt(sentence, printed, only_whole)
		end
		return nil
	end
	local last = found + #wanted - 1
	return table.concat(chars, "", 1, found - 1), table.concat(chars, "", found, last), table.concat(chars, "", last + 1)
end

--- A sentence with a word marked in all its places. A part of a word counts only if the word does not stand there by itself.
-- @tparam function mark gets the word as it is written there, and returns it with the marks
-- @tparam[opt] function escape gets the text between these places, and returns it in the form that the marks need
function TextUtil.mark(sentence, word, mark, escape)
	local parts, rest = {}, sentence
	local function addText(text)
		parts[#parts + 1] = escape and escape(text) or text
	end
	local before, found, after = TextUtil.splitAt(sentence, word)
	while before do
		addText(before)
		parts[#parts + 1] = mark(found)
		rest = after
		before, found, after = TextUtil.splitAt(rest, word, true)
	end
	addText(rest)
	return table.concat(parts)
end

--- Whether a word stands in a text by itself: "bank" does in "Bank (2)", "bank³" and "river bank", not in "banker".
function TextUtil.hasWord(text, word)
	local before, _, after = TextUtil.splitAt((tostring(text):gsub("’", "'")), (tostring(word):gsub("’", "'")))
	if not before then
		return false
	end
	before = chars_of(before)
	return not isInsideWord(before[#before]) and not isInsideWord(chars_of(after)[1])
end

--- The sentence that a word stands in, exactly as it is printed.
-- @string before the text in front of the word
-- @string word the word itself
-- @string after the text behind it
-- @int max_chars a longer sentence is cut on both sides of the word
function TextUtil.sentence(before, word, after, max_chars)
	local chars = chars_of(before)
	local word_first = #chars + 1
	for _, char in ipairs(chars_of(word)) do
		chars[#chars + 1] = char
	end
	local word_last = #chars
	for _, char in ipairs(chars_of(after)) do
		chars[#chars + 1] = char
	end

	local first, last = 1, #chars
	local starts_here, ends_here = false, false
	local index = 1
	while index <= #chars do
		local stop = sentenceEnd(chars, index)
		if stop and stop >= word_last then
			last, ends_here = stop, true
			break
		elseif stop and stop < word_first then
			first, starts_here = stop + 1, true
		end
		index = (stop or index) + 1
	end
	while SPACES[chars[first]] and first < word_first do
		first = first + 1
	end
	while SPACES[chars[last]] and last > word_last do
		last = last - 1
	end

	-- Text that was already cut when we got it.
	local cut_before = not starts_here and isLowerCase(chars[first])
	local cut_after = not ends_here and after ~= nil and after ~= "" and not ENDS_SENTENCE[chars[last]]

	if max_chars and last - first + 1 > max_chars then
		local room = math.max(0, max_chars - (word_last - word_first + 1))
		local room_before = math.min(word_first - first, math.max(math.floor(room / 2), room - (last - word_last)))
		local new_first = word_first - room_before
		local new_last = math.min(last, word_last + room - room_before)
		-- Whole words only.
		if new_first > first then
			cut_before = true
			while new_first < word_first and not SPACES[chars[new_first - 1]] do
				new_first = new_first + 1
			end
		end
		if new_last < last then
			cut_after = true
			while new_last > word_last and not SPACES[chars[new_last + 1]] do
				new_last = new_last - 1
			end
		end
		first, last = new_first, new_last
	end

	local text = table.concat(chars, "", first, last)
	text = text:gsub("[ \t\r\n]+", " "):gsub("^ ", ""):gsub(" $", "")
	return (cut_before and "…" or "") .. text .. (cut_after and "…" or "")
end

return TextUtil
