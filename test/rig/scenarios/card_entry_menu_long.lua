--@size 600x800
--@variants classic kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- More entries than the screen has room for: the menu can be scrolled.
return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local results = {}
    for i = 1, 24 do
        results[i] = { dict = "Dictionary number " .. i, word = i % 2 == 0 and "River" or "river", definition = "definition " .. i, is_html = false }
    end
    local dictionary = t:ui().dictionary
    dictionary:showDict("river", results, { t:word_box("river") })
    t:wait(0.4)
    t:tap(t:card().heading.dimen)
    t:wait(0.4)
    t:shot("top")
    local menu = t:top()
    local box = menu.movable.dimen
    t:check(box.x >= 0 and box.y >= 0 and box.x + box.w <= 600 and box.y + box.h <= 800, "the menu is on the screen: " .. tostring(box))
    t:check(t:find_text("^1%. ", 1, true), "it begins with the first entry")
    t:swipe(300, 600, 300, 150)
    t:wait(0.4)
    t:swipe(300, 600, 300, 150)
    t:wait(0.4)
    t:shot("bottom")
    local row = t:find_text("^24%. ", 1, true)
    t:tap(row.box)
    t:wait(0.4)
    t:eq(t:card_text(), "definition 24", "and the last entry can be reached")
    t:close_card()
end
