--[[--
highlightstyles.lua -- the extra highlight styles of Floating Dictionary: solid
fills, patterns, an outline and seven underlines, next to KOReader's own four.

What this file takes care of:
  * the names in KOReader's list of styles, so that all of KOReader's own
    dialogs and menus offer them too;
  * drawing them. Everything is laid over the page the way a felt pen does it:
    the paper takes the tint and the letters stay whole;
  * the thickness and the darkness the user picked for each of them;
  * the "Highlight styles" menu, which takes the place of KOReader's own
    "Highlights" menu;
  * book files. Without this plugin, KOReader draws nothing at all for these
    styles, and some of its menus stop with an error. Books are therefore saved
    with KOReader's closest style next to ours, and get ours back when they are
    opened, or read by KOReader's bookmark browser or exporter;
  * PDF files, which know the closest styles only;
  * the Markdown export, which has to know how to mark each style.

KOReader's classes are patched once per run. That is remembered on UIManager, in
case two copies of this plugin are installed.

The styles began as an adaptation of the patch 2-fancy-highlight-styles.lua by
witnesscloser, https://github.com/witnesscloser/KoreaderHighlights, which was
published without a licence. The licence of the plugin does not cover its parts.
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local SpinWidget = require("ui/widget/spinwidget")
local T = require("ffi/util").template
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("l10n").gettext

local Screen = Device.screen

local HighlightStyles = {}

-- The styles, in the order of the menus.
--   stock      the closest of KOReader's own styles
--   thickness  of the lines or dots, in pixels. Patterns repeat every 6 or 7
--              pixels, so they get no thicker than 3
--   darkness   from 0.1 to 1. Patterns lie across the letters: they start light
--   fill       how strong a solid fill is: in grey, in colour, and in colour on
--              the black page of night mode
local STYLES = {
	{ id = "crosshatch",       stock = "lighten",    thickness = 1, max_thickness = 3,  darkness = 0.5 },
	{ id = "dash_underline",   stock = "underscore", thickness = 2, max_thickness = 20, darkness = 1 },
	{ id = "diagonal",         stock = "lighten",    thickness = 2, max_thickness = 3,  darkness = 0.4 },
	{ id = "dotted_fill",      stock = "lighten",    thickness = 2, max_thickness = 3,  darkness = 0.6 },
	{ id = "dotted_underline", stock = "underscore", thickness = 2, max_thickness = 20, darkness = 1 },
	{ id = "double_underline", stock = "underscore", thickness = 2, max_thickness = 20, darkness = 1 },
	{ id = "fine_underline",   stock = "underscore", thickness = 1, max_thickness = 20, darkness = 1 },
	{ id = "grid",             stock = "lighten",    thickness = 2, max_thickness = 3,  darkness = 0.4 },
	{ id = "outline_thick",    stock = "lighten",    thickness = 3, max_thickness = 20, darkness = 1 },
	{ id = "plain_underline",  stock = "underscore", thickness = 2, max_thickness = 20, darkness = 1 },
	{ id = "solid_light",      stock = "lighten",    fill = { grey = 0.12, colour = 0.4,  night = 0.25 } },
	{ id = "solid_medium",     stock = "lighten",    fill = { grey = 0.35, colour = 0.75, night = 0.45 } },
	{ id = "thick_underline",  stock = "underscore", thickness = 4, max_thickness = 20, darkness = 1 },
	{ id = "wavy_fill",        stock = "lighten",    thickness = 1, max_thickness = 3,  darkness = 0.6 },
	{ id = "wavy_underline",   stock = "underscore", thickness = 2, max_thickness = 20, darkness = 1 },
}

local STYLE_BY_ID, STOCK_STYLE = {}, {}
for _i, style in ipairs(STYLES) do
	STYLE_BY_ID[style.id] = style
	STOCK_STYLE[style.id] = style.stock
end

-- Asked for each time, because the language of the plugin can change.
local function getNames()
	return {
		crosshatch = _("Crosshatch"),
		dash_underline = _("Dash underline"),
		diagonal = _("Diagonal"),
		dotted_fill = _("Dotted"),
		dotted_underline = _("Dotted underline"),
		double_underline = _("Double underline"),
		fine_underline = _("Fine underline"),
		grid = _("Grid"),
		outline_thick = _("Outline thick"),
		plain_underline = _("Plain underline"),
		solid_light = _("Solid light"),
		solid_medium = _("Solid medium"),
		thick_underline = _("Thick underline"),
		wavy_fill = _("Wavy fill"),
		wavy_underline = _("Wavy underline"),
	}
end

-- Settings ---------------------------------------------------------------------

-- Both hold only what the user changed, by style.
local SETTING_THICKNESS = "floatingdictionary_highlight_thickness"
local SETTING_DARKNESS = "floatingdictionary_highlight_darkness"
-- One of our styles as the style for new books. KOReader's own setting holds the
-- closest style it has itself.
local SETTING_DEFAULT_STYLE = "floatingdictionary_highlight_default_style"
local KOREADER_DEFAULT_STYLE = "highlight_drawing_style"

local MIN_THICKNESS = 1
local MIN_DARKNESS, MAX_DARKNESS = 0.1, 1

local function getSaved(setting, style)
	local saved = G_reader_settings:readSetting(setting)
	return type(saved) == "table" and tonumber(saved[style.id]) or nil
end

local function save(setting, style, value)
	local saved = G_reader_settings:readSetting(setting)
	if type(saved) ~= "table" then
		saved = {}
	end
	saved[style.id] = value
	if next(saved) then
		G_reader_settings:saveSetting(setting, saved)
	else
		G_reader_settings:delSetting(setting)
	end
end

local function getThickness(style)
	local value = getSaved(SETTING_THICKNESS, style) or style.thickness
	return math.max(MIN_THICKNESS, math.min(style.max_thickness, math.floor(value + 0.5)))
end

local function setThickness(style, value)
	save(SETTING_THICKNESS, style, value ~= style.thickness and value or nil)
end

local function getDarkness(style)
	local value = getSaved(SETTING_DARKNESS, style) or style.darkness
	return math.max(MIN_DARKNESS, math.min(MAX_DARKNESS, value))
end

local function setDarkness(style, value)
	value = math.floor(value * 10 + 0.5) / 10
	save(SETTING_DARKNESS, style, value ~= style.darkness and value or nil)
end

-- Up to 6.3 the values of all styles were saved as soon as one was changed. What
-- equals the default of that time was not picked by anybody.
local function takeOverOldSettings()
	local old = G_reader_settings:readSetting("floatingdictionary_fancy_highlight_thickness")
	if type(old) == "table" then
		for _i, style in ipairs(STYLES) do
			local value = tonumber(old[style.id])
			if value and style.thickness then
				setThickness(style, math.max(MIN_THICKNESS, math.min(style.max_thickness, value)))
			end
		end
	end
	G_reader_settings:delSetting("floatingdictionary_fancy_highlight_thickness")

	old = G_reader_settings:readSetting("floatingdictionary_underline_darkness")
	if type(old) == "table" then
		for _i, style in ipairs(STYLES) do
			local value = tonumber(old[style.id])
			if value and style.darkness and value ~= 1 then
				setDarkness(style, math.max(MIN_DARKNESS, value))
			end
		end
	end
	G_reader_settings:delSetting("floatingdictionary_underline_darkness")
end

-- The style for new books (the one with the star), if it is one of ours.
local function getOwnDefaultStyle()
	local own = G_reader_settings:readSetting(SETTING_DEFAULT_STYLE)
	-- Anything else in KOReader's setting was picked while this plugin was off.
	if own and STOCK_STYLE[own] == G_reader_settings:readSetting(KOREADER_DEFAULT_STYLE) then
		return own
	end
end

local function setDefaultStyle(id)
	G_reader_settings:saveSetting(KOREADER_DEFAULT_STYLE, STOCK_STYLE[id] or id)
	if STOCK_STYLE[id] then
		G_reader_settings:saveSetting(SETTING_DEFAULT_STYLE, id)
	else
		G_reader_settings:delSetting(SETTING_DEFAULT_STYLE)
	end
end

-- Drawing ----------------------------------------------------------------------

-- Returns a function that lays the colour of a highlight over a part of the
-- page, more or less strongly, without rubbing out the letters below.
local function getPen(bb, color, style)
	local fill, darkness = style.fill, not style.fill and getDarkness(style)
	if not color or Blitbuffer.isColor8(color) then
		local strength = fill and fill.grey or darkness
		return function(x, y, w, h)
			bb:darkenRect(x, y, w, h, strength)
		end
	end

	-- A light colour is far less visible than black, so it starts higher.
	color = color:getColorRGB24()
	if bb:getInverse() == 1 then
		-- Night mode by KOReader itself: the paper is black and takes no tint,
		-- the colour can only lie on top. (What is drawn gets inverted.)
		if style.stock == "lighten" and G_reader_settings:isTrue("highlight_selection_invert_highlight_color") then
			color = color:invert() -- the reader wants that for KOReader's own fill
		end
		local strength = fill and fill.night or 0.3 + 0.7 * darkness
		local ink = Blitbuffer.ColorRGB32(color.r, color.g, color.b, math.floor(0xFF * strength)):invert()
		return function(x, y, w, h)
			bb:blendRectRGB32(x, y, w, h, ink)
		end
	end
	local strength = fill and fill.colour or 0.5 + 0.5 * darkness
	if Screen.night_mode then
		-- Night mode by the screen: it shows the opposite of every colour.
		strength = fill and fill.night or 0.3 + 0.7 * darkness
		color = color:invert()
	end
	local function towardsWhite(channel)
		return math.floor(0xFF - (0xFF - channel) * strength + 0.5)
	end
	local ink = Blitbuffer.ColorRGB24(towardsWhite(color.r), towardsWhite(color.g), towardsWhite(color.b))
	return function(x, y, w, h)
		bb:multiplyRectRGB(x, y, w, h, ink)
	end
end

local WAVE_WIDTH, WAVE_HEIGHT = 7, 4

local function getWaveOffset(column)
	return math.floor(math.sin(column / WAVE_WIDTH * math.pi) * WAVE_HEIGHT + 0.5)
end

-- The patterns, each as a small tile that repeats: which of its pixels are inked?
local PATTERNS = {
	crosshatch = { w = 7, h = 7, isInked = function(column, row, thickness)
		return (column + row) % 7 < thickness or (column - row) % 7 < thickness
	end },
	diagonal = { w = 7, h = 7, isInked = function(column, row, thickness)
		return (column + row) % 7 < thickness
	end },
	dotted_fill = { w = 6, h = 6, isInked = function(column, row, thickness)
		return column >= 3 and column < 3 + thickness and row >= 3 and row < 3 + thickness
	end },
	grid = { w = 7, h = 7, isInked = function(column, row, thickness)
		return column < thickness or row < thickness
	end },
	wavy_fill = { w = 2 * WAVE_WIDTH, h = 3 * WAVE_HEIGHT, isInked = function(column, row, thickness)
		local top = WAVE_HEIGHT + getWaveOffset(column)
		return row >= top and row < top + thickness
	end },
}

-- Tiles by style and thickness, as lists of bands { top, height, runs }, where
-- runs are the inked parts { first column, length } that all rows of the band
-- have in common. No pixel is in two of them, so crossing lines get no darker.
local tiles = {}

local function getTile(style, thickness)
	local key = style.id .. thickness
	if tiles[key] then
		return tiles[key]
	end
	local pattern = PATTERNS[style.id]
	local tile = { w = pattern.w, h = pattern.h }
	local previous_row
	for row = 0, pattern.h - 1 do
		local runs, inked_columns, first = {}, {}, nil
		for column = 0, pattern.w do
			local is_inked = column < pattern.w and pattern.isInked(column, row, thickness)
			if is_inked then
				first = first or column
				table.insert(inked_columns, column)
			elseif first then
				table.insert(runs, { first, column - first })
				first = nil
			end
		end
		local this_row = table.concat(inked_columns, ",")
		if this_row == previous_row then
			local band = tile[#tile]
			band.height = band.height + 1
		else
			table.insert(tile, { top = row, height = 1, runs = runs })
		end
		previous_row = this_row
	end
	tiles[key] = tile
	return tile
end

local function drawPattern(pen, tile, x, y, w, h)
	for tile_top = 0, h - 1, tile.h do
		for _i, band in ipairs(tile) do
			local top = tile_top + band.top
			local height = math.min(band.height, h - top)
			if height > 0 then
				for _j, run in ipairs(band.runs) do
					local first, length = run[1], run[2]
					if length == tile.w then
						pen(x, y + top, w, height)
					else
						for column = first, w - 1, tile.w do
							pen(x + column, y + top, math.min(length, w - column), height)
						end
					end
				end
			end
		end
	end
end

local function drawUnderline(pen, x, y, w, h, thickness)
	pen(x, y + h - thickness, w, thickness)
end

local function drawInterruptedUnderline(pen, x, y, w, h, thickness, length, gap)
	for column = 0, w - 1, length + gap do
		pen(x + column, y + h - thickness, math.min(length, w - column), thickness)
	end
end

local LINES = {
	dash_underline = function(pen, x, y, w, h, thickness)
		drawInterruptedUnderline(pen, x, y, w, h, thickness, 8, 4)
	end,
	dotted_underline = function(pen, x, y, w, h, thickness)
		drawInterruptedUnderline(pen, x, y, w, h, thickness, 3, 3)
	end,
	double_underline = function(pen, x, y, w, h, thickness)
		drawUnderline(pen, x, y, w, h, thickness)
		local bottom = h - thickness - 3
		local top = math.max(0, bottom - thickness)
		if bottom > top then
			pen(x, y + top, w, bottom - top)
		end
	end,
	fine_underline = drawUnderline,
	plain_underline = drawUnderline,
	thick_underline = drawUnderline,
	wavy_underline = function(pen, x, y, w, h, thickness)
		for column = 0, w - 1 do
			pen(x + column, y + h - 2 + getWaveOffset(column), 1, thickness)
		end
	end,
	outline_thick = function(pen, x, y, w, h, thickness)
		thickness = math.min(thickness, math.floor(w / 2), math.floor(h / 2))
		if thickness > 0 then
			pen(x, y, w, thickness)
			pen(x, y + h - thickness, w, thickness)
			pen(x, y + thickness, thickness, h - 2 * thickness)
			pen(x + w - thickness, y + thickness, thickness, h - 2 * thickness)
		end
	end,
}

local function drawStyle(bb, rect, id, color)
	local style = STYLE_BY_ID[id]
	local x, y = math.floor(rect.x), math.floor(rect.y)
	local w, h = math.ceil(rect.w), math.ceil(rect.h)
	if style.stock == "lighten" then
		-- "Highlight line height" goes for our fills as well.
		local percent = tonumber(G_reader_settings:readSetting("highlight_height_pct"))
		if percent then
			local full_height = h
			h = math.floor(h * percent / 100)
			y = y + math.ceil((full_height - h) / 2)
		end
	end
	if w <= 0 or h <= 0 then
		return
	end
	local pen = getPen(bb, color, style)
	if style.fill then
		pen(x, y, w, h)
	elseif PATTERNS[id] then
		drawPattern(pen, getTile(style, getThickness(style)), x, y, w, h)
	else
		LINES[id](pen, x, y, w, h, math.min(getThickness(style), h))
	end
end

-- Book files -------------------------------------------------------------------

-- Our style, in a highlight and among the settings of a book.
local FIELD_STYLE = "floatingdictionary_drawer"
local FIELD_BOOK_STYLE = "floatingdictionary_highlight_drawer"

local function shallowCopy(original)
	local copy = {}
	for key, value in pairs(original) do
		copy[key] = value
	end
	return copy
end

-- The highlights as they go into a file: KOReader's closest style, with ours
-- beside it. The highlights themselves are left alone: KOReader is using them.
local function translateForFile(annotations)
	local translated = annotations
	for i, item in ipairs(annotations) do
		if STOCK_STYLE[item.drawer] then
			if translated == annotations then
				translated = shallowCopy(annotations)
			end
			local copy = shallowCopy(item)
			copy.drawer, copy[FIELD_STYLE] = STOCK_STYLE[item.drawer], item.drawer
			translated[i] = copy
		end
	end
	return translated
end

local function translateFromFile(annotations)
	for _i, item in ipairs(annotations) do
		local own = item[FIELD_STYLE]
		-- Any other style was picked while this plugin was off, and stays.
		if own and item.drawer == STOCK_STYLE[own] then
			item.drawer = own
		end
		item[FIELD_STYLE] = nil
	end
end

-- Installing -------------------------------------------------------------------

-- Highlights that are written into a PDF: anything but KOReader's own names of
-- the styles would become a fill, an underline too.
local function patchPdfDocument(PdfDocument)
	local saveHighlight = PdfDocument.saveHighlight
	PdfDocument.saveHighlight = function(document, page, item, ...)
		local style = item.drawer
		item.drawer = STOCK_STYLE[style] or style
		local ok, result = pcall(saveHighlight, document, page, item, ...)
		item.drawer = style
		if not ok then
			error(result, 0)
		end
		return result
	end
end

-- KOReader's bookmark browser reads the files of other books by itself, can
-- change highlights in them, and writes them when it is closed.
local function patchBookmarkBrowser(BookmarkBrowser)
	local getBookList, close = BookmarkBrowser.getBookList, BookmarkBrowser.close
	if type(getBookList) ~= "function" then
		return
	end
	BookmarkBrowser.getBookList = function(...)
		local books = getBookList(...)
		for _i, book in ipairs(books) do
			if not book.is_current_file then
				translateFromFile(book.annotations)
			end
		end
		return books
	end
	if type(close) == "function" then -- not in v2026.07, which changes nothing
		BookmarkBrowser.close = function(browser, ...)
			for book in pairs(browser.books_updated or {}) do
				book.doc_settings:saveSetting("annotations", translateForFile(book.annotations))
			end
			return close(browser, ...)
		end
	end
end

-- Puts our styles into the list that all of KOReader uses, or renames them there.
-- Also called when the language of the plugin has changed.
function HighlightStyles.refreshNames()
	local list = require("apps/reader/modules/readerhighlight").getHighlightStyles()
	local names = getNames()
	for _i, style in ipairs(STYLES) do
		local entry
		for _j, known in ipairs(list) do
			if known[2] == style.id then
				entry = known
				break
			end
		end
		if entry then
			entry[1] = names[style.id]
		else
			table.insert(list, { names[style.id], style.id })
		end
	end
end

function HighlightStyles.install()
	takeOverOldSettings()
	local default = G_reader_settings:readSetting(KOREADER_DEFAULT_STYLE)
	if STOCK_STYLE[default] then
		setDefaultStyle(default)
	end
	HighlightStyles.refreshNames()

	local installed = UIManager._floatingdictionary_highlight_styles or {}
	UIManager._floatingdictionary_highlight_styles = installed
	installed.draw = drawStyle
	if installed.patched then
		return
	end
	installed.patched = true
	local ReaderView = require("apps/reader/modules/readerview")
	local drawHighlightRect = ReaderView.drawHighlightRect
	ReaderView.drawHighlightRect = function(view, bb, x, y, rect, drawer, color, ...)
		if STOCK_STYLE[drawer] then
			local ok, err = pcall(installed.draw, bb, rect, drawer, color)
			if not ok then
				if not installed.has_warned then
					installed.has_warned = true
					logger.warn("FloatingDictionary: cannot draw the highlight style", drawer, err)
				end
				drawer = STOCK_STYLE[drawer]
			end
		end
		-- KOReader draws nothing for styles it does not know, except the mark of
		-- a highlight with a note, which goes for every style.
		return drawHighlightRect(view, bb, x, y, rect, drawer, color, ...)
	end
	patchPdfDocument(require("document/pdfdocument"))
	local has_browser, BookmarkBrowser = pcall(require, "ui/widget/bookmarkbrowser")
	if has_browser then -- since 2026
		patchBookmarkBrowser(BookmarkBrowser)
	end
end

-- The book that is open -------------------------------------------------------

-- KOReader has read its part of the settings of the book before.
function HighlightStyles.onReadSettings(ui, config)
	if ui.annotation and ui.annotation.annotations then
		translateFromFile(ui.annotation.annotations)
	end
	local book_style = config:readSetting("highlight_drawer")
	local own = config:readSetting(FIELD_BOOK_STYLE)
	if not book_style then
		own = getOwnDefaultStyle()
	elseif STOCK_STYLE[own] ~= book_style then
		own = nil
	end
	if own and ui.view and ui.view.highlight then
		ui.view.highlight.saved_drawer = own
	end
end

-- KOReader has handed over its part before, and writes the file right after.
function HighlightStyles.onSaveSettings(ui)
	local settings = ui.doc_settings
	if not settings then
		return
	end
	local book_style = settings:readSetting("highlight_drawer")
	if STOCK_STYLE[book_style] then
		settings:saveSetting("highlight_drawer", STOCK_STYLE[book_style])
		settings:saveSetting(FIELD_BOOK_STYLE, book_style)
	else
		settings:delSetting(FIELD_BOOK_STYLE)
	end

	local annotations = settings:readSetting("annotations")
	if type(annotations) ~= "table" then
		return
	end
	local translated = translateForFile(annotations)
	if translated ~= annotations then
		settings:saveSetting("annotations", translated)
		-- KOReader also writes the file without asking for the settings first,
		-- when a book is marked as finished for example. By then the list it is
		-- working on has to be back, or newer highlights would be missing.
		UIManager:nextTick(function()
			if settings:readSetting("annotations") == translated then
				settings:saveSetting("annotations", annotations)
			end
		end)
	end
end

-- The same for the file with which KOReader copies highlights to other devices.
local function translateExport(annotation)
	local onExportAnnotations = annotation.onExportAnnotations
	if type(onExportAnnotations) ~= "function" then
		return -- before v2025.04
	end
	annotation.onExportAnnotations = function(self, ...)
		local annotations = self.annotations
		if type(annotations) == "table" then
			self.annotations = translateForFile(annotations)
		end
		local ok, err = pcall(onExportAnnotations, self, ...)
		self.annotations = annotations
		if not ok then
			error(err, 0)
		end
	end
end

-- KOReader's Markdown export keeps a list of how each style is marked, and stops
-- with an error at a style that is not in it: ours start with the mark of the
-- closest style. And the exporter can leave out some styles, which it has to know
-- then in the books that are not open, too.
-- Called once all plugins have started, the exporter among them.
function HighlightStyles.fillExporterSettings(ui)
	local function fill(settings)
		local marks = type(settings) == "table" and settings.formatting_options
		if type(marks) ~= "table" then
			return
		end
		for _i, style in ipairs(STYLES) do
			if marks[style.id] == nil then
				marks[style.id] = marks[style.stock]
			end
		end
	end

	local saved = G_reader_settings:readSetting("exporter")
	fill(type(saved) == "table" and saved.markdown)
	-- When v2024.11 starts for the first time, the exporter uses settings that
	-- are not among the saved ones yet.
	for _i, module in ipairs(ui) do
		local targets, parser = module.targets, module.parser
		if type(targets) == "table" and type(targets.markdown) == "table" then
			fill(targets.markdown.settings)
			if type(parser) == "table" and parser.parseAnnotations and not parser._floatingdictionary_patched then
				parser._floatingdictionary_patched = true
				local parseAnnotations = parser.parseAnnotations
				parser.parseAnnotations = function(self, annotations, ...)
					translateFromFile(annotations)
					return parseAnnotations(self, annotations, ...)
				end
			end
		end
	end
end

-- Menu -------------------------------------------------------------------------

-- KOReader changes all highlights, but neither draws them anew nor notes that
-- they were changed. What happens after "OK" is only in the question it asks.
local function refreshAfterApplyToAll(ui, row)
	local callback = row.callback
	row.callback = function(...)
		callback(...)
		local top_window = UIManager._window_stack and UIManager._window_stack[#UIManager._window_stack]
		local question = top_window and top_window.widget
		local ok_callback = question and question.ok_callback
		if type(ok_callback) ~= "function" then
			return
		end
		question.ok_callback = function(...)
			ok_callback(...)
			for _i, item in ipairs(ui.annotation and ui.annotation.annotations or {}) do
				if item.drawer then
					ui:handleEvent(Event:new("AnnotationsModified", { item }))
				end
			end
		end
	end
end

-- "Highlight line height" goes for our fills and patterns as well, but KOReader
-- only offers it while one of its own styles is chosen.
local function enableLineHeight(ui, row)
	local ok, text = pcall(row.text_func or function() end)
	local percent = G_reader_settings:readSetting("highlight_height_pct") or 100
	if not ok or not row.enabled_func
		or text ~= T(require("gettext")("Highlight line height: %1\xE2\x80\xAF%"), percent) then
		return
	end
	local enabled_func = row.enabled_func
	row.enabled_func = function()
		return enabled_func() or STOCK_STYLE[ui.view.highlight.saved_drawer] == "lighten"
	end
end

-- Takes the rows of KOReader's "Highlights" menu, so that it need not be there
-- twice. First come the styles, in the order of the list, then all other rows.
local function takeOverMenu(ui, menu_items)
	local options = menu_items.highlight_options
	local rows = options and options.sub_item_table
	if type(rows) ~= "table" then
		return
	end
	local list = require("apps/reader/modules/readerhighlight").getHighlightStyles()
	local apply_to_all = require("gettext")("Apply current style and color to all highlights")
	local menu = { styles = {}, others = {} }
	for i, row in ipairs(rows) do
		if list[i] and row.radio then
			table.insert(menu.styles, { id = list[i][2], row = row })
		elseif row.text == apply_to_all and type(row.callback) == "function" then
			refreshAfterApplyToAll(ui, row)
			row.separator = nil
			menu.apply_to_all = row
		else
			enableLineHeight(ui, row)
			table.insert(menu.others, row)
		end
	end
	ui.highlight._floatingdictionary_menu = menu
	menu_items.highlight_options = nil
end

-- For a reader that has just been set up.
function HighlightStyles.attach(ui)
	if ui.annotation and not ui.annotation._floatingdictionary_patched then
		ui.annotation._floatingdictionary_patched = true
		translateExport(ui.annotation)
	end
	local highlight = ui.highlight
	if not highlight or highlight._floatingdictionary_menu_patched then
		return
	end
	highlight._floatingdictionary_menu_patched = true
	local addToMainMenu = highlight.addToMainMenu
	highlight.addToMainMenu = function(self, menu_items, ...)
		addToMainMenu(self, menu_items, ...)
		local ok, err = pcall(takeOverMenu, ui, menu_items)
		if not ok then
			logger.warn("FloatingDictionary: KOReader's Highlights menu stays where it is:", err)
		end
	end
end

local function redrawPage(ui)
	if ui.dialog then
		UIManager:setDirty(ui.dialog, "ui")
	end
end

local function showDarknessDialog(ui, style, name, touchmenu_instance)
	UIManager:show(SpinWidget:new{
		title_text = T(_("%1 darkness"), name),
		info_text = _("How dark this style is drawn, from 0.1 (very light) to 1 (solid)."),
		value = getDarkness(style),
		value_min = MIN_DARKNESS,
		value_max = MAX_DARKNESS,
		value_step = 0.1,
		value_hold_step = 0.2,
		default_value = style.darkness,
		precision = "%.1f",
		ok_text = _("Set"),
		cancel_text = _("Close"),
		callback = function(spin)
			setDarkness(style, spin.value)
			touchmenu_instance:updateItems()
			redrawPage(ui)
		end,
	})
end

local function showThicknessDialog(ui, style, name, touchmenu_instance)
	UIManager:show(SpinWidget:new{
		title_text = T(_("%1 thickness"), name),
		info_text = T(_("Line thickness in pixels (%1-%2)."), MIN_THICKNESS, style.max_thickness),
		value = getThickness(style),
		value_min = MIN_THICKNESS,
		value_max = style.max_thickness,
		value_step = 1,
		value_hold_step = 4,
		default_value = style.thickness,
		ok_text = _("Set"),
		cancel_text = _("Close"),
		callback = function(spin)
			setThickness(style, spin.value)
			touchmenu_instance:updateItems()
			redrawPage(ui)
		end,
	})
end

-- The "Highlight styles" menu. A tap on a style picks it for the highlights to
-- come; styles with settings of their own open a small menu, where a tap on the
-- mark in front of the name is enough to pick them. As in KOReader, a long press
-- makes a style the one for new books, shown by a star.
function HighlightStyles.genMenu(ui)
	local menu = ui.highlight and ui.highlight._floatingdictionary_menu or { styles = {}, others = {} }
	local names = getNames()
	local items = {}
	if menu.apply_to_all then
		table.insert(items, menu.apply_to_all)
	end
	if #menu.others > 0 then
		table.insert(items, {
			text = _("Colour, note marker and more"),
			sub_item_table = menu.others,
		})
	end
	if #items > 0 then
		items[#items].separator = true
	end

	for _i, entry in ipairs(menu.styles) do
		local id, row, style = entry.id, entry.row, STYLE_BY_ID[entry.id]
		local item = {
			text_func = function()
				if not style then
					-- KOReader puts its star behind the closest style it has.
					local text = row.text_func and row.text_func() or row.text
					return getOwnDefaultStyle() and text:gsub("%s*★$", "") or text
				end
				return getOwnDefaultStyle() == id and names[id] .. "   ★" or names[id]
			end,
			radio = true,
			checked_func = row.checked_func,
			callback = row.callback,
			hold_callback = function(touchmenu_instance)
				setDefaultStyle(id)
				touchmenu_instance:updateItems()
			end,
		}
		if style and not style.fill then
			item.callback = nil
			item.checkmark_callback = row.callback
			item.sub_item_table_func = function()
				return {
					{
						text = _("Use this style"),
						radio = true,
						checked_func = row.checked_func,
						callback = row.callback,
					},
					{
						text_func = function()
							return T(_("Darkness: %1 %"), math.floor(getDarkness(style) * 100 + 0.5))
						end,
						keep_menu_open = true,
						callback = function(touchmenu_instance)
							showDarknessDialog(ui, style, names[id], touchmenu_instance)
						end,
					},
					{
						text_func = function()
							return T(_("Thickness: %1 px"), getThickness(style))
						end,
						keep_menu_open = true,
						callback = function(touchmenu_instance)
							showThicknessDialog(ui, style, names[id], touchmenu_instance)
						end,
					},
				}
			end
		end
		table.insert(items, item)
	end
	return items
end

return HighlightStyles
