--@settings { ["default_highlight_action"] = "dictionary", ["floatingdictionary_save_destination"] = "word_review" }
-- A tap cancels a look-up that takes long, and KOReader then gives no answer. If that was a word in the definition, the next
-- word in the book has nothing to do with it: it gets its small menu, and can be highlighted and saved with its sentence.
return function(t)
    local ui = t:ui()
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    require("ui/translator").showTranslation = function() end
    local function look_up(word)
        t:hold(t:word_box(word))
        t:wait_for(function() return t:card() end)
        t:wait(0.4)
    end

    for _, case in ipairs({ { "light", "vocabulary" }, { "apples", "highlight" } }) do
        local word, action = case[1], case[2]
        look_up("rivers")
        ui.dictionary.startSdcv = function(dictionary)
            dictionary:dismissLookupInfo() -- the tap closes "Looking up"
            return { lookup_cancelled = true }
        end
        t:hold(t:card_word_box("stream"))
        t:wait(0.4)
        ui.dictionary.startSdcv = nil -- the one of its class again
        t:check(t:card() and t:card_word() ~= "stream", "the look-up in the definition is cancelled")
        t:tap_action("translate")
        t:wait(0.4)
        t:check(not t:card(), "the card is closed by one of its buttons")

        look_up(word)
        t:check(t:small_menu(), word .. " has its small menu")
        t:tap_action(action)
        t:wait(0.4)
        t:close_windows()
        ui.highlight:clear()
    end
    local entry = t:saved_words().light
    t:check(entry and entry.context, "the word is saved with its sentence")
    t:eq(ui.annotation.annotations[1] and ui.annotation.annotations[1].text, "apples", "the word is highlighted")
end
