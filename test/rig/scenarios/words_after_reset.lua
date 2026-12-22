--@variants doc dir hash
--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
-- When a book is reset, KOReader deletes what it knows about it, but not the words that a version up to 6.2.4 has kept in
-- its folder. They are still the words of that book, wherever that folder is.
return function(t)
    local words = t:load("words")(t)
    local books = {}
    for name, word in pairs({ known = "river", forgotten = "apple" }) do
        books[name] = words.write(words.BOOKS .. name .. ".html",
            "<html><head><title>The " .. name .. " book</title></head><body><p>The " .. word .. ".</p></body></html>")
        words.old_file(books[name], { { word, "The " .. word .. "." } }, t.variant)
    end
    require("readhistory"):addItem(books.known, os.time() - 1000)

    t:eq(words.listed("^All", "river", "apple"), "river+ apple+", "the words are taken over before their books are opened")
    words.open_list("^All")
    t:tap_text("^river$")
    t:wait(0.3)
    t:shot("card")
    t:check(not t:find_text("%x%x%x%x%x%x%x%x%x%x"), "a checksum is not shown as the title of the book")
    t:close_windows()
    for name, word in pairs({ known = "river", forgotten = "apple" }) do
        t:ui():switchDocument(books[name])
        t:wait(1)
        t:eq(words.listed("^This Book", word), word .. "+", "and belong to their book: " .. name)
        words.open_list("^All")
        t:tap_text("^" .. word .. "$")
        t:wait(0.3)
        t:check(t:find_text("The " .. name .. " book", 1, true), "whose title is known from then on")
        t:close_windows()
    end
    t:eq(words.listed("^This Book", "river", "apple"):gsub("[^+]", ""), "+", "each word belongs to one of them only")
end
