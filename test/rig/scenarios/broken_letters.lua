-- Bytes that are not UTF-8, as old dictionaries and old sentences have them. KOReader's library for lower case crashes on them.
return function(t)
    local words = t:load("words")(t)

    t:write_dictionary("latin", "bookname=Rig Latin", { { "caf\233", "A headword in Latin-1." } })
    t:reload_dictionaries()
    t:hold(t:word_box("café"))
    t:wait_for(function() return t:card() end)
    t:check(t:card() ~= nil, "a word can be looked up although a dictionary has such a headword")
    t:close_windows()
    t:check(not words.exists(words.FILE), "a look-up does not start the search for the words of older versions")

    -- Versions up to 6.2.4 cut a sentence after 300 bytes, also in the middle of a letter.
    words.old_file(words.old_book("other.html", "Another Book"), {
        { "река", "Большая река течёт зде\209…" },
        { "caf\195", "A damaged word." },
    })
    words.show()
    t:tap_text("^All")
    t:wait(0.3)
    t:check(t:find_text("^caf", 1, true) and t:find_text("^река$", 1, true), "the list shows such words")
    t:tap_text("^Flashcards$")
    t:wait(0.3)
    local is_shown = false
    for _ = 1, 2 do
        is_shown = is_shown or t:find_text("^Большая река течёт зде…$", 1, true) ~= nil
        words.swipe("left")
        t:wait(0.3)
    end
    t:check(is_shown, "a flashcard shows the sentence without the rest of a letter")
end
