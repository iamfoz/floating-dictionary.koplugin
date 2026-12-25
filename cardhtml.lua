--[[--
cardhtml.lua -- turns an entry of a dictionary into the page that the card shows: its HTML and its style sheet.
Nothing in here needs KOReader, so run_tests.lua can test it.
--]]--

local TextUtil = require("textutil")

local CardHtml = {}

function CardHtml.escape(text)
	return (tostring(text or ""):gsub("[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

-- Does this look like HTML? Only for entries that did not come with an answer to that from KOReader.
function CardHtml.isHtml(text)
	return tostring(text or ""):find("</?%a[^<>]*>") ~= nil
end

local SOUNDS = { wav = true, mp3 = true, ogg = true, oga = true, opus = true, spx = true, m4a = true, aac = true, flac = true, wma = true }

local function isSound(name)
	return SOUNDS[(name:match("^[^\n]*%.(%w+)%s*$") or ""):lower()] == true
end

-- Leaves out the recordings that some entries name or link to, as nothing here can play them: "<rref>river.wav</rref>",
-- "[s]river.wav[/s]", and links around the picture of a loudspeaker. A link around a text loses only the link.
function CardHtml.withoutSounds(text)
	text = tostring(text or ""):gsub("%[s%]([^%[%]]*)%[/s%]", function(name)
		return isSound(name) and "" or nil
	end):gsub("<rref[^<>]*>([^<>]*)</rref>", function(name)
		return isSound(name) and "" or nil
	end)
	return (text:gsub("(<[aA]%s[^<>]*[^/<>]>)(.-)</[aA]>", function(tag, content)
		local target = tag:match("[hH][rR][eE][fF]%s*=%s*[\"']([^\"']*)") or ""
		if target:find("^sound:") or isSound(target) then
			local label = content:gsub("<[^<>]*>", "")
			return label:find("%S") and not isSound(label) and content or ""
		end
	end))
end

-- Plain text of our own page. Each line of Hebrew, Arabic and the like runs in the direction of its first letter, as in
-- KOReader's own window.
local function newText(html)
	if not html:find("[\214-\223]") then -- the first byte of the letters from U+0580 to U+07FF
		return '<div class="floatingdictionary-text">' .. html .. "</div>"
	end
	return ((html .. "\n"):gsub("([^\n]*)\n", function(line)
		return '<div class="floatingdictionary-text" dir="auto">' .. (line:find("%S") and line or "&#160;") .. "</div>"
	end))
end

-- Plain text, with its own line breaks, blank lines and indents.
function CardHtml.fromText(text)
	text = tostring(text or ""):gsub("\r\n?", "\n"):gsub("\t", "    "):gsub("%s+$", "")
	return newText(CardHtml.escape(text))
end

-- A sentence from a book, with one word of it in bold.
function CardHtml.fromSentence(sentence, word)
	return newText(TextUtil.mark(sentence, word, function(found)
		return "<b>" .. CardHtml.escape(found) .. "</b>"
	end, CardHtml.escape))
end

-- Takes the pronunciation out of the beginning of an entry, so that it can stand beside the headword. Only when it comes
-- away cleanly: a single element that holds nothing but text and has no brackets around it.
-- Returns the pronunciation (or nil) and what is left of the entry.
function CardHtml.takePronunciation(html)
	local from, to, text
	local at = 1
	while true do
		local first, last, class, content = html:find('<span[^<>]-class%s*=%s*"([^"]*)"[^<>]*>([^<]*)', at)
		if not first or first > 400 then
			break
		end
		if class:find("%f[%w]pron%f[%W]") then
			if from then
				return nil, html -- one of several
			end
			from, to = first, select(2, html:find("^</span>", last + 1))
			text = content:gsub("^%s+", ""):gsub("%s+$", "")
			if not to or text == "" then
				return nil, html
			end
		end
		at = last + 1
	end
	if not from or html:sub(1, from - 1):find("[%(%[{/]%s*$") or html:find("^%s*[%)%]}/,;]", to + 1) then
		return nil, html
	end
	return text, html:sub(1, from - 1) .. html:sub(to + 1)
end

-- Some dictionaries come without a style sheet although their entries are written for one. These rules stand in for the
-- best known of them (its class names are hw for the headword, ctx, pron, phg for phrases, and so on).
local KNOWN_CLASSES = { "hw", "pron", "ctx", "ib", "ql", "phg" }
local KNOWN_CLASSES_CSS = [[
ol, ul { margin: 0.25em 0 0.35em 0; }
li { margin: 0.18em 0; }
.hw { font-size: 1.15em; font-weight: bold; }
.ctx, .gr, .use, .ge, .la { font-size: 0.85em; font-style: italic; }
.pron { font-size: 0.9em; }
.d { font-size: 0.85em; }
.num { font-size: 0.95em; font-weight: bold; }
.rm { font-weight: bold; }
.a { font-size: 0.9em; font-weight: bold; }
.w { font-size: 0.9em; font-style: italic; }
.xr { font-style: italic; }
.s1 { display: block; margin: 0.15em 0 0.35em 0; }
.ib { display: block; margin: 0.25em 0 0.45em 0.8em; font-size: 0.92em; }
.phg { display: block; margin-top: 0.6em; font-size: 0.95em; }
.sub { display: block; margin-left: 0.8em; margin-top: 0.15em; }
.et { display: block; margin-top: 0.5em; font-size: 0.92em; }
]]

-- The style sheet of the page. fields:
--   face, face_css: the name of the font, and the rules that make it known
--   list_indent: the room for the numbers of a list, if this font needs more than usual
--   style_id: the look of the card
--   justify: straight right edges
--   html: the page; css: the style sheet that belongs to the dictionary, if it has one
function CardHtml.getCss(fields)
	local css = {
		fields.face_css or "",
		"@page { margin: 0; font-family: '" .. fields.face .. "'; }",
		-- Thai and some other languages have no spaces to break a line at.
		"body { margin: 0; line-height: 1.3; overflow-wrap: break-word; font-family: '" .. fields.face .. "'; "
			.. (fields.justify and "text-align: justify; " or "")
			.. (fields.style_id == "kindle" and "font-style: italic; " or "") .. "}",
		-- As in KOReader's own window: the numbers of a list stand in its padding, on both sides because of languages
		-- written from right to left.
		"blockquote, dd { margin: 0 1em; }",
		("ol, ul, menu { margin: 0; padding: 0 %.2fem; }"):format(math.max(1.7, fields.list_indent or 0)),
		"a[href] { color: black; }", -- MuPDF has a rule of its own for this selector, which beats one for "a"
		-- MuPDF leaves the first page empty if there is a space above a table that needs more than one.
		-- And it breaks words in the columns if it may: it makes them just as wide as their longest word, or a hair less.
		"table { border-spacing: 0; overflow-wrap: normal; }",
		"td, th { padding: 0.05em 0.3em; }",
		".floatingdictionary-text { white-space: pre-wrap; }",
	}
	if fields.style_id == "kindle" then
		css[#css + 1] = "li { margin-bottom: 0.35em; }"
	end
	if fields.css and fields.css ~= "" then
		css[#css + 1] = fields.css
		return table.concat(css, "\n")
	end

	css[#css + 1] = "p, dl { margin: 0; }"
	-- Some dictionaries put long grammatical forms in headings, which would fill the card in their usual size.
	css[#css + 1] = "h1, h2, h3, h4, h5, h6 { margin: 0.35em 0 0.25em 0; font-size: 1em; font-weight: normal; line-height: 1.25; }"
	for _, name in ipairs(KNOWN_CLASSES) do
		if fields.html:find('class%s*=%s*"' .. name .. '"') then
			css[#css + 1] = KNOWN_CLASSES_CSS
			break
		end
	end
	return table.concat(css, "\n")
end

return CardHtml
