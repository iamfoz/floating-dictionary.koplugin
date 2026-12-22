--[[--
Text helpers shared by the card, the look-ups and Word Review.

They work on characters, not on bytes, so that accented and non-Latin text is
neither cut in the middle of a letter nor compared wrongly. Without KOReader's
utf8proc library (as in run_tests.lua) only ASCII letters have a case.
--]]--

local TextUtil = {}

local ok_utf8proc, Utf8Proc = pcall(require, "ffi/utf8proc")

-- The characters of a text. Bytes that are not UTF-8 are left out.
function TextUtil.chars(text)
	local chars = {}
	for char in tostring(text or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		chars[#chars + 1] = char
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

-- The first letter as a capital, for a button without room for its name.
function TextUtil.initial(text)
	local first = chars_of(text)[1]
	return first and TextUtil.upper(first) or "?"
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
