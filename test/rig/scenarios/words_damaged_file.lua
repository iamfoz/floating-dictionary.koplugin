--@runs 2
--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
--@expect cannot read .*floatingdictionary_words
-- The file with the saved words is always kept twice: if one copy cannot be read, the other takes over.
return function(t)
    local words = t:load("words")(t)
    if t.run == 1 then
        words.save("river")
        t:close_windows()
        words.save("apple")
        t:close_windows()
        words.save("stream")
        t:close_windows()
        words.write(words.FILE, words.read(words.FILE):sub(1, 200)) -- cut off
        return
    end
    t:eq(words.listed("^This Book", "river", "apple"), "river+ apple+", "the words of the second copy are listed")
    t:check(words.exists(words.FILE .. ".corrupt"), "the damaged file is kept")
    words.save("stream")
    t:close_windows()
    t:check(t:saved_words().river and t:saved_words().stream, "and the next word is saved with the others")
    t:check(words.exists(words.FILE .. ".old"), "the second copy is still there")
end
