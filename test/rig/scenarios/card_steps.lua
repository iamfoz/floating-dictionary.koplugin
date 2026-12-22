--@variants first_word second_word small_menu next_word
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "sm_add_note", "wikipedia", "search_book", "ext:rig" } }
--@settings { ["floatingdictionary_wordreview_on_resume"] = false }
-- KOReader passes a function with some look-ups, to take away the mark in a footnote for example. It is called once when the
-- look-up is over, however that ends, and not while the card is still open.
return function(t)
    local plugin, ui = t:plugin(), t:ui()
    local UIManager = require("ui/uimanager")
    local NetworkMgr = require("ui/network/manager")
    local function go_online(_, callback)
        callback()
    end
    NetworkMgr.runWhenOnline = go_online
    require("ui/translator").showTranslation = function() end
    ui.wikipedia.onLookupWikipedia = function(_, _, _, _, _, _, when_closed) when_closed() end
    ui.dictionary:addToDictButtons({ id = "rig", text = "Rig", callback = function() end })
    ui.dictionary:addToDictButtons({ id = "assistant_dictionary", text = "Assistant", callback = function() end })

    local n_calls
    local function count()
        n_calls = n_calls + 1
    end
    local function look_up()
        n_calls = 0
        t:event("LookupWord", "river", nil, nil, nil, nil, count)
        t:wait(0.3)
    end
    local function look_up_in_card(word)
        t:hold(t:card_word_box(word))
        t:wait(0.3)
        t:check(t:card_word() == word and n_calls == 0, "the look-up goes on with " .. word)
    end
    local function select_in_book() -- KOReader's "Search with preset" does both: a word of the book, and a function
        n_calls = 0
        local onLookupWord = ui.dictionary.onLookupWord
        ui.dictionary.onLookupWord = function(self, word, is_sane, boxes, highlight, link)
            return onLookupWord(self, word, is_sane, boxes, highlight, link, count)
        end
        t:hold(t:word_box("river"))
        t:wait(0.3)
        ui.dictionary.onLookupWord = onLookupWord
    end
    local function check_end(name)
        t:wait_for(function() return n_calls > 0 end, 3)
        t:close_windows()
        t:eq(n_calls, 1, name .. ": the end is told once")
        t:check(not t:card() and #plugin.cascade_history == 0, "and nothing is left of the look-up")
        ui.highlight:clear()
        ui.annotation.annotations = {}
    end

    if t.variant == "small_menu" then -- its actions leave the card open, but for a search
        for _, label in ipairs({ "Highlight", "Note", "Wiki", "Rig" }) do
            select_in_book()
            t:tap(t:find_text("^" .. label .. "$").box)
            t:wait(0.4)
            t:check(t:card() and n_calls == 0, label .. " in the small menu does not end the look-up")
            while t:top() ~= t:card() and t:n_windows() > 1 do -- the form for the note
                UIManager:close(t:top())
            end
            t:close_card()
            check_end(label .. " in the small menu, and then the card is closed")
        end
        select_in_book()
        t:tap(t:find_text("^Highlight$").box)
        t:wait(0.4)
        t:tap_action("highlight")
        check_end("Highlight in the small menu, and then on the card")
        select_in_book()
        t:tap(t:find_text("^Search$").box)
        check_end("Search in the small menu")

    elseif t.variant == "next_word" then
        -- The next look-up begins before anybody can know that the other plugin has nothing more to show.
        local Answer = require("ui/widget/infomessage"):extend({ text = "An answer" })
        function Answer:onCloseWidget() end
        package.loaded["assistant_viewer"] = Answer
        for _, id in ipairs({ "rig", "assistant_dictionary" }) do
            look_up()
            t:tap_action("ext:" .. id)
            t:hold(t:word_box("The"))
            t:wait_for(function() return n_calls > 0 end, 3)
            t:eq(n_calls, 1, id .. ", then another word: the end is told once")
            t:check(t:card() and ui.highlight.selected_text, "and the new word stays selected")
            if id == "assistant_dictionary" then
                local answer = Answer:new()
                UIManager:show(answer) -- from the small menu
                UIManager:close(answer)
            end
            t:wait(2)
            t:check(t:card() and ui.highlight.selected_text and n_calls == 1, "for as long as its card is open")
            t:close_windows()
        end

    else
        local ways = {
            { "a tap beside the card", function() t:tap(536, 60) end },
            { "Back", function() t:key("Back") end },
            { "a swipe away", function()
                local box = t:card().container.dimen
                t:swipe(536, box.y + 20, 536, box.y + 220)
            end },
            { "Search", function() t:tap_action("search_book") end },
            { "Save", function() t:tap_action("vocabulary") end },
            { "Translate", function() t:tap_action("translate") end },
            { "Wikipedia", function() t:tap_action("wikipedia") end },
            { "Wikipedia without a connection, and then Back", function()
                NetworkMgr.runWhenOnline = function() end -- the reader does not want one
                t:tap_action("wikipedia")
                t:wait(0.3)
                t:check(t:card() and n_calls == 0, "without a connection, the card stays open")
                NetworkMgr.runWhenOnline = go_online
                t:key("Back")
            end },
            { "Highlight", function() t:tap_action("highlight") end },
            { "the button of another plugin", function() t:tap_action("ext:rig") end },
            { "another look-up", function() t:hold(t:word_box("The")) end },
            { "the device going to sleep", function()
                t:broadcast("Suspend")
                t:broadcast("Resume")
            end },
        }
        for _, way in ipairs(ways) do
            if way[1] == "Highlight" then
                select_in_book()
            else
                look_up()
            end
            if t.variant == "second_word" then
                look_up_in_card("stream")
            end
            way[2]()
            check_end(way[1])
        end
        if t.variant == "second_word" then -- a long trail does not forget who waits for its first word
            look_up()
            for _, word in ipairs({ "stream", "river", "stream", "river" }) do
                look_up_in_card(word)
            end
            t:key("Back")
            check_end("Back, after five words")
        end
    end
end
