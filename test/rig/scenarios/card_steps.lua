-- A look-up that goes on with words from the definition: each step comes back as the reader left it, and whoever waits for
-- the end of the look-up hears of it once, however it ends.
return function(t)
    local plugin, ui = t:plugin(), t:ui()
    local function look_up_in_card(word)
        t:hold(t:card_word_box(word))
        t:wait(0.6)
    end

    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(t:small_menu(), "a word in the book has the small menu beside its card")
    t:tap_action("nav_next")
    t:wait(0.3)
    t:eq(t:card_dictionary(), "Rig Español", "the second dictionary")
    look_up_in_card("río")
    t:eq(t:card_word(), "río", "a word of its entry is looked up")
    t:check(not t:small_menu() and t:n_windows() == 2, "the small menu is about the word in the book, and goes")
    t:tap_text("^river$")
    t:wait(0.4)
    t:eq(t:card_word() .. " in " .. t:card_dictionary(), "river in Rig Español", "back to the dictionary that was left")
    t:close_card()

    t:hold(t:word_box("set"))
    t:wait(0.6)
    t:key("RPgFwd")
    t:key("RPgFwd")
    local left = t:card_text()
    look_up_in_card("small")
    t:check(t:card_text() ~= left, "a word on the third page of a long entry is looked up")
    t:tap_text("^set$")
    t:wait(0.4)
    t:eq(t:card_text(), left, "back to that page")
    t:close_card()

    -- KOReader passes a function with some look-ups, to take away the mark in a footnote for example.
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    require("ui/translator").showTranslation = function() end
    ui.wikipedia.onLookupWikipedia = function(_, _, _, _, _, _, when_closed) when_closed() end
    ui.dictionary:addToDictButtons({ id = "rig", text = "Rig", callback = function() end })
    local ways = {
        { "a tap beside the card", function() t:tap(536, 60) end },
        { "Back", function()
            if t:small_menu() then
                t:key("Back") -- closes this first
            end
            t:key("Back")
        end },
        { "a swipe away", function()
            local box = t:card().htmlwidget.dimen
            t:swipe(536, box.y + 10, 536, box.y + 210)
        end },
        { "Search", function() t:tap_action("search_book") end },
        { "Translate", function() t:tap_action("translate") end },
        { "Wikipedia", function() t:tap_action("wikipedia") end },
        { "the button of another plugin", function() t:tap_action("ext:rig") end },
        { "another look-up", function() t:hold(t:word_box("The")) end },
        { "the device going to sleep", function() t:broadcast("Suspend") end },
    }
    for _, way in ipairs(ways) do
        for _, is_nested in ipairs({ false, true }) do
            local n_calls = 0
            t:event("LookupWord", "river", nil, nil, nil, nil, function() n_calls = n_calls + 1 end)
            t:wait(0.4)
            if is_nested then
                look_up_in_card("stream")
                t:check(t:card_word() == "stream" and n_calls == 0, "the look-up goes on")
            end
            way[2]()
            t:wait_for(function() return n_calls > 0 end, 5)
            t:eq(n_calls, 1, way[1] .. (is_nested and ", after another word" or "") .. ": the end is told once")
            t:close_windows()
            plugin:onResume()
        end
    end

    -- The next look-up begins before anybody can know that the other plugin has nothing more to show.
    local UIManager = require("ui/uimanager")
    local Answer = require("ui/widget/infomessage"):extend({ text = "An answer" })
    function Answer:onCloseWidget() end
    package.loaded["assistant_viewer"] = Answer
    ui.dictionary:addToDictButtons({ id = "assistant_dictionary", text = "Assistant", callback = function() end })
    for _, id in ipairs({ "rig", "assistant_dictionary" }) do
        local n_calls = 0
        t:event("LookupWord", "river", nil, nil, nil, nil, function() n_calls = n_calls + 1 end)
        t:wait(0.4)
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

    -- A phrase is not looked up: KOReader shows its own menu for it.
    t:hold(t:word_box("river"))
    t:wait(0.4)
    t:tap_action("ext:rig")
    t:hold_drag(t:word_box("old"), t:word_box("tree"))
    t:check(t:find_text("^Add note$") and ui.highlight.selected_text, "a phrase selected at once has KOReader's menu")
    t:wait(2.5)
    t:check(ui.highlight.selected_text and t:is_marked(t:word_box("apple")), "and stays selected")
end
