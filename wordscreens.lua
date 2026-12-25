--[[--
wordscreens.lua -- the list of the words saved for review, and the flashcards.
Both fill the screen, in the manner of Kindle's Vocabulary Builder: thin grey lines, square corners, plain text.
The words themselves are kept by wordstore.lua.
--]]--

local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local ButtonDialog = require("ui/widget/buttondialog")
local Card = require("card")
local CardHtml = require("cardhtml")
local CenterContainer = require("ui/widget/container/centercontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local FocusManager = require("ui/widget/focusmanager")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local LineWidget = require("ui/widget/linewidget")
local Size = require("ui/size")
local T = require("ffi/util").template
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextUtil = require("textutil")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalScrollBar = require("ui/widget/verticalscrollbar")
local VerticalSpan = require("ui/widget/verticalspan")
local WordExport = require("wordexport")
local WordStore = require("wordstore")
local _ = require("l10n").gettext

local Screen = Device.screen

local WordScreens = {}

local FONT_SIZE = 19
local SMALL_FONT_SIZE = 17
local LINE = Size.border.thin
local LINE_COLOR = Blitbuffer.COLOR_GRAY
local SIDE_MARGIN = Screen:scaleBySize(18)
local GAP = Screen:scaleBySize(8)
local BAR_HEIGHT = Screen:scaleBySize(44) -- of a row of buttons

-- The list
local COLUMNS = 3
local BOX_HEIGHT = Screen:scaleBySize(34)
local BOX_GAP = Screen:scaleBySize(10)
local SCROLL_BAR_WIDTH = Screen:scaleBySize(6)

-- The flashcards
local CARD_MARGIN = Screen:scaleBySize(10)
local CARD_PADDING = Screen:scaleBySize(18)

-- Panel ------------------------------------------------------------------------

-- A window that fills the screen. When something changes it is built anew in the same place, so that the screen does not
-- flash. makeContent() returns what it shows, and puts what the keys of a reader without touch can reach into self.layout.
local Panel = FocusManager:extend({
	covers_fullscreen = true,
	is_panel_with_words = true, -- see onScreenResize()
	width = nil,
	height = nil,
	first_focus = nil, -- the row of self.layout that the keys begin with
	panned = nil, -- how far a finger has been dragged
})

function Panel:init()
	if Device:hasKeys() then
		self.key_events.Close = { { Device.input.group.Back } }
		self.key_events.NextPage = { { Device.input.group.PgFwd } }
		self.key_events.PrevPage = { { Device.input.group.PgBack } }
	end
	self:build()
end

function Panel:build()
	if self[1] then
		self[1]:free()
	end
	self.width, self.height = Screen:getWidth(), Screen:getHeight()
	self.dimen = Geom:new({ x = 0, y = 0, w = self.width, h = self.height })
	if Device:isTouchDevice() then
		self.ges_events = {}
		for name, gesture in pairs({ Tap = "tap", Swipe = "swipe", Pan = "pan", PanRelease = "pan_release" }) do
			self.ges_events[name] = { GestureRange:new({ ges = gesture, range = self.dimen }) }
		end
	end
	local is_new = self.layout == nil
	self.layout = {}
	self[1] = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = 0,
		margin = 0,
		padding = 0,
		width = self.width,
		height = self.height,
		self:makeContent(),
	})
	local row = self.layout[self.selected.y]
	if is_new or not (row and row[self.selected.x]) then
		self.selected.x, self.selected.y = 1, math.min(self.first_focus, #self.layout)
	end
	self:refocusWidget()
end

function Panel:update()
	self:build()
	UIManager:setDirty(self, "ui")
	return true
end

-- When the screen is turned, KOReader opens its menu anew, over the panels that were opened from it. It goes back below
-- them. What was opened from a panel stays on top.
local is_screen_turned = false
function Panel:onScreenResize()
	if is_screen_turned then
		return -- another panel has seen to it
	end
	is_screen_turned = true
	UIManager:nextTick(function()
		is_screen_turned = false
		local windows, menu = UIManager._window_stack, self.plugin.ui.menu and self.plugin.ui.menu.menu_container
		local lowest_panel
		for i, window in ipairs(windows) do
			if window.widget.is_panel_with_words then
				lowest_panel = lowest_panel or i
				window.widget:build()
				UIManager:setDirty(window.widget, "full")
			elseif lowest_panel and window.widget == menu then
				table.insert(windows, lowest_panel, table.remove(windows, i))
			end
		end
	end)
end

function Panel:onShow()
	UIManager:setDirty(self, "full")
end

function Panel:onCloseWidget()
	UIManager:setDirty(nil, "full")
end

function Panel:onTap()
	return true -- the windows below cannot be seen
end

function Panel:onPan(_arg, ges)
	self.panned = ges.relative and ges.relative.y
	return true
end

function Panel:onPanRelease()
	self.panned = nil
	return true
end

function Panel:onSwipe(_arg, ges)
	self.panned = nil
	local direction = BD.flipDirectionIfMirroredUILayout(ges.direction)
	if direction == "west" or direction == "north" then
		return self:goForward()
	elseif direction == "east" or direction == "south" then
		return self:goBack()
	end
	UIManager:setDirty(nil, "full") -- diagonally, as in KOReader's lists: cleans the screen, and may be a screenshot
	return false
end

-- A button of the panel. Without a callback it is greyed out. A text that is too long for it gets smaller letters or a
-- second line, or is cut off if the button has a frame.
function Panel:newButton(fields)
	local border = fields.has_frame and LINE or 0
	local button = Button:new({
		text = fields.text,
		text_font_size = fields.font_size or SMALL_FONT_SIZE,
		text_font_bold = fields.is_bold or false,
		width = fields.width,
		max_width = fields.max_width,
		height = fields.height - 2 * border,
		bordersize = border,
		margin = 0,
		padding = 0,
		padding_h = fields.padding or Screen:scaleBySize(4),
		avoid_text_truncation = not fields.has_frame, -- a second line would lie over the frame
		radius = 0,
		background = fields.background,
		enabled = fields.callback ~= nil,
		callback = fields.callback,
		hold_callback = fields.hold_callback,
		show_parent = self,
	})
	button.frame.color = LINE_COLOR
	return button
end

local function newLine(width, height, color)
	return LineWidget:new({ background = color or LINE_COLOR, dimen = Geom:new({ w = width, h = height or LINE }) })
end

-- A text in the middle of its lines, in as large a font as leaves it on the given number of lines. In the smallest font it
-- may have as many lines as there is room for.
local function newText(text, width, height, max_size, min_size, max_lines, fields)
	local size = max_size
	while true do
		local widget = TextBoxWidget:new({
			text = text,
			face = Font:getFace("cfont", size),
			bold = fields and fields.is_bold,
			fgcolor = fields and fields.color,
			width = width,
			height = size == min_size and height or nil,
			height_adjust = true,
			height_overflow_show_ellipsis = true,
			alignment = "center",
			auto_para_direction = true,
		})
		if size == min_size or widget:getSize().h <= height and widget:getAllLineCount() <= max_lines
			and not widget.has_split_inside_word then
			return widget
		end
		widget:free()
		size = size - 1
	end
end

local function deleteRow(plugin, row)
	local is_deleted = WordStore.remove({ row })
	if not is_deleted then
		plugin:notify(_("The change could not be saved."))
	end
	return is_deleted
end

-- The flashcards ---------------------------------------------------------------

-- The words one by one, each on a card with two sides: the word in its sentence, and what the dictionaries say.
local Flashcards = Panel:extend({
	plugin = nil,
	rows = nil, -- the words, as wordstore.lua has them
	round = nil, -- all of them, while the reader repeats some
	index = 1, -- of the one on the card. In a round, the end comes after the last one.
	is_round = false, -- the reader says of each word whether they knew it; otherwise the first word follows the last one
	delete_callback = nil, -- function(row) that deletes a word and returns whether it could
	close_callback = nil, -- function(tab) with the tab of the list that the reader wants to see, if any

	is_turned = false,
	entries = nil, -- of the dictionaries
	entry_index = 1,
	answers = nil, -- [row] = "again" or "known"
	page_area = nil, -- where a definition that has pages stands: taps turn them
	first_focus = 2,
})

function Flashcards:init()
	self.answers = {}
	self.round = self.rows
	Panel.init(self)
end

function Flashcards:goTo(index)
	if self.is_round then
		index = math.max(1, math.min(index, #self.rows + 1))
	else
		index = (index - 1) % #self.rows + 1
	end
	if index == self.index then
		return true
	end
	self.index, self.is_turned, self.entries, self.entry_index = index, false, nil, 1
	return self:update()
end

function Flashcards:turn()
	local row = self.rows[self.index]
	if not row then
		return true
	end
	self.is_turned = not self.is_turned
	self.entries = self.entries or self.plugin:findEntries(row.word, not row.is_this_book) or {}
	return self:update()
end

function Flashcards:showEntry(index)
	self.entry_index = index
	return self:update()
end

-- A swipe goes through the dictionaries first, and then on to the next word.
function Flashcards:goForward()
	if self.is_turned and self.entry_index < #self.entries then
		return self:showEntry(self.entry_index + 1)
	end
	return self:goTo(self.index + 1)
end

function Flashcards:goBack()
	if self.is_turned and self.entry_index > 1 then
		return self:showEntry(self.entry_index - 1)
	end
	return self:goTo(self.index - 1)
end

-- With the page-turn buttons, one of them is enough to go through all words: it turns the card, turns the pages of the
-- definition (which the widget does itself), and goes on to the next word.
function Flashcards:onNextPage()
	if self.rows[self.index] and not self.is_turned then
		return self:turn()
	end
	return self:goTo(self.index + 1)
end

function Flashcards:onPrevPage()
	if self.is_turned then
		return self:turn()
	end
	return self:goTo(self.index - 1)
end

function Flashcards:onTap(_arg, ges)
	if ges.pos:intersectWith(self.card.dimen) and not (self.page_area and ges.pos:intersectWith(self.page_area.dimen)) then
		return self:turn()
	end
	return true
end

function Flashcards:answer(answer)
	self.answers[self.rows[self.index]] = answer
	return self:goTo(self.index + 1)
end

function Flashcards:getAnswered(answer)
	local rows = {}
	for __, row in ipairs(self.rows) do
		if self.answers[row] == answer then
			table.insert(rows, row)
		end
	end
	return rows
end

function Flashcards:startRound(rows)
	self.rows, self.answers, self.index = rows, {}, 0
	return self:goTo(1)
end

function Flashcards:toggleMastered(row)
	if WordStore.setMastered(row, not row.mastered) then
		self.answers[row] = row.mastered and "known" or nil
	else
		self.plugin:notify(_("The change could not be saved."))
	end
	return self:update()
end

function Flashcards:confirmDelete(row)
	UIManager:show(ConfirmBox:new({
		text = T(_("Delete \"%1\" from your saved words?"), row.word),
		ok_text = _("Delete"),
		ok_callback = function()
			if self.delete_callback(row) then
				self:onClose()
			end
		end,
	}))
end

function Flashcards:onClose(tab)
	UIManager:close(self)
	self.close_callback(tab)
	return true
end

function Flashcards:makeContent()
	local exit = self:newButton({
		text = "‹  " .. _("Exit Flashcards"),
		font_size = FONT_SIZE,
		max_width = math.floor(self.width / 2),
		height = BAR_HEIGHT,
		padding = SIDE_MARGIN,
		callback = function()
			self:onClose()
		end,
	})
	local mastered = self:newButton({
		text = T(_("Words mastered: %1"), WordStore.countMastered()),
		max_width = math.floor(self.width / 2),
		height = BAR_HEIGHT,
		padding = SIDE_MARGIN,
		callback = function()
			self:onClose("mastered")
		end,
	})
	table.insert(self.layout, { exit, mastered })

	-- The card always has the same size, so that its buttons stay where they are.
	local room = self.height - GAP - BAR_HEIGHT - LINE
	local width = math.min(math.floor(self.width * 0.82) + Screen:scaleBySize(60), self.width - 2 * CARD_MARGIN)
	local height = math.min(width, room - 2 * CARD_MARGIN)
	local row = self.rows[self.index]
	local inner_width = width - 2 * LINE
	local header, buttons = self:makeHeader(row, inner_width), self:makeButtons(row, inner_width)
	local body_height = height - 4 * LINE - 2 * BAR_HEIGHT
	local body_width = inner_width - 2 * CARD_PADDING
	self.page_area = nil
	local make = not row and self.makeEnd or self.is_turned and self.makeBack or self.makeFront
	self.card = FrameContainer:new({
		background = Blitbuffer.COLOR_WHITE,
		bordersize = LINE,
		color = LINE_COLOR,
		radius = 0,
		margin = 0,
		padding = 0,
		VerticalGroup:new({
			header,
			newLine(body_width, LINE, not row and Blitbuffer.COLOR_WHITE),
			make(self, body_width, body_height, row),
			newLine(inner_width),
			buttons,
		}),
	})
	return VerticalGroup:new({
		VerticalSpan:new({ width = GAP }),
		HorizontalGroup:new({
			exit,
			HorizontalSpan:new({ width = self.width - exit:getSize().w - mastered:getSize().w }),
			mastered,
		}),
		newLine(self.width),
		CenterContainer:new({ dimen = Geom:new({ w = self.width, h = room }), self.card }),
	})
end

-- The row above the word: a button that turns the card, and the number of the word or of the dictionary.
function Flashcards:makeHeader(row, width)
	if not row then
		return VerticalSpan:new({ width = BAR_HEIGHT })
	end
	local turn = self:newButton({
		text = self.is_turned and "‹  " .. _("Context") or _("See Definition"),
		max_width = math.floor(width / 2),
		height = BAR_HEIGHT,
		padding = CARD_PADDING,
		callback = function()
			self:turn()
		end,
	})
	local focusable = { turn }
	table.insert(self.layout, focusable)

	local index, count = self.index, #self.rows
	if self.is_turned then
		index, count = self.entry_index, #self.entries
	end
	local number = HorizontalGroup:new({})
	local function addArrow(text, new_index)
		local arrow = self:newButton({
			text = text,
			font_size = FONT_SIZE + 4,
			width = BAR_HEIGHT,
			height = BAR_HEIGHT,
			callback = function()
				self:showEntry((new_index - 1) % count + 1)
			end,
		})
		table.insert(number, arrow)
		table.insert(focusable, arrow)
	end
	local has_arrows = self.is_turned and count > 1
	if has_arrows then
		addArrow("‹", index - 1)
	end
	if has_arrows or not self.is_turned then
		table.insert(number, TextWidget:new({
			text = T(_("%1/%2"), index, count),
			face = Font:getFace("cfont", SMALL_FONT_SIZE),
		}))
	end
	if has_arrows then
		addArrow("›", index + 1)
	else
		table.insert(number, HorizontalSpan:new({ width = CARD_PADDING }))
	end
	return HorizontalGroup:new({
		turn,
		HorizontalSpan:new({ width = width - turn:getSize().w - number:getSize().w }),
		number,
	})
end

-- The question: the word, the sentence that it was saved with, and the book.
function Flashcards:makeFront(width, height, row)
	local title, authors = WordStore.titleOf(row)
	title = title and title ~= "" and title or _("Unknown book")
	if authors and authors ~= "" then
		title = title .. " (" .. authors:gsub("\n", ", ") .. ")"
	end
	local gap = 4 * GAP
	local word = newText(row.word, width, height / 3, 34, 20, 1, { is_bold = true })
	local book = newText(title, width, height / 5, 14, 13, 3)

	local sentence = row.context
	if sentence and sentence ~= "" then
		sentence = TextBoxWidget.PTF_HEADER .. TextUtil.mark(sentence, row.context_word or row.word, function(word)
			return TextBoxWidget.PTF_BOLD_START .. word .. TextBoxWidget.PTF_BOLD_END
		end)
	else
		sentence = _("(no context saved for this word)")
	end
	local room = height - word:getSize().h - book:getSize().h - 4 * gap
	return CenterContainer:new({
		dimen = Geom:new({ w = width, h = height }),
		VerticalGroup:new({
			word,
			VerticalSpan:new({ width = gap }),
			newText(sentence, width, room, 18, 13, math.huge),
			VerticalSpan:new({ width = gap }),
			book,
		}),
	})
end

-- The answer: the entry of a dictionary.
function Flashcards:makeBack(width, height, row)
	local entry = self.entries[self.entry_index]
	if not entry then
		local translate = self:newButton({
			text = _("Translate"),
			has_frame = true,
			max_width = width,
			height = BAR_HEIGHT,
			padding = CARD_PADDING,
			callback = function()
				self.plugin:translateText(row.word)
			end,
		})
		table.insert(self.layout, #self.layout, { translate }) -- above the buttons of the card
		local room = height - BAR_HEIGHT - 2 * GAP
		return CenterContainer:new({
			dimen = Geom:new({ w = width, h = height }),
			VerticalGroup:new({
				newText(T(_("No definition found for \"%1\"."), row.word), width, room, 18, 13, 3),
				VerticalSpan:new({ width = 2 * GAP }),
				translate,
			}),
		})
	end
	local word = newText(row.word, width, height / 4, 26, 18, 1, { is_bold = true })
	local dictionary = TextWidget:new({
		text = entry.dict or "",
		face = Font:getFace("cfont", 14),
		fgcolor = Blitbuffer.COLOR_GRAY_4,
		max_width = width,
		auto_para_direction = true,
	})
	local room = height - word:getSize().h - dictionary:getSize().h - 4 * GAP

	local definition = CardHtml.withoutSounds(entry.definition)
	local html = entry.is_html and definition or CardHtml.fromText(definition)
	local fields = self.plugin:getPage(html, entry.is_html and entry.css, entry.dictionary_resource_directory)
	fields.width, fields.height, fields.dialog = width, room, self
	fields.css = fields.css .. "\na[href] { text-decoration: none; }" -- links lead nowhere here
	local page, has_pages = Card.newPage(fields)
	if has_pages then
		self.page_area = page
	end
	return VerticalGroup:new({
		VerticalSpan:new({ width = GAP }),
		word,
		VerticalSpan:new({ width = GAP }),
		page,
		VerticalSpan:new({ width = GAP + room - page:getSize().h }),
		dictionary,
		VerticalSpan:new({ width = GAP }),
	})
end

-- The end of a round, and how it went.
function Flashcards:makeEnd(width, height)
	local rows = VerticalGroup:new({ newText(_("That was the last word."), width, height / 3, 24, 16, 2) })
	local known, again = #self:getAnswered("known"), #self:getAnswered("again")
	if known + again > 0 then
		table.insert(rows, VerticalSpan:new({ width = 4 * GAP }))
		table.insert(rows, newText(T(_("Got it: %1"), known) .. "\n" .. T(_("Again: %1"), again), width, height / 3, 18, 13, 2))
	end
	return CenterContainer:new({ dimen = Geom:new({ w = width, h = height }), rows })
end

function Flashcards:makeButtons(row, width)
	local buttons = {}
	local function addAnswer(answer, text)
		table.insert(buttons, {
			text = text .. (self.answers[row] == answer and " ✓" or ""),
			callback = function()
				self:answer(answer)
			end,
		})
	end
	if not row then
		local again = self:getAnswered("again")
		table.insert(buttons, {
			text = #again > 0 and T(_("Repeat %1 word(s)"), #again) or _("Start again"),
			callback = function()
				self:startRound(#again > 0 and again or self.round)
			end,
		})
		table.insert(buttons, {
			text = _("Exit Flashcards"),
			callback = function()
				self:onClose()
			end,
		})
	else
		if self.is_round then
			addAnswer("again", _("Again"))
			addAnswer("known", _("Got it"))
		end
		table.insert(buttons, {
			text = row.mastered and "↩ " .. _("Move to Review") or _("Mark as Mastered"),
			callback = function()
				self:toggleMastered(row)
			end,
		})
		if self.delete_callback then
			table.insert(buttons, {
				text = _("Delete"),
				callback = function()
					self:confirmDelete(row)
				end,
			})
		end
	end

	local group, focusable = HorizontalGroup:new({}), {}
	local button_width = math.floor((width - (#buttons - 1) * LINE) / #buttons)
	for i, fields in ipairs(buttons) do
		if i > 1 then
			table.insert(group, newLine(LINE, BAR_HEIGHT))
		end
		fields.width = i < #buttons and button_width or width - (#buttons - 1) * (button_width + LINE)
		fields.height = BAR_HEIGHT
		focusable[i] = self:newButton(fields)
		table.insert(group, focusable[i])
	end
	table.insert(self.layout, focusable)
	return group
end

-- The list ---------------------------------------------------------------------

local WordList = Panel:extend({
	plugin = nil,
	rows = nil, -- all words
	tabs = nil, -- the words to learn of this book and of all books, and the mastered ones
	tab = nil, -- "book", "all" or "mastered"
	first_line = 1, -- the first line of words on the screen
	ticked = nil, -- { [row] = true } while words are being selected
	is_hidden = false, -- the reader went straight to the flashcards
	titles = nil, -- of the books that have a word in common with another one
})

function WordList:init()
	self.has_book = self.plugin.ui.document ~= nil
	self:loadRows()
	self.tab = self.tab or self.has_book and (#self.tabs.book > 0 or #self.tabs.all == 0) and "book" or "all"
	Panel.init(self)
end

function WordList:loadRows()
	self.rows = WordStore.rows(self.plugin.ui) -- the last saved ones first
	self.ticked = nil
	self.titles = {}
	self.tabs = { book = {}, all = {}, mastered = {} }
	for __, row in ipairs(self.rows) do
		row.sort_key = TextUtil.sortKey(row.word)
		table.insert(row.mastered and self.tabs.mastered or self.tabs.all, row)
	end
	table.sort(self.tabs.all, function(a, b)
		if a.sort_key ~= b.sort_key then
			return a.sort_key < b.sort_key
		end
		return a.word < b.word
	end)
	for __, row in ipairs(self.tabs.all) do
		if row.is_this_book then
			table.insert(self.tabs.book, row)
		end
	end
end

function WordList:showTab(tab)
	self.tab, self.first_line = tab, 1
	return self:update()
end

function WordList:scrollTo(line)
	line = math.max(1, math.min(line, self.last_first_line))
	if line ~= self.first_line then
		self.first_line = line
		self:update()
	end
	return true
end

function WordList:goForward()
	return self:scrollTo(self.first_line + self.lines_shown)
end

function WordList:goBack()
	return self:scrollTo(self.first_line - self.lines_shown)
end

WordList.onNextPage = WordList.goForward
WordList.onPrevPage = WordList.goBack

function WordList:onPanRelease()
	local panned = self.panned or 0
	self.panned = nil
	return self:scrollTo(self.first_line - math.floor(panned / (BOX_HEIGHT + BOX_GAP) + 0.5))
end

function WordList:onClose()
	if self.ticked then
		return self:stopTicking()
	end
	UIManager:close(self)
	return true
end

function WordList:stopTicking()
	self.ticked = nil
	return self:update()
end

function WordList:tick(row)
	self.ticked = self.ticked or {}
	self.ticked[row] = not self.ticked[row] or nil
	return self:update()
end

function WordList:getTicked()
	local rows = {}
	for __, row in ipairs(self.tabs[self.tab]) do
		if self.ticked and self.ticked[row] then
			table.insert(rows, row)
		end
	end
	return rows
end

function WordList:confirmDelete(message, delete)
	UIManager:show(ConfirmBox:new({
		text = message,
		ok_text = _("Delete"),
		ok_callback = function()
			if not delete() then
				self.plugin:notify(_("The change could not be saved."))
			end
			self:loadRows()
			self:update()
		end,
	}))
end

function WordList:deleteTicked()
	local rows = self:getTicked()
	self:confirmDelete(T(_("Delete %1 selected word(s)?"), #rows), function()
		return WordStore.remove(rows)
	end)
end

function WordList:showMenu()
	local dialog
	local function newRow(text, is_enabled, callback)
		return {
			{
				text = text,
				enabled = is_enabled,
				callback = function()
					UIManager:close(dialog)
					callback()
				end,
			},
		}
	end
	local buttons
	if self.ticked then
		local has_ticked = next(self.ticked) ~= nil
		buttons = {
			newRow(_("Select all"), true, function()
				for __, row in ipairs(self.tabs[self.tab]) do
					self.ticked[row] = true
				end
				self:update()
			end),
			newRow(_("Deselect all"), has_ticked, function()
				self.ticked = {}
				self:update()
			end),
			newRow(_("Export selected"), has_ticked, function()
				WordExport.run(self.plugin, self:getTicked(), self)
			end),
			newRow(_("Delete selected"), has_ticked, function()
				self:deleteTicked()
			end),
			newRow(_("Exit select mode"), true, function()
				self:stopTicking()
			end),
		}
	else
		buttons = {
			newRow(_("Select multiple"), #self.tabs[self.tab] > 0, function()
				self.ticked = {}
				self:update()
			end),
			newRow(_("Export these words"), #self.tabs[self.tab] > 0, function()
				WordExport.run(self.plugin, self.tabs[self.tab], self)
			end),
			newRow(_("Delete all saved words"), #self.rows > 0, function()
				self:confirmDelete(_("Delete ALL saved words, from every book?\nThis cannot be undone."), WordStore.removeAll)
			end),
		}
	end
	dialog = ButtonDialog:new({
		buttons = buttons,
		shrink_unneeded_width = true,
		anchor = function()
			return self.menu_button.image.dimen, true -- below it
		end,
	})
	UIManager:show(dialog)
end

function WordList:showFlashcards(fields)
	fields.plugin = self.plugin
	fields.close_callback = function(tab)
		if self.is_hidden and not tab then
			return
		end
		if tab and tab ~= self.tab then
			self.tab, self.first_line = tab, 1
		end
		self:loadRows()
		self:update()
		if self.is_hidden then
			self.is_hidden = false
			UIManager:show(self)
		end
	end
	UIManager:show(Flashcards:new(fields))
	return true
end

function WordList:showShuffled()
	local rows = {}
	for i, row in ipairs(self.tabs[self.tab]) do
		local place = math.random(i)
		rows[i] = rows[place]
		rows[place] = row
	end
	return self:showFlashcards({ rows = rows, is_round = true })
end

function WordList:makeContent()
	local words = self.tabs[self.tab]
	local width = self.width - 2 * SIDE_MARGIN
	local n_ticked = #self:getTicked()

	local title = TitleBar:new({
		width = self.width,
		title = self.ticked and T(_("%1 word(s) selected"), n_ticked) or T(_("Word Review (%1)"), #self.rows),
		title_shrink_font_to_fit = true,
		left_icon = "appbar.menu",
		left_icon_tap_callback = function()
			self:showMenu()
		end,
		close_callback = function()
			self:onClose()
		end,
		show_parent = self,
	})
	self.menu_button = title.left_button
	for __, row in ipairs(title:generateHorizontalLayout()) do
		table.insert(self.layout, row)
	end

	local bottom
	if self.ticked then
		bottom = self:newButton({
			text = _("Delete selected"),
			font_size = FONT_SIZE + 2,
			is_bold = true,
			has_frame = true,
			width = width,
			height = Screen:scaleBySize(54),
			callback = n_ticked > 0 and function()
				self:deleteTicked()
			end or nil,
		})
	else
		bottom = self:newButton({
			text = _("Flashcards"),
			font_size = FONT_SIZE + 2,
			is_bold = true,
			has_frame = true,
			width = width,
			height = Screen:scaleBySize(54),
			callback = #words > 0 and function()
				self:showFlashcards({ rows = words, is_round = true })
			end or nil,
		})
	end

	local above = VerticalGroup:new({
		title,
		self:makeTabs(width),
		self:makeShuffle(width, #words > 0),
		newLine(width),
		VerticalSpan:new({ width = GAP }),
	})
	local below = VerticalGroup:new({
		VerticalSpan:new({ width = GAP }),
		bottom,
		VerticalSpan:new({ width = SIDE_MARGIN }),
	})
	self.first_focus = #words > 0 and #self.layout + 1 or 2 -- the first word, or the tabs
	local height = self.height - above:getSize().h - below:getSize().h
	local list = #words > 0 and self:makeLines(words, width, height) or self:makeEmpty(width, height)
	table.insert(self.layout, { bottom })
	return VerticalGroup:new({ above, list, below })
end

function WordList:makeTabs(width)
	local tabs = {
		{ id = "all", text = T(_("All (%1)"), #self.tabs.all) },
		{ id = "mastered", text = T(_("Mastered (%1)"), #self.tabs.mastered) },
	}
	if self.has_book then
		table.insert(tabs, 1, { id = "book", text = T(_("This Book (%1)"), #self.tabs.book) })
	end
	local tab_width = math.floor(width / #tabs)
	local group, focusable = HorizontalGroup:new({}), {}
	for i, tab in ipairs(tabs) do
		local is_shown = tab.id == self.tab
		focusable[i] = self:newButton({
			text = tab.text,
			is_bold = is_shown,
			width = tab_width,
			height = BAR_HEIGHT,
			callback = (is_shown or not self.ticked) and function()
				if not is_shown then
					self:showTab(tab.id)
				end
			end or nil,
		})
		table.insert(group, VerticalGroup:new({
			focusable[i],
			newLine(tab_width, Size.line.thick, is_shown and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE),
		}))
	end
	table.insert(self.layout, focusable)
	return group
end

-- The words to learn in random order. The place stays empty for the mastered ones, so that the list does not move.
function WordList:makeShuffle(width, has_words)
	local button
	if self.tab ~= "mastered" then
		button = self:newButton({
			text = _("Random"),
			max_width = width,
			height = BAR_HEIGHT,
			padding = SIDE_MARGIN,
			callback = has_words and not self.ticked and function()
				self:showShuffled()
			end or nil,
		})
		table.insert(self.layout, { button })
	end
	return CenterContainer:new({
		dimen = Geom:new({ w = width, h = BAR_HEIGHT }),
		button or HorizontalSpan:new({ width = 0 }),
	})
end

function WordList:makeEmpty(width, height)
	self.lines_shown, self.last_first_line, self.first_line = 1, 1, 1
	local rows = VerticalGroup:new({
		newText(#self.rows == 0 and _("No words saved yet") or _("No words in this view"), width, height, 18, 13, 2),
	})
	if #self.rows == 0 then
		table.insert(rows, VerticalSpan:new({ width = 2 * GAP }))
		table.insert(rows, newText(_("Tap “Save” on the dictionary card, and the word is kept here with its sentence."),
			math.floor(width * 0.8), height / 2, 16, 13, 4, { color = Blitbuffer.COLOR_GRAY_4 }))
	end
	return CenterContainer:new({ dimen = Geom:new({ w = width, h = height }), rows })
end

-- Only the lines on the screen are built: there may be thousands of words.
function WordList:makeLines(words, width, height)
	local line_height = BOX_HEIGHT + BOX_GAP
	local n_lines = math.ceil(#words / COLUMNS)
	self.lines_shown = math.max(1, math.floor((height + BOX_GAP) / line_height))
	self.last_first_line = math.max(1, n_lines - self.lines_shown + 1)
	self.first_line = math.min(self.first_line, self.last_first_line)

	local has_scroll_bar = n_lines > self.lines_shown
	local lines_width = width - (has_scroll_bar and SCROLL_BAR_WIDTH + BOX_GAP or 0)
	local box_width = math.floor((lines_width - (COLUMNS - 1) * BOX_GAP) / COLUMNS)
	local n_same = {} -- how often each word is in the list: it may be saved in several books
	for __, row in ipairs(words) do
		n_same[row.word] = (n_same[row.word] or 0) + 1
	end

	local lines = VerticalGroup:new({ align = "left" })
	for line = self.first_line, math.min(n_lines, self.first_line + self.lines_shown - 1) do
		if line > self.first_line then
			table.insert(lines, VerticalSpan:new({ width = BOX_GAP }))
		end
		local group, focusable = HorizontalGroup:new({}), {}
		for column = 1, COLUMNS do
			local index = (line - 1) * COLUMNS + column
			local row = words[index]
			if not row then
				break
			end
			local text = row.word .. (row.mastered and "  ✓" or "")
			if n_same[row.word] > 1 then
				self.titles[row.book] = self.titles[row.book] or WordStore.titleOf(row) or _("Unknown book")
				text = text .. " · " .. self.titles[row.book]
			end
			if column > 1 then
				table.insert(group, HorizontalSpan:new({ width = BOX_GAP }))
			end
			focusable[column] = self:newButton({
				text = text,
				font_size = FONT_SIZE,
				has_frame = true,
				width = box_width,
				height = BOX_HEIGHT,
				background = self.ticked and self.ticked[row] and Blitbuffer.COLOR_LIGHT_GRAY or nil,
				callback = function()
					if self.ticked then
						self:tick(row)
					else
						self:showFlashcards({
							rows = words,
							index = index,
							delete_callback = function(row_to_delete)
								return deleteRow(self.plugin, row_to_delete)
							end,
						})
					end
				end,
				hold_callback = function()
					if not (self.ticked and self.ticked[row]) then
						self:tick(row)
					end
				end,
			})
			table.insert(group, focusable[column])
		end
		table.insert(lines, group)
		table.insert(self.layout, focusable)
	end

	local content = HorizontalGroup:new({ align = "top", lines })
	if has_scroll_bar then
		table.insert(content, HorizontalSpan:new({ width = lines_width - lines:getSize().w + BOX_GAP }))
		table.insert(content, VerticalScrollBar:new({
			width = SCROLL_BAR_WIDTH,
			height = height,
			low = (self.first_line - 1) / n_lines,
			high = (self.first_line - 1 + self.lines_shown) / n_lines,
			scroll_callback = function(ratio)
				self:scrollTo(math.floor(ratio * n_lines - self.lines_shown / 2) + 1)
			end,
		}))
	else
		table.insert(content, HorizontalSpan:new({ width = width - lines:getSize().w }))
	end
	return VerticalGroup:new({ content, VerticalSpan:new({ width = height - content:getSize().h }) })
end

--- Opens the list of the saved words.
-- @param plugin the FloatingDictionary
function WordScreens.showWords(plugin)
	UIManager:show(WordList:new({ plugin = plugin }))
end

--- Shows the flashcard of one word, or several if it is saved in several books.
function WordScreens.showWord(plugin, word)
	local rows = WordStore.rows(plugin.ui, false, word)
	if #rows == 0 then
		return true
	end
	local is_deleted
	UIManager:show(Flashcards:new({
		plugin = plugin,
		rows = rows,
		delete_callback = function(row)
			is_deleted = deleteRow(plugin, row)
			return is_deleted
		end,
		close_callback = function(tab)
			if is_deleted then
				plugin:onSavedWordDeleted(word)
			end
			if tab then
				UIManager:show(WordList:new({ plugin = plugin, tab = tab }))
			end
		end,
	}))
	return true
end

--- Goes straight to a round of flashcards, in random order: the words to learn of the open book, or of all books if it has
-- none. Without any words, the list says how to save one.
function WordScreens.showFlashcards(plugin)
	local list = WordList:new({ plugin = plugin })
	if #list.tabs[list.tab] == 0 then
		UIManager:show(list)
	else
		list.is_hidden = true
		list:showShuffled()
	end
end

return WordScreens
