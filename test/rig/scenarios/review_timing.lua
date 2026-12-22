--@settings { ["floatingdictionary_wordreview_on_open"] = true, ["floatingdictionary_wordreview_on_resume"] = true, ["floatingdictionary_wordreview_source_mode"] = "random" }
-- The review card only comes up over an undisturbed page, or over the file browser, and nothing of ours outlives the book or
-- a sleep.
return function(t)
    local UIManager = require("ui/uimanager")
    local InfoMessage = require("ui/widget/infomessage")
    local plugin = t:plugin()
    local function reviews()
        return plugin.review_card and 1 or 0
    end
    t:eq(reviews(), 1, "a review card on opening the book")
    t:shot("open")
    local river = t:word_box("river")

    t:broadcast("Suspend")
    t:eq(t:n_windows(), 1, "gone when the device sleeps")
    t:broadcast("Resume")
    t:wait(1.2)
    t:eq(reviews(), 1, "a review card on waking")

    t:broadcast("Suspend")
    t:broadcast("Resume")
    t:hold(river, 1.6)
    t:wait(0.6)
    t:eq(reviews(), 0, "none while a word is being selected")
    t:eq(t:card_word(), "river", "and that word is looked up")
    t:check(t:is_marked(river), "and marked")

    -- KOReader set to leave the sleep screen up until it is tapped
    t:broadcast("Suspend")
    t:check(not t:card() and not t:small_menu(), "card and small menu are gone when the device sleeps")
    local sleep_screen = InfoMessage:new{ text = "zzz" }
    UIManager:show(sleep_screen)
    t:broadcast("Resume")
    t:wait(1.2)
    t:eq(reviews(), 0, "none over the sleep screen")
    UIManager:close(sleep_screen)
    t:broadcast("OutOfScreenSaver")
    t:wait(1.2)
    t:eq(reviews(), 1, "but once it is gone")

    t:tap(536, 1380)
    t:eq(t:n_windows(), 1, "a tap outside closes it")
    t:hold(river)
    t:wait(0.6)
    t:eq(t:n_windows(), 3, "book, card and small menu")
    t:ui():onHome()
    t:wait(1.5)
    t:check(t:fm() ~= nil, "back in the file browser")
    t:eq(t:n_windows(), 1, "nothing of ours is left over it")
    t:shot("browser")

    plugin = t:plugin()
    for source, n in pairs({ random = 1, both = 1, saved = 0 }) do
        t:set("floatingdictionary_wordreview_source_mode", source)
        t:broadcast("Suspend")
        t:broadcast("Resume")
        t:wait(1.4)
        t:eq(reviews(), n, "on waking there, with the source " .. source)
        t:close_windows()
    end
end
