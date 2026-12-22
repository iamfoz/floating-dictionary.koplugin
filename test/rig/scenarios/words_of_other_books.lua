-- A dictionary may be switched off for the open book, because it is in another language. The flashcards still find in it the
-- words that were saved in other books.
return function(t)
    local words = t:load("words")(t)
    local function has_definition(word, text)
        t:tap_text("^" .. word .. "$")
        t:wait(0.3)
        t:tap_text("^See Definition$")
        t:wait(0.5)
        t:shot(word)
        local entry = t:top().entries[1]
        t:key("Back")
        t:wait(0.3)
        return entry ~= nil and entry.definition:find(text, 1, true) ~= nil
    end

    words.old_file(words.old_book("spanish.html", "Spanish"), { { "niño", "El niño corre." } })
    words.add("éxito")
    local dictionary = t:ui().dictionary
    dictionary.doc_disabled_dicts = { ["Rig Español"] = true } -- as "Dictionaries for this book" does
    dictionary:updateSdcvDictNamesOptions()
    words.open_list("^All")
    t:check(has_definition("niño", "Que está en la niñez"), "a word of the Spanish book has its definition")
    t:check(not has_definition("éxito", "Resultado feliz"), "one of this book does not: the reader has switched the dictionary off for it")
    t:close_windows()
end
