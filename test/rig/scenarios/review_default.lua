--@runs 2
--@settings { ["floatingdictionary_wordreview_on_open"] = true, ["floatingdictionary_wordreview_on_resume"] = true }
-- When the review card comes, with the settings as they are after installing the plugin, and when it does not.
return function(t)
    local function draw()
        return tostring(math.random())
    end
    local function review()
        return t:plugin().review_card ~= nil
    end

    if t.run == 1 then
        t:set("rig_first_number", draw())
        t:check(not review(), "nothing was saved, so there is nothing to review")
        t:load("words")(t).save("river")
        t:close_windows()
        return
    end
    t:check(draw() ~= t:get("rig_first_number"), "KOReader starts with other random numbers every time")
    t:check(review(), "a saved word comes when the book is opened")
    t:close_windows()

    -- KOReader loads the book again by itself, after a change of the font size for example.
    local before = t:ui()
    before:reloadDocument(nil, true)
    t:wait_for(function() return t:ui() and t:ui() ~= before and t:ui().document end)
    t:wait(1)
    t:check(t:ui() ~= before and not review(), "but not when KOReader reloads it")
    t:broadcast("Suspend")
    t:broadcast("Resume")
    t:wait(1.2)
    t:check(review(), "and again when the device wakes up")
    t:close_windows()

    t:set("floatingdictionary_enabled", false)
    t:broadcast("Suspend")
    t:broadcast("Resume")
    t:wait(1.2)
    t:check(review(), "also while the card for look-ups is switched off: this one has switches of its own")
    t:close_windows()
    t:set("floatingdictionary_enabled", true)

    local reader = t:ui()
    reader:switchDocument(t.out .. "/home/books/second.epub")
    t:wait_for(function() return t:ui() and t:ui() ~= reader and t:ui().document end)
    t:wait(1)
    t:check(not review(), "nothing was saved in the next book")
    local second = t:ui()
    second:switchDocument(t.out .. "/home/books/rig.epub")
    t:wait_for(function() return t:ui() and t:ui() ~= second and t:ui().document end)
    t:wait(1)
    t:check(review(), "but the word is there when the reader comes back to the first one")
end
