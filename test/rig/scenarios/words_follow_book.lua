--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
-- The words of a book stay with it when it is renamed, are listed when KOReader has forgotten the book, and outlive it.
return function(t)
    local words = t:load("words")(t)
    local DocSettings = require("docsettings")
    words.save("river")
    t:close_windows()
    t:close_book()

    t:fm():renameFile(words.BOOKS .. "rig.epub", "A better name.epub", true)
    t:wait(0.3)
    local file = words.BOOKS .. "A better name.epub"
    t:check(words.exists(file), "the book is renamed")
    require("apps/reader/readerui"):showReader(file)
    t:wait_for(function() return t:ui() end)
    t:wait(1)
    t:eq(words.listed("^This Book", "river"), "river+", "after renaming the book, the word is still one of this book")
    words.save("river")
    t:eq(t:saved_words().river.count, 2, "and it is not saved as another one")
    t:close_windows()
    t:close_book()

    require("readhistory"):removeItemByPath(file)
    t:eq(words.listed("^All", "river"), "river+", "without the book in the history, the word is listed")
    t:fm():deleteFile(file, true)
    t:wait(0.3)
    t:check(not words.exists(file), "the book is deleted")
    t:check(not words.exists(DocSettings:getSidecarDir(file, "doc")), "and has left no folder behind")
    words.open_list()
    t:tap_text("^river$")
    t:wait(0.3)
    t:check(t:find_text("Rig Book"), "the word is still there, with the title of the book")
end
