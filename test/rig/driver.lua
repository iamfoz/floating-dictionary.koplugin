-- KOReader user patch that runs one scenario inside the real app. Installed by run.py; see README.md.
-- A scenario file returns function(t); it runs as a coroutine under the live UIManager loop.
local ffi = require("ffi")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local SDL = require("ffi/SDL3").SDL
local UIManager = require("ui/uimanager")
local Screen = Device.screen

pcall(ffi.cdef, "bool SDL_PushEvent(union SDL_Event *event);")
pcall(ffi.cdef, "uint64_t SDL_GetTicksNS(void);")

local OUT = os.getenv("FD_OUT")
local report = io.open(OUT .. "/report.txt", "a")
report:setvbuf("line")
local function rep(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    report:write(table.concat(parts, " "), "\n")
end

-- run: 1 for the first start of KOReader, 2 for the restart of a scenario marked --@runs 2, and so on
-- variant: one of the words after --@variants; each gets a run of its own, at the same time as the others
local t = { checks = 0, fails = 0, run = tonumber(os.getenv("FD_RUN") or "1"), variant = os.getenv("FD_VARIANT"), out = OUT }

function t:log(...)
    rep("LOG ", ...)
end

function t:check(cond, msg)
    self.checks = self.checks + 1
    if not cond then
        self.fails = self.fails + 1
    end
    rep(cond and "OK  " or "FAIL", msg)
    return cond
end

function t:eq(got, want, msg)
    if got ~= want then
        msg = string.format("%s -- got %s, want %s", msg, tostring(got), tostring(want))
    end
    return self:check(got == want, msg)
end

-- Time -------------------------------------------------------------------------

local co
local function resume(...)
    local ok, err = coroutine.resume(co, ...)
    if not ok then
        rep("FAIL driver:", err)
    end
end

function t:wait(seconds)
    UIManager:scheduleIn(seconds or 0.3, resume)
    coroutine.yield()
end

-- Waits until fn() returns something truthy, and returns it (nil after the timeout).
function t:wait_for(fn, timeout)
    local waited = 0
    repeat
        local value = fn()
        if value then
            return value
        end
        self:wait(0.1)
        waited = waited + 0.1
    until waited > (timeout or 5)
end

-- Input: real SDL events, so KOReader's own gesture detector does the work ------

local function push(kind, x, y)
    local ev = ffi.new("union SDL_Event")
    if kind == "move" then
        ev.type = SDL.SDL_EVENT_MOUSE_MOTION
        ev.motion.x, ev.motion.y = x, y
        ev.motion.timestamp = SDL.SDL_GetTicksNS()
    else
        ev.type = kind == "down" and SDL.SDL_EVENT_MOUSE_BUTTON_DOWN or SDL.SDL_EVENT_MOUSE_BUTTON_UP
        ev.button.button = 1
        ev.button.x, ev.button.y = x, y
        ev.button.down = kind == "down"
        ev.button.clicks = 1
        ev.button.timestamp = SDL.SDL_GetTicksNS()
    end
    if not SDL.SDL_PushEvent(ev) then
        rep("LOG  SDL_PushEvent failed")
    end
end

-- Accepts x, y or a box (its centre is used).
local function xy(a, b)
    if type(a) == "table" then
        return a.x + (a.w or 0) / 2, a.y + (a.h or 0) / 2
    end
    return a, b
end

-- While a hold timer is pending KOReader's input loop runs no scheduled task, so a
-- quick touch has to be queued in one go: waiting between "down" and "up" makes a hold.
function t:push_tap(a, b)
    local x, y = xy(a, b)
    push("down", x, y)
    push("up", x, y)
end

function t:tap(a, b)
    self:push_tap(a, b)
    self:wait(0.45)
end

function t:hold(a, b, seconds)
    if type(a) == "table" then
        seconds = b
    end
    local x, y = xy(a, b)
    push("down", x, y)
    self:wait(seconds or 0.8)
    push("up", x, y)
    self:wait(0.5)
end

-- Long-press on a box, and a tap at x, y the given time after the finger is lifted.
function t:hold_and_tap(box, seconds, x, y)
    local hold_x, hold_y = xy(box)
    push("down", hold_x, hold_y)
    self:wait(0.8)
    push("up", hold_x, hold_y)
    if seconds > 0 then
        self:wait(seconds)
    end
    self:tap(x, y)
end

-- Long-press on box a, drag to box b, rest there for some time, lift.
function t:hold_drag(a, b, rest)
    local x1, y1 = xy(a)
    local x2, y2 = xy(b)
    push("down", x1, y1)
    self:wait(0.8)
    for i = 1, 8 do
        push("move", x1 + (x2 - x1) * i / 8, y1 + (y2 - y1) * i / 8)
        self:wait(0.05)
    end
    -- KOReader leaves movements out that follow each other too quickly. No finger is still, so there is always another one.
    self:wait(0.25)
    push("move", x2, y2)
    self:wait(rest or 0.2)
    push("up", x2, y2)
    self:wait(0.6)
end

function t:swipe(x1, y1, x2, y2)
    push("down", x1, y1)
    for i = 1, 6 do
        push("move", x1 + (x2 - x1) * i / 6, y1 + (y2 - y1) * i / 6)
    end
    push("up", x2, y2)
    self:wait(0.6)
end

-- A finger that drags something along, and rests before it is lifted.
function t:drag(x1, y1, x2, y2)
    push("down", x1, y1)
    for i = 1, 6 do
        push("move", x1 + (x2 - x1) * i / 6, y1 + (y2 - y1) * i / 6)
    end
    self:wait(1)
    push("up", x2, y2)
    self:wait(0.3)
end

-- Sends a key press by KOReader key name, e.g. "RPgFwd", "Back".
function t:key(name, modifier)
    local Key = require("device/key")
    UIManager:sendEvent(Event:new("KeyPress", Key:new(name, modifier and { [modifier] = true } or {})))
    self:wait(0.3)
end

function t:event(name, ...)
    UIManager:sendEvent(Event:new(name, ...))
    self:wait(0.2)
end

function t:broadcast(name, ...)
    UIManager:broadcastEvent(Event:new(name, ...))
    self:wait(0.2)
end

-- How often the whole screen flashes (black, on e-ink) while fn() runs.
function t:count_flashes(fn)
    local real, n = UIManager._refresh, 0
    UIManager._refresh = function(self, mode, region, ...)
        if mode == "full" and (not region or region.w == Screen:getWidth() and region.h == Screen:getHeight()) then
            n = n + 1
        end
        return real(self, mode, region, ...)
    end
    fn()
    self:wait(0.2)
    UIManager._refresh = real
    return n
end

-- Looking at the app -------------------------------------------------------------

function t:shot(name)
    UIManager:forceRePaint()
    local path = OUT .. "/" .. name .. ".png"
    os.remove(path)
    Screen:shot(path)
    rep("SHOT", path)
end

function t:ui()
    return require("apps/reader/readerui").instance
end

function t:fm()
    return require("apps/filemanager/filemanager").instance
end

function t:plugin()
    local host = self:ui() or self:fm()
    return host and host.floatingdictionary
end

-- The card on the screen, of a look-up or with a word to review, and what it shows.
function t:card()
    return self:plugin().current_popup or self:plugin().review_card
end

function t:card_shows(text)
    local card = self:card()
    return card ~= nil and card.html_body:find(text, 1, true) ~= nil
end

-- The headword of the card on top. (Up to version 6.2.4, the heading was part of the page with the definition.)
function t:card_word()
    local card = self:card()
    return card and (card.word or card.html_body:match('class="floatingdictionary%-word">([^<]*)'))
end

-- The dictionary the card names, without its "1/3" counter.
function t:card_dictionary()
    local card = self:card()
    if card and card.word then
        return card.dictionary_name
    end
    local name = card and card.html_body:match('class="floatingdictionary%-meta">([^<]*)')
    return name and (name:gsub(" · %d+/%d+$", ""))
end

-- That counter: "2/3", or nil when there is only one entry.
function t:card_counter()
    local card = self:card()
    return card and (card.counter or not card.word and card.html_body:match(" · (%d+/%d+)<") or nil)
end

-- What is printed on the page of the definition that the card shows, word by word:
-- { word =, line =, x =, y =, w =, h = } with places on the screen. The second value is the number of pages.
function t:card_words(card)
    local box = (card or self:card()).htmlwidget.htmlbox_widget
    local page = box.document:openPage(box.page_number)
    local out = {}
    for number, line in ipairs(page:getPageText() or {}) do
        for _, w in ipairs(line) do
            out[#out + 1] = Geom:new{
                x = box.dimen.x + w.x0, y = box.dimen.y + w.y0, w = w.x1 - w.x0, h = w.y1 - w.y0, word = w.word, line = number,
            }
        end
    end
    page:close()
    return out, box.page_count
end

-- The same as one text.
function t:card_text(card)
    local words, pages = self:card_words(card)
    for i, w in ipairs(words) do
        words[i] = w.word
    end
    return table.concat(words, " "), pages
end

-- Where the nth place of a word is in the definition on the screen.
function t:card_word_box(word, nth)
    local found = 0
    for _, w in ipairs(self:card_words()) do
        if w.word:gsub("^%p+", ""):gsub("%p+$", "") == word then
            found = found + 1
            if found == (nth or 1) then
                return w
            end
        end
    end
    self:check(false, "word not in the definition on the screen: " .. word)
end

-- Opens the card for a made-up entry, as if "river" had been looked up in the book. fields: of the entry.
function t:show_entry(definition, fields)
    local entry = { dict = "Rig", word = "river", definition = definition, is_html = true }
    for key, value in pairs(fields or {}) do
        entry[key] = value
    end
    self:ui().dictionary:showDict(entry.asked or entry.word, { entry }, entry.boxes or { self:word_box("river") })
    self:wait(0.3)
end

function t:card_trail()
    local texts = {}
    local trail = self:card() and self:card().trail
    self:walk(trail or {}, function(w)
        if w[1] == nil and type(w.text) == "string" then
            texts[#texts + 1] = w.text
        end
    end)
    return table.concat(texts)
end

function t:close_card()
    self:plugin():popCard()
    self:wait(0.1)
end

-- The box around everything dark inside a box, and its darkest grey.
function t:ink(box)
    local left, top, right, bottom, darkest = math.huge, math.huge, -1, -1, 255
    for y = math.floor(box.y), math.floor(box.y + box.h) - 1 do
        for x = math.floor(box.x), math.floor(box.x + box.w) - 1 do
            local grey = self:grey(x, y)
            if grey < 200 then
                left, top, right, bottom = math.min(left, x), math.min(top, y), math.max(right, x), math.max(bottom, y)
            end
            darkest = math.min(darkest, grey)
        end
    end
    return right >= 0 and Geom:new{ x = left, y = top, w = right - left + 1, h = bottom - top + 1 } or nil, darkest
end

-- Screen box of the nth link in the definition shown by the card.
function t:link_box(nth)
    local box = self:card().htmlwidget.htmlbox_widget
    local page = box.document:openPage(box.page_number)
    local link = page:getPageLinks()[nth or 1]
    page:close()
    return link and Geom:new{
        x = box.dimen.x + link.x0, y = box.dimen.y + link.y0, w = link.x1 - link.x0, h = link.y1 - link.y0,
    }
end

function t:small_menu()
    return self:plugin().action_menu_popup
end

-- Installs a dictionary: its folder, the lines of its .ifo file that differ from the usual ones, { word, text } pairs in the
-- order of the alphabet, and maybe { word, number of its entry } pairs for other words that lead to an entry. KOReader knows it
-- from the next t:reload_dictionaries() on.
function t:write_dictionary(folder, ifo, entries, synonyms)
    local dir = self:ui().dictionary.data_dir .. "/" .. folder
    require("util").makePath(dir)
    local index, texts, offset = {}, {}, 0
    local function number(n)
        return string.char(math.floor(n / 2 ^ 24) % 256, math.floor(n / 2 ^ 16) % 256, math.floor(n / 2 ^ 8) % 256, n % 256)
    end
    for i, entry in ipairs(entries) do
        index[i] = entry[1] .. "\0" .. number(offset) .. number(#entry[2])
        texts[i] = entry[2]
        offset = offset + #entry[2]
    end
    index = table.concat(index)
    local others = {}
    for i, synonym in ipairs(synonyms or {}) do
        others[i] = synonym[1] .. "\0" .. number(synonym[2] - 1)
    end
    if synonyms then
        ifo = ifo .. "\nsynwordcount=" .. #synonyms
    end
    for extension, content in pairs({
        idx = index,
        syn = synonyms and table.concat(others),
        dict = table.concat(texts),
        ifo = "StarDict's dict ifo file\nversion=2.4.2\n" .. ifo .. "\nwordcount=" .. #entries
            .. "\nidxfilesize=" .. #index .. "\nsametypesequence=m\n",
    }) do
        local file = assert(io.open(dir .. "/" .. folder .. "." .. extension, "wb"))
        file:write(content)
        file:close()
    end
end

-- KOReader reads its folders of dictionaries once. This makes it do so again, as after a restart.
function t:reload_dictionaries()
    local dictionary = self:ui().dictionary
    local user = dictionary.updateSdcvDictNamesOptions -- the plugin has a wrapper around init()
    local is_found
    for i = 1, 60 do
        if debug.getupvalue(user, i) == "available_ifos" then
            debug.setupvalue(user, i, false)
            is_found = true
        end
    end
    assert(is_found, "KOReader keeps its list of dictionaries somewhere else")
    dictionary:init()
end

-- The words saved for review in the open book, by key, as they are on the disk.
function t:saved_words()
    local ui, lfs = self:ui(), require("libs/libkoreader-lfs")
    local file = require("datastorage"):getSettingsDir() .. "/floatingdictionary_words.lua"
    if lfs.attributes(file) then
        for _, book in ipairs(dofile(file).books) do
            if book.md5 == ui.doc_settings:readSetting("partial_md5_checksum") then
                return book.words
            end
        end
        return {}
    end
    -- versions up to 6.2.4
    file = require("docsettings"):getSidecarDir(ui.document.file) .. "/wordreview_history.lua"
    return lfs.attributes(file) and dofile(file).words or {}
end

function t:n_windows()
    return #UIManager._window_stack
end

-- How many entries of the window stack show a widget that is already in it.
function t:n_duplicate_windows()
    local seen, n = {}, 0
    for _, window in ipairs(UIManager._window_stack) do
        if seen[window.widget] then
            n = n + 1
        end
        seen[window.widget] = true
    end
    return n
end

function t:top()
    return UIManager._window_stack[#UIManager._window_stack].widget
end

local CHILD_KEYS = {
    "widget", "content", "container", "movable", "movable_container", "frame", "layout_widget", "item_group",
    "main_content", "htmlbox_widget", "text_widget", "label_widget", "label_container", "button_table", "title_bar",
    "card", "menu_frame",
}

-- Depth-first walk; fn(widget, ancestors) returning true stops it.
local function walk(w, fn, seen, chain)
    if type(w) ~= "table" or seen[w] or #chain > 40 then
        return
    end
    seen[w] = true
    if fn(w, chain) then
        return w
    end
    chain[#chain + 1] = w
    for i = 1, #w do
        local found = walk(w[i], fn, seen, chain)
        if found then
            return found
        end
    end
    for _, key in ipairs(CHILD_KEYS) do
        local child = rawget(w, key)
        local found = type(child) == "table" and walk(child, fn, seen, chain)
        if found then
            return found
        end
    end
    chain[#chain] = nil
end

function t:walk(root, fn)
    return walk(root, fn, {}, {})
end

local function on_screen(d)
    return type(d) == "table" and d.x and d.y and (d.w or 0) > 0 and (d.h or 0) > 0
end

-- The area to touch for a widget: its own box if it takes gestures, else its nearest ancestor that does.
local function tap_box(w, chain)
    if on_screen(w.dimen) and (w.ges_events or w.callback) then
        return w.dimen, w
    end
    for i = #chain, 1, -1 do
        local a = chain[i]
        if on_screen(a.dimen) and ((a.ges_events and next(a.ges_events)) or a.callback) then
            return a.dimen, a
        end
    end
    if on_screen(w.dimen) then
        return w.dimen, w
    end
end

-- Every string on screen, topmost window first: { text =, box =, widget =, level = }.
function t:texts(only_top)
    local out = {}
    for i = #UIManager._window_stack, 1, -1 do
        self:walk(UIManager._window_stack[i].widget, function(w, chain)
            local text = rawget(w, "text")
            if type(text) ~= "string" or text == "" then
                return
            end
            local box, owner = tap_box(w, chain)
            local last = out[#out]
            if last and last.text == text and last.level == i and last.owner == owner then
                return -- a button and its own label
            end
            out[#out + 1] = {
                text = text,
                box = box and Geom:new{ x = box.x, y = box.y, w = box.w, h = box.h },
                owner = owner,
                widget = w,
                level = i,
            }
        end)
        if only_top then
            break
        end
    end
    return out
end

-- A text without the invisible marks that KOReader puts around names in another script.
function t:plain(text)
    return (text:gsub("\226\129[\166-\169]", ""))
end

-- nth string matching a Lua pattern
function t:find_text(pattern, nth, only_top)
    local n = 0
    for _, entry in ipairs(self:texts(only_top)) do
        if entry.text:find(pattern) then
            n = n + 1
            if n == (nth or 1) then
                return entry
            end
        end
    end
end

function t:tap_text(pattern, nth)
    local entry = self:find_text(pattern, nth)
    if not (entry and entry.box) then
        return self:check(false, "nothing to tap that reads " .. pattern)
    end
    self:tap(entry.box)
    return true
end

-- The button in the footer of the card for an action such as "translate".
function t:action_button(id)
    local card = self:card()
    if card and card.buttons then
        for i, button in ipairs(card.actions or {}) do
            if button.id == id then
                return card.buttons[i]
            end
        end
        return
    end
    -- up to version 6.2.5
    local index, label, n = nil, nil, 0
    for i, action in ipairs(self:plugin():getVisibleActions()) do
        if action.id == id then
            -- buttons of other plugins may be missing, so those are found by their text
            index, label = i, action.kind == "external_button" and self:plugin():getActionButtonLabel(action)
        end
    end
    return index and self:walk(self:card(), function(w)
        if not w.onTapSelectButton then
            return false
        end
        n = n + 1
        return label and w.text == label or not label and n == index
    end)
end

function t:tap_action(id)
    local button = self:action_button(id)
    if self:check(button, "the card has a button for " .. id) then
        self:tap(button.dimen)
    end
end

function t:hold_text(pattern, nth)
    local entry = self:find_text(pattern, nth)
    if not (entry and entry.box) then
        return self:check(false, "nothing to long-press that reads " .. pattern)
    end
    self:hold(entry.box)
    return true
end

function t:dump_texts(tag)
    for _, e in ipairs(self:texts()) do
        rep("TEXT", tag or "", "L" .. e.level,
            e.box and string.format("@%d,%d %dx%d", e.box.x, e.box.y, e.box.w, e.box.h) or "@?", "[" .. e.text:sub(1, 90) .. "]")
    end
end

-- Screen box of the nth occurrence of a word on the current page (EPUB, PDF, DjVu...).
function t:word_box(word, nth)
    local ui = self:ui()
    local seen, found = {}, 0
    local w, h = Screen:getWidth(), Screen:getHeight()
    local step_x, step_y = math.max(6, math.floor(w / 110)), math.max(6, math.floor(h / 160))
    for y = 4, h - 4, step_y do
        for x = 4, w - 4, step_x do
            local pos = ui.view:screenToPageTransform(Geom:new{ x = x, y = y, w = 0, h = 0 })
            local ok, hit = pcall(ui.document.getWordFromPosition, ui.document, pos)
            if pos and ok and hit and hit.word and hit.sbox then
                local box = hit.sbox
                if ui.paging then
                    box = ui.view:pageToScreenTransform(pos.page, box) or box
                end
                local key = box.x .. "," .. box.y
                local clean = hit.word:gsub("^[%p%s]+", ""):gsub("[%p%s]+$", "")
                if not seen[key] and (clean == word or hit.word == word) then
                    found = found + 1
                    if found == (nth or 1) then
                        return Geom:new{ x = box.x, y = box.y, w = box.w, h = box.h }
                    end
                end
                seen[key] = true
            end
        end
    end
    self:check(false, "word not on this page: " .. word)
end

-- Grey level (0 black .. 255 white) of a pixel of the last painted screen.
function t:grey(x, y)
    return Screen.bb:getPixel(x, y):getColor8().a
end

-- Its colour, as the reader sees it: also in KOReader's night mode, where the buffer holds the opposite.
function t:rgb(x, y)
    local px, py = Screen.bb:getPhysicalCoordinates(x, y)
    local color = Screen.bb:getPixelP(px, py)[0]:getColorRGB24()
    return color.r, color.g, color.b
end

function t:repaint()
    UIManager:setDirty(self:ui().dialog, "ui")
    UIManager:forceRePaint()
end

-- Is the word at this box shown as selected (grey behind it)? No window may cover it.
function t:is_marked(box)
    return self:grey(box.x + 1, box.y + 2) < 250
end

-- Highlights the text between two boxes with KOReader's own code. fields: drawer, color, note.
-- Returns its number in the list of highlights.
function t:highlight(from, to, fields)
    local ui = self:ui()
    local function centre(box)
        return { x = box.x + box.w / 2, y = box.y + box.h / 2 }
    end
    local selected = ui.document:getTextFromPositions(centre(from), centre(to))
    for key, value in pairs(fields) do
        selected[key] = value
    end
    ui.highlight.selected_text = selected
    local index = ui.highlight:saveHighlight(false)
    ui.highlight:clear()
    return index
end

-- Closes the book as a reader does, which saves it. (The end of a scenario does not.)
function t:close_book()
    self:close_windows()
    self:ui():handleEvent(Event:new("Home"))
    self:wait(0.8)
end

-- Closes everything that lies over the book.
function t:close_windows()
    while UIManager._window_stack[2] do
        local widget = self:top()
        if widget.onClose then
            widget:onClose()
        end
        UIManager:close(widget)
    end
    self:wait(0.2)
end

-- Menus ----------------------------------------------------------------------------

function t:menu_table()
    local items = {}
    self:plugin():addToMainMenu(items)
    return items.floatingdictionary
end

-- Evaluates every *_func of the plugin's menu, as opening each sub-menu would.
-- Returns the rows ({ path, text, item, checked, enabled }) and the errors met.
function t:crawl_menu()
    local rows, errors = {}, {}
    local function eval(path, what, f, ...)
        local ok, result = pcall(f, ...)
        if ok then
            return result
        end
        errors[#errors + 1] = path .. " " .. what .. ": " .. tostring(result)
    end
    local function visit(items, path, depth)
        for i, item in ipairs(items) do
            local text = item.text_func and eval(path .. "/#" .. i, "text_func", item.text_func) or item.text or "?"
            local row = { path = path .. "/" .. tostring(text), text = text, item = item }
            row.checked = item.checked_func and eval(row.path, "checked_func", item.checked_func)
            if item.enabled_func then
                row.enabled = eval(row.path, "enabled_func", item.enabled_func)
            end
            rows[#rows + 1] = row
            local sub = item.sub_item_table
                or (item.sub_item_table_func and eval(row.path, "sub_item_table_func", item.sub_item_table_func))
            if type(sub) == "table" and depth < 8 then
                visit(sub, row.path, depth + 1)
            end
        end
    end
    visit({ self:menu_table() }, "", 0)
    return rows, errors
end

-- The number of the row that reads like this, or else of the first one with this in it.
local function find_label(menu, label)
    local index
    for i, item in ipairs(menu.item_table) do
        local text = item.text_func and item.text_func(menu) or item.text -- in KOReader's order
        if text == label then
            return i
        elseif not index and type(text) == "string" and text:find(label, 1, true) then
            index = i
        end
    end
    return index
end

-- Opens the real menu and taps its way to a sub-menu, matching rows by plain text.
function t:open_menu(...)
    local host = self:ui() or self:fm()
    host.menu:onShowMenu()
    self:wait(0.4)
    local menu
    for i = #UIManager._window_stack, 1, -1 do
        menu = menu or self:walk(UIManager._window_stack[i].widget, function(w)
            return rawget(w, "tab_item_table") ~= nil
        end)
    end
    local function find_row(label)
        local index = find_label(menu, label)
        return index and menu.item_table[index]
    end
    local labels = { ... }
    for tab = 1, #menu.tab_item_table do
        menu:switchMenuTab(tab)
        self:wait(0.1)
        if find_row(labels[1]) then
            break
        end
    end
    for _, label in ipairs(labels) do
        local item = find_row(label)
        if not item then
            self:check(false, "no menu row reads " .. label)
            return menu
        end
        menu:onMenuSelect(item)
        self:wait(0.3)
    end
    return menu
end

-- Screen box of a row of the open menu; turns the pages of the menu as needed.
function t:row_box(menu, label)
    local index = find_label(menu, label)
    if index then
        local page = math.floor((index - 1) / menu.perpage) + 1
        if menu.page ~= page then
            menu:onGotoPage(page)
            self:wait(0.2)
        end
        for _, row in ipairs(menu.item_group) do
            if rawget(row, "item") == menu.item_table[index] then
                return row.dimen
            end
        end
    end
    self:check(false, "no menu row to touch reads " .. label)
end

function t:tap_row(menu, label)
    local box = self:row_box(menu, label)
    if box then
        self:tap(box)
        return true
    end
end

function t:row_texts(menu)
    local texts = {}
    for i, item in ipairs(menu.item_table) do
        texts[i] = item.text or (item.text_func and item.text_func(menu)) or "?"
    end
    return texts
end

-- KOReader's window in which a list is put in order. Its rows are found by their text.
local function sort_window()
    for i = #UIManager._window_stack, 1, -1 do -- a message may be above it
        local window = UIManager._window_stack[i].widget
        if window.footer_ok and window.footer_last_down then
            return window
        end
    end
    error("no list is open")
end

local function sort_rows()
    local rows = {}
    t:walk(sort_window(), function(w)
        if rawget(w, "checkmark_widget") and rawget(w, "item") then
            rows[#rows + 1] = w
        end
    end)
    return rows
end

local function sort_row(text)
    for _, row in ipairs(sort_rows()) do
        if row.item.text:find(text, 1, true) then
            return row
        end
    end
    t:check(false, "no row of the list reads " .. text)
end

-- "+Highlight, -Wikipedia, Rig English": what the window shows, with + and - for ticks.
function t:sort_state()
    local texts = {}
    for i, row in ipairs(sort_rows()) do
        local is_ticked = row.item.checked_func and row.item.checked_func()
        texts[i] = (is_ticked == nil and "" or is_ticked and "+" or "-") .. row.item.text
    end
    return table.concat(texts, ", ")
end

function t:sort_tick(text)
    local row = sort_row(text)
    if row then
        self:tap(row.checkmark_widget.dimen)
        self:wait(0.2)
    end
end

-- steps: how many places down, or up if it is negative. Taps ✓ to put the row down.
function t:sort_move(text, steps)
    local row = sort_row(text)
    if row then
        self:tap(row.dimen.x + row.dimen.w / 2, row.dimen.y + row.dimen.h / 2)
        self:wait(0.2)
        for _ = 1, math.abs(steps) do
            local window = sort_window()
            self:tap((steps > 0 and window.footer_last_down or window.footer_first_up).dimen)
            self:wait(0.15)
        end
        self:tap(sort_window().footer_ok.dimen)
        self:wait(0.2)
    end
end

-- ✓ or ✕. Newer versions of KOReader ask before they drop changes.
function t:sort_close(keeps_changes)
    local window = sort_window()
    self:tap(window[keeps_changes and "footer_ok" or "footer_cancel"].dimen)
    self:wait(0.3)
    if not keeps_changes and self:top() ~= window and self:find_text("^Discard$") then
        self:tap_text("^Discard$")
        self:wait(0.3)
        return true -- it has asked
    end
end

-- One of the plugin's own modules, by the name that main.lua gives it.
function t:module(name)
    for _, fn in pairs(getmetatable(self:plugin()).__index) do
        for i = 1, type(fn) == "function" and debug.getinfo(fn, "u").nups or 0 do
            local upvalue, value = debug.getupvalue(fn, i)
            if upvalue == name then
                return value
            end
        end
    end
end

-- Loads a file of helpers from the folder of the test rig.
function t:load(name)
    return dofile(os.getenv("FD_RIG") .. "/" .. name .. ".lua")
end

function t:get(key)
    return G_reader_settings:readSetting(key)
end

function t:set(key, value)
    G_reader_settings:saveSetting(key, value)
end

-- Run --------------------------------------------------------------------------------

local scenario = assert(loadfile(os.getenv("FD_SCENARIO")))()
co = coroutine.create(function()
    xpcall(function()
        scenario(t)
    end, function(err)
        t.fails = t.fails + 1
        rep("FAIL scenario error:", err)
        rep(debug.traceback())
    end)
    rep(string.format("DONE run=%d checks=%d fails=%d", t.run, t.checks, t.fails))
    UIManager:scheduleIn(0.1, function()
        UIManager:quit(t.fails == 0 and 0 or 3)
    end)
end)
-- Starts when the book, or the file browser, has been open for a second. Before that, KOReader ignores all input, and it
-- and the plugin still have things to do. How long KOReader takes to start depends on what else the computer is doing.
local function start()
    if t:ui() or t:fm() then
        UIManager:scheduleIn(1, resume)
    else
        UIManager:scheduleIn(0.1, start)
    end
end
UIManager:scheduleIn(0.1, start)
