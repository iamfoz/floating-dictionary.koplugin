--@book rig.pdf
--@runs 2
--@variants word_review vocab_builder
--@settings { ["floatingdictionary_save_destination"] = os.getenv("FD_VARIANT") }
-- "Save for review" in the menu of a highlight saves its sentence, too, in a PDF that has just been opened.
return function(t)
    local ui = t:ui()
    if t.run == 1 then
        local last = t:word_box("mill")
        t:hold_drag(t:word_box("old"), { x = last.x + last.w - 3, y = last.y + last.h / 2 })
        t:wait(0.4)
        t:tap_text("^Highlight$")
        t:wait(0.4)
        t:close_book()
        return
    end
    -- t:word_box() would make KOReader read the text of the page.
    local item = ui.annotation.annotations[1]
    t:tap(ui.view:pageToScreenTransform(1, item.pboxes[1]))
    t:wait(0.5)
    t:tap_text("^…$")
    t:wait(0.5)
    t:tap_text("^Save for review$")
    t:wait(0.5)
    if t.variant == "word_review" then
        local entry = t:saved_words()["old mill"]
        t:eq(entry and entry.context, "The river ran past the old mill, and a small stream joined the river near the bridge.", "the sentence")
        return
    end
    local database = require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir() .. "/vocabulary_builder.sqlite3")
    local rows = database:exec("SELECT prev_context FROM vocabulary WHERE word = 'old mill'")
    database:close()
    t:check(rows and tostring(rows[1][1]):find("The river ran past the%s*$"), "its sentence: " .. tostring(rows and rows[1][1]))
end
