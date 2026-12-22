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
    t:check(t:find_text("to Word Review and Vocabulary Builder", 1), "the message names both")
    t:wait_for(function() return t:n_windows() == 1 end)

    t:hold(t:word_box("rivers"))
    t:wait(0.4)
    t:tap(t:link_box())
    save()
    local stream = stored("stream")
    t:check(stream and not stream.highlight and not stream.before, "a word from the definition does not get the book's sentence")
    t:wait_for(function() return t:n_windows() == 1 end)

    -- It has the word already: it shows its entry, which can be updated there.
    t:hold(t:word_box("rivers"))
    save()
    t:check(t:find_text("Vocabulary exists", 1), "Vocabulary Builder shows the entry it has")
    t:check(t:find_text("Added \"river\" to Word Review.", 1), "the message only names Word Review")
    t:shot("exists")
    t:key("Back")
    t:wait_for(function() return t:n_windows() == 1 end)
    t:eq(t:n_windows(), 1, "Back closes it")

    -- Its entry for the other word is updated with the sentence of this selection.
    t:hold(t:word_box("stream"))
    save()
    t:tap_text("^Overwrite$")
    t:wait_for(function() return t:n_windows() == 1 end)
    stream = stored("stream")
    t:check(stream and tostring(stream.before) ~= "" and stream.before, "Overwrite stores the sentence: " .. tostring(stream and stream.before))
    t:tap(1000, 700)
    t:eq(t:n_windows(), 1, "and the next page turn opens nothing")
end
