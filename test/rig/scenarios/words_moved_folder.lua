--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
-- A folder of books is renamed, or copied to the device again: the words that versions up to 6.2.4 left beside the books
-- turn up in a new place. They are the same words, not new ones.
return function(t)
    local words = t:load("words")(t)
    local ReaderUI = require("apps/reader/readerui")
    local function open(path)
        t:close_book()
        ReaderUI:showReader(path)
        t:wait_for(function() return t:ui() end)
        t:wait(1)
    end
    local shelf = words.BOOKS .. "shelf/"
    words.old_file(words.old_book("shelf/a.html", "Shelf"), {
        { "stays", "It stays.", count = 3 }, { "deleted", "It is deleted." }, { "learnt", "It is learnt." },
    })
    open(shelf .. "a.html")
    words.open_list("^This Book")
    t:tap_text("^deleted$")
    t:wait(0.3)
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:tap_text("^Delete$")
    t:wait(0.5)
    t:tap_text("^learnt$")
    t:wait(0.3)
    t:tap_text("^Mark as Mastered$")
    t:wait(0.3)
    t:close_windows()
    local function state()
        local list = {}
        for _, word in ipairs({ "stays", "deleted", "learnt" }) do
            local entry = t:saved_words()[word]
            list[#list + 1] = entry and word .. " " .. entry.count .. (entry.mastered and " mastered" or "") or "-"
        end
        return table.concat(list, ", ")
    end
    t:eq(state(), "stays 3, -, learnt 1 mastered", "one word is deleted, another one learnt")

    t:close_book()
    os.rename(words.BOOKS .. "shelf", words.BOOKS .. "attic")
    ReaderUI:showReader(words.BOOKS .. "attic/a.html")
    t:wait_for(function() return t:ui() end)
    t:wait(1)
    t:eq(words.listed("^This Book", "stays", "deleted"), "stays+ deleted-", "after renaming the folder, the list is the same")
    t:eq(state(), "stays 3, -, learnt 1 mastered", "and so are the words")
end
