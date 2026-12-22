--@size 1072x1448 600x800
-- What is on the flashcards: words in all scripts, long phrases, sentences and definitions, also after a rotation.
return function(t)
    local ffi = require("ffi")
    local SDL = require("ffi/SDL3")
    pcall(ffi.cdef, "bool SDL_SetWindowSize(struct SDL_Window *window, int w, int h);")
    local words = t:load("words")(t)
    local WordStore, plugin = t:module("WordStore"), t:plugin()
    local Screen = require("device").screen
    local util = require("util")
    local W, H = Screen:getWidth(), Screen:getHeight()

    local function show(word, sentence, printed)
        t:close_windows()
        WordStore.removeAll()
        WordStore.add(t:ui(), word, sentence, printed or word)
        words.show()
        t:tap_text("^Flashcards$")
        t:wait(0.3)
    end
    local function has(pattern)
        return t:find_text(pattern, 1, true) ~= nil
    end
    local function check_card(what)
        local card, widest = nil, 0
        t:walk(t:top(), function(widget)
            card = card or rawget(widget, "onSwipe") and widget.dimen
            if card and type(rawget(widget, "text")) == "string" then
                widest = math.max(widest, widget:getSize().w)
            end
        end)
        t:check(card.x >= 0 and card.y >= 0 and card.x + card.w <= Screen:getWidth() and card.y + card.h <= Screen:getHeight(),
            what .. ": the card is on the screen")
        t:check(math.abs(2 * card.x + card.w - Screen:getWidth()) <= 2, what .. ": in the middle")
        t:check(widest < card.w, what .. ": the text is on the card")
    end
    -- The longest text on the card, and its scroll bar
    local function long_text()
        local text, bar
        t:walk(t:top(), function(widget)
            bar = bar or rawget(widget, "v_scroll_bar")
            local lines = rawget(widget, "vertical_string_list")
            if lines and #lines > (text and #text.vertical_string_list or 0) then
                text = widget
            end
        end)
        return text, bar or {}
    end

    -- the word in its sentence, whatever it looks like
    for i, case in ipairs({
        { "река", "Большая река течёт здесь." },
        { "日本", "昔、日本は広い国でした。" },
        { "नदी", "यह एक बड़ी नदी है।" },
        { "نهر", "هذا نهر كبير في البلاد البعيدة." },
        { "apple tree", "There was an apple tree." },
        { "River", "Two rivers meet here.", "rivers" },
        { "don't", "I don’t know this one.", nil, "don’t" },
        { "river", "Rivers meet the river here, and a stream joined the River.", nil, "riverRiver" },
    }) do
        show(unpack(case))
        local found = {}
        t:walk(t:top(), function(widget)
            local is_bold = rawget(widget, "_ptf_char_is_bold")
            for place, char in ipairs(is_bold and util.splitToChars(widget.text) or {}) do
                found[#found + 1] = is_bold[place] and char or nil
            end
        end)
        t:eq(table.concat(found), case[4] or case[3] or case[1], case[1] .. " stands out in its sentence")
        t:shot("sentence" .. i)
    end

    local japanese = "昔、Linuxは小さなプログラムでしたが、今では世界中の多くの人々が毎日の仕事や生活の中で使っています。とても便利です。"
    show("Linux", japanese)
    t:shot("japanese")
    t:check(has("^" .. japanese .. "$"), "a sentence without spaces is not cut off")

    -- long words and phrases
    local long_word = "Rindfleischetikettierungsüberwachungsaufgabenübertragungsgesetz"
    show(long_word, "Das " .. long_word .. " war lang.")
    t:shot("word")
    check_card("a long word")
    t:check(has("^Das " .. long_word .. " war lang%.$"), "it is not cut off in its sentence")
    local phrase = "The river ran past the old apple tree, and a small stream joined the river near the well-known café"
    show(phrase, phrase .. ". " .. phrase .. ".")
    t:shot("phrase")
    check_card("a phrase")
    show(phrase:rep(10, " "), phrase)
    t:shot("phrases")
    check_card("a phrase without an end")

    -- a sentence that is longer than the screen
    show("river", (phrase .. ", "):rep(40) .. "and that was the end.")
    t:shot("sentence")
    check_card("a long sentence")
    for _ = 1, 10 do
        t:key("RPgFwd")
    end
    t:eq(select(2, long_text()).high, 1, "it can be read to its end")
    t:tap_text("^Mark as Mastered$")
    t:check(has("Move to Review"), "and the word can be marked as learnt")

    -- a long definition
    local findEntries = plugin.findEntries
    plugin.findEntries = function()
        return { { dict = "Long", definition = ("<li>A long definition with so many words that they need two lines.</li>"):rep(80), is_html = true } }
    end
    show("river", "The river ran.")
    t:tap_text("^See Definition$")
    t:shot("definition")
    check_card("a long definition")
    local text, bar = long_text()
    t:check(bar.touch_dimen and text.dimen.x + text.dimen.w <= bar.touch_dimen.x, "its lines end before the scroll bar")
    t:check(bar.touch_dimen and bar.touch_dimen.h % text:getLineHeight() == 0, "and none of them is cut off")
    t:key("RPgFwd")
    t:key("RPgFwd")
    local low = select(2, long_text()).low

    local function resize(w, h)
        SDL.SDL.SDL_SetWindowSize(SDL.screen, w, h)
        t:wait_for(function() return Screen:getWidth() == w end, 5)
        t:wait(1)
    end
    resize(H, W)
    t:shot("turned-definition")
    check_card("after a rotation, a definition")
    t:check(low and math.abs(select(2, long_text()).low - low) < 0.03, "it stays where it was")
    t:tap_text("Context")
    t:check(has("^See Definition$"), "what can be touched is where it can be seen")
    show(phrase, (phrase .. ", "):rep(40))
    t:shot("turned-phrase")
    check_card("on a wide screen, a phrase and a long sentence")
    resize(W, H)
    check_card("and back")
    t:close_windows()
    plugin.findEntries = findEntries
end
