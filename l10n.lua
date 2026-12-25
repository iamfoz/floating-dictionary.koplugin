--[[--
l10n.lua -- Self-contained GNU gettext (.po) loader for the Floating
Dictionary plugin, with an in-plugin "Language" setting.

WHY THIS EXISTS
KOReader's own `gettext` module reads .po files from KOReader's own l10n/ tree,
which knows nothing of this plugin. This module reads the ones that come with
the plugin (<plugin_dir>/l10n/<code>.po). It follows the language of KOReader
until the reader chooses another one in the plugin's settings.

CONVENTION (standard GNU gettext, same as KOReader itself)
The msgid is the literal English source string used in the code, e.g.:

    _("Highlight")

...and each language file maps that exact string to its translation:

    msgid "Highlight"
    msgstr "Resaltar"

Keeping msgid == English source text (instead of a made-up short key) means
the English text in the code IS the fallback translation, so nothing ever
shows up blank even if a .po file is missing an entry, and translators can
work from self-explanatory source strings.

USAGE
    local _ = require("l10n").gettext
    local T = require("ffi/util").template
    ...
    text = _("Highlight")
    text = T(_("Card height: %1 %% of screen"), value)

ADDING A NEW LANGUAGE
    1. Copy l10n/en.po to l10n/<code>.po (e.g. l10n/fr.po).
    2. Translate every msgstr value; leave every msgid untouched.
    3. Add { code = "<code>", name = "<Native name>" } to
       L.AVAILABLE_LANGUAGES below. Nothing else needs to change: the
       language will automatically appear in the plugin's Language menu.
--]]--

local logger = require("logger")

local L = {}

-- Languages the plugin ships translations for. Order here is the order
-- shown in the "Language" selection menu.
L.AVAILABLE_LANGUAGES = {
	{ code = "en", name = "English" },
	{ code = "es", name = "Español" },
	{ code = "pt", name = "Português" },
	{ code = "pt-BR", name = "Português (Brasil)" },
}

L.DEFAULT_LANGUAGE = "en"

local SETTING_LANGUAGE = "floatingdictionary_language"

-- Populated lazily by loadLanguage(). Keyed by language code, each value a
-- table of { [msgid] = msgstr }.
local catalog_cache = {}

-- Directory this module lives in (the plugin's own folder), so .po files
-- are found regardless of KOReader's current working directory.
local function pluginDir()
	local info = debug.getinfo(1, "S")
	local src = info and info.source or ""
	src = src:gsub("^@", "")
	local dir = src:match("^(.*)[/\\][^/\\]+$")
	return dir or "."
end

local PLUGIN_DIR = pluginDir()

local function unescape(s)
	s = s:gsub("\\n", "\n")
	s = s:gsub("\\t", "\t")
	s = s:gsub('\\"', '"')
	s = s:gsub("\\\\", "\\")
	return s
end

-- Extracts every consecutive "..." quoted segment starting at position i in
-- text (gettext allows a msgid/msgstr value to be split across several
-- quoted lines); returns the concatenated, unescaped value and the index
-- just after the last quote consumed.
local function readQuotedValue(text, i)
	local n = #text
	local value = {}
	while true do
		local ws_e = select(2, text:find("^%s*", i))
		if ws_e then i = ws_e + 1 end
		if text:sub(i, i) ~= '"' then break end
		local j = i + 1
		local buf = {}
		while j <= n do
			local c = text:sub(j, j)
			if c == "\\" then
				table.insert(buf, text:sub(j, j + 1))
				j = j + 2
			elseif c == '"' then
				break
			else
				table.insert(buf, c)
				j = j + 1
			end
		end
		table.insert(value, unescape(table.concat(buf)))
		i = j + 1
	end
	return table.concat(value), i
end

-- Minimal but correct .po parser: handles multi-line msgid/msgstr strings,
-- standard C-style escapes, and skips comments and the header block (empty
-- msgid). Returns a table mapping msgid -> msgstr.
local function parsePoFile(path)
	local file = io.open(path, "r")
	if not file then
		return nil
	end
	local content = file:read("*a")
	file:close()
	content = content:gsub("\r\n", "\n")

	local catalog = {}
	local i = 1
	local n = #content
	while i <= n do
		local mid_s, mid_e = content:find("msgid%s+", i)
		if not mid_s then break end
		local msgid, after_id = readQuotedValue(content, mid_e + 1)

		local mstr_s, mstr_e = content:find("^%s*msgstr%s+", after_id)
		local msgstr = ""
		local next_i = after_id
		if mstr_s then
			msgstr, next_i = readQuotedValue(content, mstr_e + 1)
		end

		if msgid ~= "" then
			catalog[msgid] = msgstr
		end
		i = math.max(next_i, mid_e + 1)
	end

	return catalog
end

local function loadLanguage(code)
	if catalog_cache[code] then
		return catalog_cache[code]
	end
	local path = PLUGIN_DIR .. "/l10n/" .. code .. ".po"
	local catalog = parsePoFile(path)
	if not catalog then
		logger.warn("l10n: could not read", path)
		catalog = {}
	end
	catalog_cache[code] = catalog
	return catalog
end

local function isAvailable(code)
	for _, lang in ipairs(L.AVAILABLE_LANGUAGES) do
		if lang.code == code then
			return true
		end
	end
	return false
end

-- The language that the reader has chosen for the plugin, or nil.
function L.getChosenLanguage()
	local code = G_reader_settings and G_reader_settings:readSetting(SETTING_LANGUAGE)
	return isAvailable(code) and code or nil
end

-- The language of the plugin: the chosen one, or else that of KOReader, as long
-- as there is a translation.
function L.getLanguage()
	local chosen = L.getChosenLanguage()
	if chosen then
		return chosen
	end
	-- KOReader writes "pt_BR" and "pt_PT", and "C" for English. Its setting is empty as long as it goes by the language of
	-- the device.
	local code = G_reader_settings and G_reader_settings:readSetting("language") or require("gettext").current_lang
	code = type(code) == "string" and code:gsub("_", "-") or ""
	if isAvailable(code) then
		return code
	end
	code = code:match("^%a+") or ""
	return isAvailable(code) and code or L.DEFAULT_LANGUAGE
end

-- code: one of L.AVAILABLE_LANGUAGES, or nil to follow KOReader again.
function L.setLanguage(code)
	if code then
		G_reader_settings:saveSetting(SETTING_LANGUAGE, code)
	else
		G_reader_settings:delSetting(SETTING_LANGUAGE)
	end
end

-- Core lookup, drop-in replacement for gettext's _(). msgid is the literal
-- English source string, which is also what comes back without a translation,
-- so a missing one never shows a blank string.
function L.gettext(msgid)
	local value = loadLanguage(L.getLanguage())[msgid]
	if value == nil or value == "" then
		value = msgid
	end
	-- All languages here are written from left to right. KOReader marks its own
	-- untranslated texts as such in an Arabic, Hebrew or Persian interface.
	return require("gettext").wrapUntranslated(value)
end

return L
