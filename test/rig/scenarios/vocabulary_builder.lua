-- "Save for review" also stores the word in KOReader's own Vocabulary Builder, with the sentence it was selected in.
return function(t)
    local function stored(word)
        local database = require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir() .. "/vocabulary_builder.sqlite3")
        local rows = database:exec("SELECT highlight, prev_context, next_context, review_count FROM vocabulary WHERE word = '" .. word .. "'")
        database:close()
        return rows and { highlight = rows[1][1], before = rows[2][1], after = rows[3][1] }
    end
    local function save()
        t:wait(0.4)
        t:tap_action("vocabulary")
        t:wait(0.4)
    end

    t:hold(t:word_box("rivers"))
    save()
    local river = stored("river") or {}
    t:eq(river.highlight, "rivers", "the word as printed")
    t:check(tostring(river.before):find("ripe %(and the%s*$") and tostring(river.after):find("^%s*were high"), "its sentence")
    t:check(t:find_text("^Saved ✓$") and t:n_windows() == 3, "the button says that it is saved, without a message")
    save()
    t:check(t:find_text("Vocabulary Builder keeps the word") and stored("river"), "a second tap does not take it out there")
    save()
    t:check(t:find_text("^Saved ✓$") and not t:find_text("Vocabulary exists", 1), "a third one saves it again, without questions")
    t:close_windows()

    t:hold(t:word_box("rivers"))
    t:wait(0.4)
    t:tap(t:link_box())
    save()
    local stream = stored("stream")
    t:check(stream and not stream.highlight and not stream.before, "a word from the definition does not get the book's sentence")
    t:close_windows()

    -- In a later look-up it has the word already: it shows its entry, which can be updated there.
    t:hold(t:word_box("rivers"))
    save()
    t:check(t:find_text("Vocabulary exists", 1), "Vocabulary Builder shows the entry it has")
    t:check(t:find_text("^Saved ✓$"), "and Word Review has the word")
    t:shot("exists")
    t:key("Back")
    t:wait(0.3)
    t:eq(t:n_windows(), 3, "Back closes that window, and leaves the card open")
    t:close_windows()

    -- Its entry for the other word is updated with the sentence of this selection.
    t:hold(t:word_box("stream"))
    save()
    t:tap_text("^Overwrite$")
    t:wait(0.3)
    stream = stored("stream")
    t:check(stream and tostring(stream.before) ~= "" and stream.before, "Overwrite stores the sentence: " .. tostring(stream and stream.before))
    t:close_windows()
    t:tap(1000, 700)
    t:eq(t:n_windows(), 1, "and the next page turn opens nothing")
end
