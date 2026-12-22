-- The list of the saved words and the flashcards on a reader with keys and no touch screen.
return function(t)
    local words = t:load("words")(t)
    words.add("river", "apple", "stream", "dog")
    local Device = require("device")
    Device.isTouchDevice = function() return false end
    Device.hasDPad = function() return true end
    require("ui/widget/focusmanager").FOCUS_ONLY_ON_NT = 0 -- as on such a reader
    local function focus()
        local window = t:top()
        local item = window.getFocusItem and window:getFocusItem()
        return item and item.frame.invert and t:plain(item.text) or "nothing"
    end
    local function press(...)
        for _, key in ipairs({ ... }) do
            t:key(key)
        end
        t:wait(0.2)
        return focus()
    end

    words.show()
    t:shot("list")
    t:eq(focus(), "apple", "the first word is marked")
    t:eq(press("Right"), "dog", "the keys go to the next one")
    t:eq(press("Down", "Down"), "Flashcards", "and down to the button")
    t:eq(press("Up", "Up"), "apple", "and up again")
    t:eq(press("Press"), "See Definition", "a word is opened with its card")
    t:eq(words.flashcard(), "apple 1/4", "which is the right one")
    press("Press")
    t:eq(words.flashcard(), "apple 1/4 1/1", "the card can be turned")
    t:shot("definition")
    t:eq(press("Down", "Press"), "↩ Move to Review", "a word can be marked as learnt")
    t:eq(press("Back"), "dog", "back in the list, the next word is marked")
    t:event("Hold") -- "Shift" or the menu key together with "Press"
    t:check(t:find_text("^1 word%(s%) selected$", 1, true), "words can be selected")
    t:eq(press("Down"), "Delete selected", "and deleted")
    press("Press")
    t:check(t:find_text("^Delete 1 selected word"), "after a question")
    press("Back", "Back")
    t:eq(t:n_windows(), 2, "the back key does one thing at a time")
    t:eq(press("Press"), "See Definition", "a round")
    t:eq(press("Down", "Right", "Press"), "Got it", "has its answers")
    t:eq(words.flashcard(), "river 2/3", "that lead to the next word")
end
