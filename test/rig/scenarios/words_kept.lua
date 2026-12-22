--@variants doc dir hash
--@runs 2
--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
-- A saved word is kept wherever KOReader keeps its metadata, also in a book that has never been closed before, and also
-- when that place is changed.
return function(t)
    local words = t:load("words")(t)
    if t.run == 1 then
        G_reader_settings:saveSetting("document_metadata_folder", t.variant)
        words.save("river")
        t:check(t:find_text("Added \"river\" to Word Review"), "the message says that the word was added")
        t:close_windows()
        G_reader_settings:saveSetting("document_metadata_folder", t.variant == "doc" and "hash" or "doc")
        words.save("apple")
        t:close_windows()
    end
    t:eq(words.listed("^This Book", "river", "apple"), "river+ apple+", "both words are listed")
end
