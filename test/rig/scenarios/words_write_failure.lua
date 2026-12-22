--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
--@expect could not save the words
-- With the disk full, the reader is told, and nothing is shown as saved that would be gone after a restart.
return function(t)
    local words = t:load("words")(t)
    words.save("river")
    t:close_windows()

    local empty_disk = words.fill_disk()
    words.save("apple")
    t:check(t:find_text("Could not save word for review"), "saving a word: a message says that it failed")
    t:check(not t:find_text("^Saved ✓$"), "and the button does not say that it worked")
    t:close_windows()
    t:eq(words.listed("^This Book", "river", "apple"), "river+ apple-", "the list shows what is on the disk")

    words.open_list("^This Book")
    t:tap_text("^river$")
    t:wait(0.3)
    t:tap_text("^Mark as Mastered$")
    t:wait(0.3)
    t:shot("mastered")
    t:check(t:find_text("The change could not be saved"), "marking a word: a message says that it failed")
    t:check(t:find_text("^Mark as Mastered$"), "the word is not marked")
    t:wait(2.5)
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:check(t:find_text("The change could not be saved"), "deleting a word: a message says that it failed")
    t:close_windows()

    empty_disk()
    t:eq(words.listed("^This Book", "river"), "river+", "the word is still there")
    words.save("apple")
    t:close_windows()
    t:eq(words.listed("^This Book", "river", "apple"), "river+ apple+", "and with space on the disk, all is well again")

    -- Two places to save in, and one of them works
    G_reader_settings:saveSetting("floatingdictionary_save_destination", "both")
    empty_disk = words.fill_disk()
    words.save("stream")
    t:check(t:find_text("to Vocabulary Builder%. Word Review could not save it"), "a half failure is told, too")
    empty_disk()
end
