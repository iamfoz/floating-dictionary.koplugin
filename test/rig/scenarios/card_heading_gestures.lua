--@size 1072x1448 1448x1072
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- The heading of the card takes the gestures of the definition below it: a long-press looks up the word under the finger, a
-- swipe up or down turns the page, and so does a tap, unless it opens the menu of the entry.
local Geom = require("ui/geometry")
local Screen = require("device").screen

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local W, H = Screen:getWidth(), Screen:getHeight()

    t:hold(t:word_box("ran"))
    t:wait(0.6)
    t:eq(t:card_word() .. " " .. tostring(t:card_counter()), "run nil", "one dictionary answers \"ran\" with \"run\"")
    t:hold(t:card().headword.dimen)
    t:wait(0.6)
    t:eq(t:card_word() .. " " .. tostring(t:card_counter()), "run 1/3", "a long-press on that word asks all of them for it")
    t:eq(#t:plugin().cascade_history, 2, "as the next step")
    t:close_windows()

    -- the part of a headword that the finger takes: from and to as parts of its width and height
    for _, case in ipairs({
        { "old apple tree", { 0.45, 0.5 }, nil, "apple" },
        { "old apple tree", { 0.95, 0.5 }, nil, "tree" },
        { "old apple tree", { 0.1, 0.5 }, { 0.95, 0.5 }, "old apple tree" },
        { "شجرة التفاح", { 0.9, 0.5 }, nil, "شجرة" },
        { ("the river ran past the old apple tree and "):rep(3) .. "stopped", { 0.02, 0.1 }, nil, "the" },
    }) do
        t:show_entry("<p>the definition</p>", { word = case[1] })
        t:wait(0.5) -- KOReader leaves out what is touched right after a look-up
        local asked
        t:card().lookup_word_callback = function(text) asked = text end
        local box = t:card().headword.dimen
        local function at(place)
            return Geom:new({ x = box.x + box.w * place[1], y = box.y + box.h * place[2], w = 0, h = 0 })
        end
        if case[3] then
            t:hold_drag(at(case[2]), at(case[3]))
        else
            t:hold(at(case[2]))
        end
        t:eq(asked, case[4], "\"" .. case[4] .. "\" of \"" .. case[1] .. "\"")
        t:close_card()
    end

    -- turning the pages, below the word and above it
    local long = "<p>" .. ("one of many words in a long definition, "):rep(150) .. "</p>"
    for name, y in pairs({ below = H * 0.1, above = H * 0.9 }) do
        t:show_entry(long, { boxes = { Geom:new({ x = 100, y = y, w = 100, h = 30 }) } })
        t:wait(0.5)
        t:shot(name)
        t:eq(t:card().anchor_top, name == "above", "the card stands " .. name .. " the word")
        local function page()
            return t:card() and t:card().htmlwidget.htmlbox_widget.page_number or "closed"
        end
        local places = { heading = t:card().headword.dimen, ["name of the dictionary"] = t:card().last_text.dimen }
        for what, box in pairs(places) do
            local middle = box.y + box.h / 2
            t:swipe(W / 2, middle, W / 2, middle - 150)
            t:eq(page(), 2, name .. ": a swipe up on the " .. what .. " goes to the next page")
            t:swipe(W / 2, middle, W / 2, middle + 150)
            t:eq(page(), 1, name .. ": and a swipe down back")
        end
        if t:card() and not t:card().heading_callback then
            local middle = places.heading.y + places.heading.h / 2
            t:tap(W * 0.8, middle)
            t:eq(page(), 2, name .. ": a tap on its right side goes to the next page")
            t:tap(W * 0.2, middle)
            t:eq(page(), 1, name .. ": and one on its left side back")
        end
        t:close_windows()
    end
end
