--@settings { ["floatingdictionary_save_destination"] = "word_review" }
-- Somebody else writes the file with the words while KOReader is open: a second KOReader, or a program that keeps the
-- settings of two devices alike. Those words are not thrown away with the next word that is saved here.
return function(t)
    local words = t:load("words")(t)
    words.save("river")
    t:close_windows()
    local data = dofile(words.FILE)
    for i, word in ipairs({ "apple", "stream" }) do
        data.books[1].words[word] = { word = word, count = 1, last_ts = os.time() + i, context = "Another " .. word .. "." }
    end
    words.write(words.FILE, "return " .. require("dump")(data) .. "\n")
    words.save("dog")
    t:close_windows()
    t:eq(words.listed("^This Book", "river", "apple", "stream", "dog"), "river+ apple+ stream+ dog+", "all words are listed")
    local saved = t:saved_words()
    t:check(saved.river and saved.dog and saved.apple and saved.stream, "and in the file")

    -- Two records that turn out to be the same book: both keep their words.
    data = dofile(words.FILE)
    table.insert(data.books, { file = data.books[1].file, words = { table = { word = "table", count = 1, last_ts = 1 } } })
    words.write(words.FILE, "return " .. require("dump")(data) .. "\n")
    words.save("ran")
    t:close_windows()
    t:eq(words.listed("^This Book", "river", "apple", "table"), "river+ apple+ table+", "the words of both are listed")

    -- What cannot be read is no reason to forget the words.
    words.write(words.FILE, "return {")
    words.save("light")
    t:close_windows()
    saved = t:saved_words()
    t:check(saved.light and saved.dog and saved.apple, "a file that is cut off does no harm")

    -- The file of a book is replaced, and KOReader's "Reset" makes it forget the old one: the book gets another checksum.
    local function replace(title, ...)
        local path = words.BOOKS .. "replaced.html"
        if words.exists(path) then
            t:close_book()
            require("docsettings"):open(path):purge()
        end
        words.write(path, "<html><head><title>" .. title .. "</title></head><body><p>" .. table.concat({ ... }, "</p><p>") .. "</p></body></html>")
        if t:ui() then
            t:ui():switchDocument(path)
        else
            require("apps/reader/readerui"):showReader(path)
        end
        t:wait_for(function() return t:ui() end)
        t:wait(1)
        return t:ui().doc_settings:readSetting("partial_md5_checksum")
    end
    local checksum = replace("One Book", "The river and the apple.")
    words.save("river")
    t:close_windows()
    t:check(replace("One Book", "The river and the apple.", "And more.") ~= checksum, "a new edition has another checksum")
    t:eq(words.listed("^This Book", "river", "dog"), "river+ dog-", "but it is the same book, with the same words")
    data = dofile(words.FILE)
    words.write(words.FILE, "return " .. require("dump")(data) .. "\n") -- somebody else writes the file again
    words.save("apple")
    t:close_windows()
    t:eq(words.listed("^This Book", "river", "apple"), "river+ apple+", "from now on")
    replace("Another Book", "The river and the apple.")
    t:eq(words.listed("^This Book", "river", "apple"), "river- apple-", "another book in the same place has words of its own")
end
