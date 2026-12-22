--[[--
cardhtml.lua -- turns an entry of a dictionary into the page that the card shows: its HTML and its style sheet.
Nothing in here needs KOReader, so run_tests.lua can test it.
--]]--

local CardHtml = {}

local function trim(text)
	return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function CardHtml.truncateHeaderText(text)
	text = trim(text)
	if text == "" then
		return text
	end

	local tokens = {}
	for token in text:gmatch("%S+") do
		table.insert(tokens, token)
		if #tokens >= 3 then
			break -- only ever need to know "more than 2" plus the first 2
		end
	end

	if #tokens <= 2 then
		return text
	end

	return tokens[1] .. " " .. tokens[2] .. "..."
end

function CardHtml.escape(text)
	text = tostring(text or "")
	text = text:gsub("&", "&amp;")
	text = text:gsub("<", "&lt;")
	text = text:gsub(">", "&gt;")
	text = text:gsub('"', "&quot;")
	return text
end

local function looksLikeHtml(text)
	return tostring(text or ""):find("<%s*[%a/][^>]*>") ~= nil
end

local function plainTextToHtml(text)
	text = CardHtml.escape(text)
	text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
	text = text:gsub("\n\n+", "</p><p>"):gsub("\n", "<br/>")
	return "<p>" .. text .. "</p>"
end

function CardHtml.fromDictionaryWithCss(definition)
	definition = tostring(definition or "")

	if looksLikeHtml(definition) then
		return definition
	end

	return plainTextToHtml(definition)
end

local function appendStyleAttr(attrs, style)
	attrs = attrs or ""

	-- Extend an existing double- or single-quoted style="..." attribute;
	-- the replacement is a function so "%" in style is never interpreted.
	local n
	local padded = " " .. attrs -- so a leading style= also matches (%s before it)
	attrs, n = padded:gsub('(%sstyle%s*=%s*)"([^"]*)"', function(pre, val)
		return pre .. '"' .. val .. "; " .. style .. '"'
	end, 1)
	if n == 0 then
		attrs, n = padded:gsub("(%sstyle%s*=%s*)'([^']*)'", function(pre, val)
			return pre .. "'" .. val .. "; " .. style .. "'"
		end, 1)
	end
	if n > 0 then
		return (attrs:sub(2))
	end

	return padded:sub(2) .. ' style="' .. style .. '"'
end

-- Fallback HTML normalization ------------------------------------------------
-- Used only when a dictionary result does not provide its own CSS. Some
-- dictionaries use heading tags for long grammatical forms; without CSS these
-- headings become too large in the preview panel.

local dictionary_class_styles = {
	hw = "font-size:1.15em; font-weight:bold;",
	ctx = "font-size:0.85em; font-style:italic;",
	pron = "font-size:0.9em;",
	gr = "font-size:0.85em; font-style:italic;",
	use = "font-size:0.85em; font-style:italic;",
	ge = "font-size:0.85em; font-style:italic;",
	la = "font-size:0.85em; font-style:italic;",
	d = "font-size:0.85em;",
	num = "font-size:0.95em; font-weight:bold;",
	rm = "font-size:1em; font-weight:bold;",
	s1 = "display:block; margin:0.15em 0 0.35em 0;",
	ib = "display:block; margin:0.25em 0 0.45em 0.8em; font-size:0.92em;",
	ql = "display:inline;",
	q = "display:inline;",
	a = "font-size:0.9em; font-weight:bold;",
	w = "font-size:0.9em; font-style:italic;",
	phg = "display:block; margin-top:0.6em; font-size:0.95em;",
	sub = "display:block; margin-left:0.8em; margin-top:0.15em;",
	et = "display:block; margin-top:0.5em; font-size:0.92em;",
	xr = "font-style:italic;",
}

local function buildStyleFromClassList(classes)
	local style_parts = {}

	for class_name in tostring(classes or ""):gmatch("%S+") do
		if dictionary_class_styles[class_name] then
			table.insert(style_parts, dictionary_class_styles[class_name])
		end
	end

	if #style_parts == 0 then
		return nil
	end

	return table.concat(style_parts, " ")
