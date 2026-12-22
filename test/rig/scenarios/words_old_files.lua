--@runs 3
--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_save_destination"] = "word_review" }
--@expect cannot read .*(broken|planted)
-- The words saved with version 6.2.4 or older are all taken over, once. The old files stay as they are, and when an older
-- version has been used again, only what is new in them is added.
return function(t)
    local words = t:load("words")(t)
    local lfs = require("libs/libkoreader-lfs")
    local open_book = words.BOOKS .. "rig.epub"
    local old_file = words.BOOKS .. "rig.sdr/wordreview_history.lua"

    if t.run == 1 then
        words.old_file(open_book, {
            { "river", "The river ran.", count = 2 },
            { "éxito", "Fue un éxito.", mastered = true }, -- the list of the old version has both, too
            { "Éxito", "¡Éxito!" },
            { "apple", "The old apple tree." },
        })
        words.old_file(words.old_book("beside.html", "Beside"), { { "beside", "It lay beside it." } })
        words.old_file(words.old_book("central.html", "Central", "dir"), { { "central", "A central place." } }, "dir")
        words.old_file(words.old_book("hashed.html", "Hashed", "hash"), { { "hashed", "Hashed browns." } }, "hash")
        words.old_file(words.BOOKS .. "gone.html", { { "forgotten", "A forgotten book." } })
        local damaged = words.old_book("damaged.html", "Damaged")
        words.write(require("docsettings"):getSidecarDir(damaged) .. "/metadata.html.lua", "") -- as after a crash
        words.old_file(damaged, { { "damaged", "A damaged book." } })
        words.write(words.BOOKS .. "broken.sdr/wordreview_history.lua", "return { words = {")
        -- metadata folders travel with books: what is in them is read, never run
        words.write(words.BOOKS .. "planted.sdr/wordreview_history.lua",
            ("os.remove(%q) return { words = {} }"):format(open_book))
        local before = words.read(old_file)

        words.open_list()
        t:shot("all")
        for _, word in ipairs({ "river", "apple", "beside", "central", "hashed", "forgotten", "damaged" }) do
            t:check(t:find_text("^" .. word .. "$", 1, true), word .. " is listed")
        end
        t:check(words.exists(open_book), "nothing in an old file is executed")
        t:tap_text("^central$")
        t:wait(0.3)
        t:check(t:find_text("Central %(A%. Writer%)"), "a word comes with the title and the author of its book")
        t:close_windows()

        -- KOReader's "Book information", where the reader corrects a title
        local DocSettings = require("docsettings")
        local custom = DocSettings.openSettingsFile()
        custom:saveSetting("custom_props", { title = "Great Expectations" })
        custom:saveSetting("doc_props", { title = "Central", authors = "A. Writer" })
        custom:flushCustomMetadata(words.BOOKS .. "central.html")
        words.open_list()
        t:tap_text("^central$")
        t:wait(0.3)
        t:check(t:find_text("Great Expectations %(A%. Writer%)"), "and with a title that was corrected later")
        t:close_windows()

        t:eq(t:saved_words().river.count, 2, "how often a word was saved is known")
        local small, capital = t:saved_words()["éxito"] or {}, t:saved_words()["Éxito"] or {}
        t:check(small.mastered and small.context == "Fue un éxito." and capital.word and not capital.mastered,
            "a word with a capital is a word of its own")

        words.open_list("^This Book")
        t:tap_text("^apple$")
        t:wait(0.3)
        t:tap_text("^Delete$")
        t:wait(0.3)
        t:tap_text("^Delete$")
        t:wait(0.5)
        t:close_windows()
        t:check(words.read(old_file) == before, "the old file is as it was")
    elseif t.run == 2 then
        t:eq(words.listed("^All", "river", "apple", "beside"), "river+ apple- beside+", "a deleted word does not come back")
        -- an older version again: it adds a word to its own file
        words.old_file(open_book, { { "river", "The river ran." }, { "apple", "The old apple tree." } })
        local content = words.read(old_file)
        words.write(old_file, (content:gsub("words%W+=%W+{", "%0 stream = { word = \"stream\", count = 1, last_ts = "
            .. os.time() + 60 .. " },", 1)))
        lfs.touch(old_file, os.time() + 60)
        t:eq(words.listed("^This Book", "river", "apple", "stream"), "river+ apple- stream+", "only the new word is added")
    else
        t:eq(words.listed("^This Book", "river", "apple", "stream"), "river+ apple- stream+", "and all is kept")
        words.open_list()
        t:tap_text("^≡$")
        t:wait(0.3)
        t:tap_text("Delete all saved words")
        t:wait(0.3)
        t:tap_text("^Delete$")
        t:wait(0.5)
        t:close_windows()
        t:check(not words.exists(old_file), "deleting all words deletes the old files")
        -- a file that had not been found: its book was not in the history
        words.old_file(open_book, { { "late", "A late find." } })
        t:eq(words.listed("^All", "river", "beside", "central", "hashed", "late"),
            "river- beside- central- hashed- late-", "nothing is left, and nothing comes back")
        for _, copy in ipairs({ "", ".old" }) do
            t:check(not words.read(words.FILE .. copy):find("rig.epub", 1, true), "not even the name of a book: words.lua" .. copy)
        end
    end
end
