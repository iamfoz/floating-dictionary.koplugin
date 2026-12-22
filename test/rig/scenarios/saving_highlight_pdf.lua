--@book rig.pdf
--@runs 2
--@variants word_review vocab_builder
--@settings { ["floatingdictionary_save_destination"] = os.getenv("FD_VARIANT") }
-- A word that is looked up from the menu of a highlight is saved with its sentence, too, in a PDF that has just been opened.
return function(t)
    local ui = t:ui()
    if t.run == 1 then
        t:hold(t:word_box("river"))
        t:wait(0.6)
        t:tap_action("highlight")
        t:wait(0.6)
        t:eq(#ui.annotation.annotations, 1, "the word is highlighted")
        t:close_book()
        return
    end
    -- t:word_box() would make KOReader read the text of the page.
    local item = ui.annotation.annotations[1]
    t:tap(ui.view:pageToScreenTransform(1, item.pboxes[1]))
    t:wait(0.5)
    t:tap_text("^…$")
    t:wait(0.5)
    t:tap_text("^Dictionary$")
    t:wait(0.8)
    t:eq(t:card_word(), "river", "the card is about the highlighted word")
    t:tap_action("vocabulary")
    t:wait(0.5)
    if t.variant == "word_review" then
        local entry = t:saved_words().river
        t:eq(entry and entry.context, "The river ran past the old mill, and a small stream joined the river near the bridge.", "the sentence")
        return
    end
    local database = require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir() .. "/vocabulary_builder.sqlite3")
    local rows = database:exec("SELECT next_context FROM vocabulary WHERE word = 'river'")
    database:close()
    t:check(rows and tostring(rows[1][1]):find("^%s*ran past the old mill"), "its sentence: " .. tostring(rows and rows[1][1]))
end
