--@size 1072x1448 600x800
-- What is on the flashcards: words in all scripts, long phrases and long definitions, also after a rotation.
return function(t)
    local words = t:load("words")(t)
    local WordStore, plugin = t:module("WordStore"), t:plugin()
    local Screen = require("device").screen
    local util = require("util")

    -- the word in its sentence, whatever it looks like
    for i, case in ipairs({
        { "река", "Большая река течёт здесь." },
        { "日本", "昔、日本は広い国でした。" },
        { "apple tree", "There was an apple tree." },
        { "River", "Two rivers meet here.", "rivers" },
        { "don't", "I don’t know this one.", nil, "don’t" },
        { "river", "Rivers meet the river here, and a stream joined the River.", nil, "riverRiver" },
    }) do
        WordStore.removeAll()
        WordStore.add(t:ui(), case[1], case[2], case[3] or case[1])
        words.show()
        t:tap_text("^" .. case[1] .. "$")
        t:wait(0.2)
        local found = {}
        t:walk(t:top(), function(widget)
            local is_bold = rawget(widget, "_ptf_char_is_bold")
            for place, char in ipairs(is_bold and util.splitToChars(widget.text) or {}) do
                found[#found + 1] = is_bold[place] and char or nil
            end
        end)
        t:eq(table.concat(found), case[4] or case[3] or case[1], case[1] .. " stands out in its sentence")
        t:shot("sentence" .. i)
        t:close_windows()
    end

    -- a long phrase, and a long definition
    WordStore.removeAll()
    local phrase = "The river ran past the old apple tree, and a small stream joined the river near the well-known café"
    WordStore.add(t:ui(), phrase, phrase .. ". " .. phrase .. ".", phrase)
    local findEntries = plugin.findEntries
    plugin.findEntries = function()
        return { { dict = "Long", definition = ("<p>A long definition with many words.</p>"):rep(80), is_html = true } }
    end
    words.show()
    t:tap_text("^Flashcards$")
    t:wait(0.3)
    t:shot("phrase")
    local function check_width(what)
        t:walk(t:top(), function(widget)
            if type(rawget(widget, "text")) == "string" and widget.getSize and widget:getSize().w > t:top().card.dimen.w then
                t:check(false, what .. " is wider than the card")
            end
        end)
        local card = t:top().card.dimen
        t:check(card.x >= 0 and card.y >= 0 and card.x + card.w <= Screen:getWidth() and card.y + card.h <= Screen:getHeight(),
            what .. ": the card is on the screen")
    end
    check_width("a phrase")
    t:key("RPgFwd")
    t:shot("long")
    check_width("a long definition")
    local page = t:top().page_area
    local function number()
        return page.htmlbox_widget.page_number .. "/" .. page.htmlbox_widget.page_count
    end
    local n_pages = page.htmlbox_widget.page_count
    t:check(n_pages > 2, "it has several pages: " .. number())
    t:key("RPgFwd")
    t:eq(number(), "2/" .. n_pages, "the page key turns them")
    t:tap(page.dimen.x + page.dimen.w * 0.7, page.dimen.y + page.dimen.h * 0.5)
    t:eq(number(), "3/" .. n_pages, "so does a tap")
    for _ = 3, n_pages do
        t:tap(page.dimen.x + page.dimen.w * 0.7, page.dimen.y + page.dimen.h * 0.5)
    end
    t:check(number() == n_pages .. "/" .. n_pages and t:top().is_turned, "a tap too many does not turn the card")
    t:key("RPgFwd")
    t:eq(words.flashcard(), "end", "the page key goes on")
    t:key("RPgBack")

    Screen:setRotationMode(Screen.DEVICE_ROTATED_CLOCKWISE)
    t:broadcast("ScreenResize", Screen:getSize())
    t:wait(0.3)
    t:shot("rotated-phrase")
    check_width("rotated, a phrase")
    t:key("RPgFwd")
    t:shot("rotated-long")
    check_width("rotated, a definition")
    Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
    t:broadcast("ScreenResize", Screen:getSize())
    t:wait(0.3)
    plugin.findEntries = findEntries

    -- KOReader's menu, which the list was opened from, comes up anew when the screen is turned.
    t:close_windows()
    words.open_list("^All")
    t:tap_text("^Flashcards$")
    t:wait(0.3)
    local flashcards = t:top()
    for _, mode in ipairs({ Screen.DEVICE_ROTATED_CLOCKWISE, Screen.DEVICE_ROTATED_UPRIGHT }) do
        Screen:setRotationMode(mode)
        t:broadcast("ScreenResize", Screen:getSize())
        t:wait(0.3)
        t:check(t:top() == flashcards, "the flashcards stay on top")
    end
    t:key("Back")
    t:wait(0.3)
    t:check(t:top() ~= flashcards and t:find_text("^All %(1%)$", 1, true), "with the list below them")
end
