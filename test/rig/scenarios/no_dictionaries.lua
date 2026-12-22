--@dicts none
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- Without any dictionary, the card passes on what KOReader says about it.
return function(t)
    t:hold(t:word_box("river"))
    t:wait(1.2)
    t:shot("card")
    t:check(t:card(), "a card opens")
    local text = t:card_text()
    t:check(text:lower():find("no enabled dictionaries", 1, true) or text:lower():find("no dictionaries", 1, true),
        "it says that there are no dictionaries (it says: " .. text .. ")")
end
