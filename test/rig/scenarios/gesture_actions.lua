-- The saved words, the flashcards and the switch for the card can be put on a gesture. The list is in KOReader's search menu,
-- too. All of it works in the file browser as well.
return function(t)
    local Dispatcher = require("dispatcher")
    local words = t:load("words")(t)
    -- What KOReader offers for a gesture, as in its settings: the titles of our actions.
    local function offered()
        local menu, titles = {}, {}
        Dispatcher:addSubMenu({}, menu, { gesture = {} }, "gesture")
        local function visit(items)
            for _, item in ipairs(items) do
                local text = item.text or item.text_func and item.text_func() or ""
                if text:find("Floating", 1, true) or text:find("Flutuante", 1, true) then
                    titles[#titles + 1] = text
                end
                visit(item.sub_item_table or {})
            end
        end
        visit(menu)
        return table.concat(titles, ", ")
    end
    local function gesture(action)
        Dispatcher:execute({ [action] = true })
        t:wait(0.4)
    end

    t:eq(offered(), "Floating Dictionary: saved words, Floating Dictionary: flashcards, Floating Dictionary: on/off", "the actions")

    -- without any words
    gesture("floatingdictionary_flashcards")
    t:check(t:find_text("^No words saved yet$"), "without words, the list says how to save one")
    t:key("Back")
    t:eq(t:n_windows(), 1, "and leads back to the book")

    words.add("river", "apple", "dog")
    gesture("floatingdictionary_words")
    t:check(t:find_text("^Word Review %(3%)$", 1, true), "the list of words")
    t:key("Back")
    t:eq(t:n_windows(), 1, "closes to the book")

    gesture("floatingdictionary_flashcards")
    t:shot("flashcards")
    local first, n = {}, 0
    t:check(words.flashcard():find("1/3$"), "a round with all of them: " .. words.flashcard())
    t:key("Back")
    t:eq(t:n_windows(), 1, "leads back to the book, not to the list")
    for _ = 1, 12 do
        gesture("floatingdictionary_flashcards")
        local word = words.flashcard():match("^%S+")
        n = n + (first[word] and 0 or 1)
        first[word] = true
        t:key("Back")
    end
    t:check(n > 1, "the round begins with another word each time")
    gesture("floatingdictionary_flashcards")
    t:tap_text("^Mark as Mastered$")
    t:wait(0.3)
    t:tap_text("^Words mastered: 1$")
    t:wait(0.3)
    t:check(t:find_text("^Mastered %(1%)$", 1, true) and t:n_windows() == 2, "the mastered words are in the list")
    t:shot("mastered")
    t:key("Back")

    gesture("floatingdictionary_toggle")
    t:check(t:find_text("^Floating Dictionary: off$"), "the card is switched off")
    t:wait_for(function() return t:n_windows() == 1 end)
    t:hold(t:word_box("river"))
    t:wait(0.5)
    t:check(not t:card() and t:n_windows() > 1, "KOReader's own window comes instead")
    t:close_windows()
    t:ui().highlight:clear()
    gesture("floatingdictionary_toggle")
    t:check(t:find_text("^Floating Dictionary: on$"), "and on again")
    t:wait_for(function() return t:n_windows() == 1 end)
    t:hold(t:word_box("river"))
    t:wait(0.5)
    t:check(t:card(), "the card is back")
    t:close_windows()

    -- the search menu
    t:open_menu("Word Review")
    t:shot("menu")
    t:check(t:find_text("^Word Review %(3%)$", 1, true), "the list is in the search menu")
    t:close_windows()

    -- another language
    local menu = t:open_menu("Floating Dictionary", "Appearance", "Language: English")
    t:tap_row(menu, "Português (Brasil)")
    t:wait(0.3)
    t:eq(offered(), "Dicionário Flutuante: palavras salvas, Dicionário Flutuante: cartões, Dicionário Flutuante: ligar ou desligar",
        "the actions have the new language")
    t:set("floatingdictionary_language", "en")

    t:close_book()
    t:check(t:fm() and not t:ui(), "the file browser is open")
    gesture("floatingdictionary_words")
    t:check(t:find_text("^Word Review %(3%)$", 1, true), "the list opens there")
    t:close_windows()
    gesture("floatingdictionary_flashcards")
    t:check(words.flashcard():find("1/2$"), "and so do the flashcards, with the words still to be learnt: " .. words.flashcard())
    t:close_windows()
    t:open_menu("Word Review")
    t:check(t:find_text("^Word Review %(3%)$", 1, true), "its search menu has the list")
end
