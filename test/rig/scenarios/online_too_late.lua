-- "Wikipedia" and "Translate" wait until the device is online, which can take half a minute. If the reader has closed the
-- card by then, nothing happens any more, least of all to the next look-up.
--@variants card small_menu
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "translate", "wikipedia" } }
return function(t)
    local connected, translated = nil, {}
    require("ui/network/manager").runWhenOnline = function(_, callback) connected = callback end
    require("ui/translator").showTranslation = function(_, text) table.insert(translated, text) end
    local function look_up(word)
        t:hold(t:word_box(word))
        t:wait_for(function() return t:card() end)
        t:wait(0.4)
    end
    local function translate()
        connected = nil
        if t.variant == "card" then
            t:tap_action("translate")
        else
            t:tap_text("^Translate$", 1) -- of the small menu, which is drawn last
        end
        t:wait(0.3)
        t:check(connected, "the translation waits for the connection")
    end

    look_up("river")
    translate()
    t:check(t:card(), "the card is still open")
    t:key("Back")
    t:wait(0.4)
    t:check(not t:card(), "the reader closes it")
    look_up("apple")
    connected()
    t:wait(0.4)
    t:eq(t:card() and t:card_word(), "apple", "the next card stays open when the device is online")
    t:check(t:small_menu(), "and so does its small menu")
    t:eq(#translated, 0, "and nothing is translated")

    translate()
    connected()
    t:wait(0.4)
    t:eq(table.concat(translated, ", "), "apple", "with the card open, the translation comes")
end
