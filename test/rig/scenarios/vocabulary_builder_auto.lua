--@settings { ["vocabulary_builder"] = { enabled = true, with_context = true } }
--@settings { ["floatingdictionary_wordreview_on_open"] = false, ["floatingdictionary_small_menu_enabled"] = false }
-- With "Auto add new words" on, Vocabulary Builder takes each word at the look-up. "Save" does not ask what to do about it.
return function(t)
    local function in_builder(word)
        local database = require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir() .. "/vocabulary_builder.sqlite3")
        local rows = database:exec("SELECT word FROM vocabulary WHERE word = '" .. word .. "'")
        database:close()
        return rows ~= nil
    end
    local function look_up(word)
        t:hold(t:word_box(word))
        t:wait_for(function() return t:card() end)
        t:wait(0.4)
    end
    look_up("apple")
    t:check(in_builder("apple"), "Vocabulary Builder has the word since the look-up")
    local n_windows = t:n_windows()
    t:tap_action("vocabulary")
    t:wait(0.5)
    t:shot("saved")
    t:check(t:saved_words().apple, "Word Review has it, too")
    t:eq(t:n_windows(), n_windows, "no window comes up")
    t:close_windows()

    -- Without the option, "Save" is what brings the word there, also after a word that came by itself.
    t:get("vocabulary_builder").enabled = false
    look_up("light")
    t:check(not in_builder("light"), "with the option off, a look-up alone does not add the word")
    t:tap_action("vocabulary")
    t:wait(0.5)
    t:check(in_builder("light"), "but Save does")
end