end

local function normalizeHeadingTags(html)
	html = html:gsub("<%s*[hH][1-6]([^>]*)>", function(attrs)
		return "<div"
			.. appendStyleAttr(attrs, "font-size:1em; line-height:1.25; margin:0.35em 0 0.25em 0; font-weight:normal;")
			.. ">"
	end)

	return html:gsub("</%s*[hH][1-6]%s*>", "</div>")
end

local function normalizeDictionaryClasses(html)
	return html:gsub('(<%w+)([^>]-class%s*=%s*"([^"]*)"[^>]*)(>)', function(tag, attrs, classes, close)
		local style = buildStyleFromClassList(classes)
		if style then
			return tag .. appendStyleAttr(attrs, style) .. close
		end
		return tag .. attrs .. close
	end)
end

local function normalizeDictionaryLists(html)
	html = html:gsub("<%s*[uU][lL]([^>]*)>", function(attrs)
		return "<ul" .. appendStyleAttr(attrs, "margin:0.25em 0 0.35em 1.1em; padding:0;") .. ">"
	end)

	html = html:gsub("<%s*[oO][lL]([^>]*)>", function(attrs)
		return "<ol" .. appendStyleAttr(attrs, "margin:0.25em 0 0.35em 1.1em; padding:0;") .. ">"
	end)

	return html:gsub("<%s*[lL][iI]([^>]*)>", function(attrs)
		return "<li" .. appendStyleAttr(attrs, "margin:0.18em 0;") .. ">"
	end)
end

local function shouldNormalizeFloatingDictionaryHtml(html)
	return html:find("<%s*[hH][1-6]")
		or html:find('class%s*=%s*"hw"')
		or html:find('class%s*=%s*"pron"')
		or html:find('class%s*=%s*"ctx"')
		or html:find('class%s*=%s*"ib"')
		or html:find('class%s*=%s*"ql"')
		or html:find('class%s*=%s*"phg"')
end

function CardHtml.fromDictionary(definition)
	local html = CardHtml.fromDictionaryWithCss(definition)

	if not shouldNormalizeFloatingDictionaryHtml(html) then
		return html
	end

	html = normalizeHeadingTags(html)
	html = normalizeDictionaryClasses(html)
	return normalizeDictionaryLists(html)
end

