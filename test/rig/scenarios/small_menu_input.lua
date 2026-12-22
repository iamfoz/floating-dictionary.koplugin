--@variants card koreader
--@settings { ["floatingdictionary_enabled"] = os.getenv("FD_VARIANT") == "card" }
-- The small menu lies over the card or, while the card is turned off, over KOReader's own dictionary window. The buttons
-- that turn pages still do so in the window behind it, and a tap on the menu that misses its buttons closes nothing.
return function(t)
    local windows = require("ui/widget/dictquicklookup").window_list
    local function dictionary()
        return t:card() and t:card_dictionary() or windows[1] and windows[1].dictionary
    end

    local river = t:word_box("river")
    t:hold(river)
    t:wait_for(function() return t:small_menu() end)
    t:wait(0.2)
    local menu = t:small_menu().card.dimen
    t:tap(menu.x + 2, menu.y + menu.h / 2)
    t:wait(0.4)
    t:eq(t:n_windows(), 3, "a tap on the edge of the menu closes nothing")

    t:key("RPgFwd")
    t:eq(dictionary(), "Rig Español", "page forward goes to the next entry")
    t:key("RPgBack")
    t:eq(dictionary(), "Rig English", "and page back to the one before")
    t:check(t:small_menu() and t:n_windows() == 3, "while the menu stays open")

    if t.variant == "koreader" then
        t:key("Back", "Shift")
        t:wait(1)
        t:check(t:n_windows() == 1 and not t:is_marked(river), "keys that close the window close the menu as well")
    else
        t:key("Back")
        t:wait(0.5)
        t:check(t:n_windows() == 1 and not t:is_marked(river), "Back closes the card and the menu, and leads back to the book")
    end
end