-- Per-style CSS for the header block (.floatingdictionary-word/-meta/
-- -separator) that buildPreviewPayload already generates as HTML -- this is
-- the *only* place the popup's word/dictionary-name/definition typography
-- differs between styles; the surrounding HTML/data pipeline is identical.
local function getHeaderCss(style_id)
	if style_id == "kobo" then
		return [[
.floatingdictionary-word {
    font-size: 1.55em;
    font-weight: bold;
    line-height: 1.2;
    font-style: italic;
}
.floatingdictionary-word-counter {
    font-size: 0.6em;
    font-weight: normal;
    font-style: normal;
    color: #666;
    margin-left: 0.2em;
}
.floatingdictionary-separator {
    border-top: 1px solid #bbb;
    margin: 0.15em 0 0.5em 0;
}
.floatingdictionary-meta {
    margin-top: 0.9em;
    font-size: 0.68em;
    color: black;
    font-style: italic;
    letter-spacing: 0.01em;
}
]]
	end

	if style_id == "kindle" then
		return [[
.floatingdictionary-word {
    /* Same size as the definition body -- not enlarged -- matching the
       reference screenshot, where the bold headword reads at the same
       "porte" (size) as the rest of the entry. */
    font-size: 1em;
    font-weight: bold;
    line-height: 1.3;
}
.floatingdictionary-word-pron {
    /* The phonetic pronunciation (e.g. "/ˌəndərˈgō/"), pulled out of the
       dictionary's own entry (see extractLeadingPronunciation) and placed
       right after the headword, on the same line, exactly like the
       reference screenshot -- normal weight, not italic, slightly muted. */
    font-weight: normal;
    font-style: normal;
    font-size: 0.85em;
    color: #444;
    margin-left: 0.5em;
}
.floatingdictionary-word-counter {
    font-size: 0.6em;
    font-weight: normal;
    font-style: normal;
    color: #666;
    margin-left: 0.2em;
}
/* No visible rule between the headword and the definition body, matching
   the reference screenshot (the only rule Kindle draws sits above the
   source citation at the very bottom -- see .floatingdictionary-meta). */
.floatingdictionary-separator {
    border-top: none;
    margin: 0.2em 0 0.3em 0;
}
/* Dictionary-source citation, pushed to the very end of the card (same
   word/definition/meta ordering as Kobo -- see buildPreviewPayload), styled
   as a small plain byline with a hairline rule above it, flush left, the
   way the reference screenshot cites "Oxford Dictionary of English" under
   the definition -- no italics, no underline. */
.floatingdictionary-meta {
    margin-top: 0.8em;
    padding-top: 0.5em;
    border-top: 1px solid #ccc;
    font-size: 0.72em;
    font-style: normal;
    text-decoration: none;
    color: #333;
}
/* Definition body: part-of-speech labels (adj./n./v., already marked up as
   bold or italic by most dictionaries) read as bold italic; ordinary body text
   is italic throughout, and nested sub-senses get a small indent -- the
   overall serif/italic "print dictionary" feel of the reference image. */
.floatingdictionary-body, .floatingdictionary-body p, .floatingdictionary-body li {
    font-style: italic;
}
.floatingdictionary-body b, .floatingdictionary-body strong {
    font-style: italic;
}
.floatingdictionary-body ol, .floatingdictionary-body ul {
    margin: 0.2em 0 0.2em 1.1em;
    padding: 0;
}
.floatingdictionary-body li {
    margin-bottom: 0.35em;
}
.floatingdictionary-body li li {
    margin-left: 0.6em;
    font-size: 0.95em;
}
]]
	end

	-- Classic (default)
	return [[
.floatingdictionary-word {
    font-size: 1.18em;
    font-weight: bold;
    line-height: 1.15;
}
.floatingdictionary-meta {
    margin-top: 0.08em;
    font-size: 0.78em;
    color: black;
    font-style: italic;
    letter-spacing: 0.02em;
    text-transform: uppercase;
}
.floatingdictionary-separator {
    border-top: 1px solid #ddd;
    margin: 0.35em 0 0.4em 0;
}
]]
end

function CardHtml.getBaseCss(face_css, face, style_id)
	return face_css .. [[
@page {
    margin: 0;
    font-family: ']] .. face .. [[';
}
body {
    margin: 0;
    padding: 0;
    line-height: 1.3;
    font-family: ']] .. face .. [[';
}
p, h1, h2, h3, h4, h5, h6, ol, ul, dl, dd {
    margin: 0;
}
ul, ol {
    padding-left: 1.1em;
}
a {
    color: black;
}
]] .. getHeaderCss(style_id)
end

function CardHtml.hasCss(result)
	return result and result.css and result.css ~= "" and looksLikeHtml(result.definition)
end

function CardHtml.getDictionaryCss(result, face_css, face, style_id, justify)
	local css_justify = justify and "text-align: justify;" or ""

	local css = face_css .. [[
@page {
    margin: 0;
    font-family: ']] .. face .. [[';
}
body {
    margin: 0;
    padding: 0;
    line-height: 1.3;
    font-family: ']] .. face .. [[';
]] .. css_justify .. [[
}
blockquote, dd {
    margin: 0 1em;
}
ol, ul, menu {
    margin: 0;
    padding: 0 1.7em;
}
a {
    color: black;
}
]] .. getHeaderCss(style_id)

	if result and result.css and result.css ~= "" then
		css = css .. "\n" .. result.css
	end

	return css
end

return CardHtml
