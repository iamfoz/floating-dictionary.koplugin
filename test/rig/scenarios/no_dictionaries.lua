--@dicts none
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- Without any dictionary, or with all of them switched off, the card says so and has a button that helps. Once there is a
-- dictionary, the word is looked up again by itself.
return function(t)
    local dictionary = t:ui().dictionary

    t:hold(t:word_box("river"))
    t:wait(1.2)
    t:shot("none_installed")
    t:check(t:card_text():find("No dictionary is installed", 1, true), "the card says that there are none: " .. t:card_text())
    t:tap_action("download_dictionaries")
    t:wait(0.6)
    t:shot("languages")
    t:check(t:find_text("^English$", 1, true) and t:n_windows() == 3, "KOReader's list opens at the language of the book")
    t:top():onClose()
    t:wait(0.4)
    t:check(t:card() and t:card_text():find("No dictionary is installed", 1, true), "without a new one, the card stays")

    t:ui().doc_props.language = nil
    for language, name in pairs({ C = "English", es = "Spanish" }) do
        G_reader_settings:saveSetting("language", language)
        t:tap_action("download_dictionaries")
        t:wait(0.6)
        t:check(t:find_text("^" .. name .. "$", 1, true), "or at that of KOReader: " .. name)
        t:top():onClose()
        t:wait(0.4)
    end
    G_reader_settings:delSetting("language")

    -- "Change the word…", but then not: this must not count as the next word of the trail later
    t:tap(t:card().heading.dimen)
    t:wait(0.3)
    t:tap_text("^Change the word…$", 1, true)
    t:wait(0.4)
    t:top():onCloseDialog()
    t:wait(0.4)

    t:tap_action("download_dictionaries")
    t:wait(0.6)
    t:write_dictionary("Tiny", "bookname=Tiny", { { "river", "a small definition" } })
    t:reload_dictionaries() -- as KOReader does at the end of a download
    t:tap_text("^English$", 1, true)
    t:wait(0.4)
    t:shot("another")
    t:check(t:n_windows() == 4, "with one installed, another language can still be opened")
    t:top():onClose()
    t:wait(0.6)
    t:check(t:find_text("^English$", 1, true), "and the list comes back")
    t:top():onClose()
    t:wait_for(function() return t:card_shows("a small definition") end)
    t:shot("installed")
    t:eq(t:card_text(), "a small definition", "with one, the word is looked up")
    t:check(t:is_marked(t:word_box("river")) and t:n_windows() == 2, "in the place of the old card")
    t:tap_action("vocabulary")
    t:check(t:saved_words().river, "as if the word had just been selected")
    t:close_card()

    -- switched off, as by KOReader's "Manage dictionaries"
    local file = dictionary.data_dir .. "/Tiny/Tiny.ifo"
    dictionary.dicts_disabled = { [file] = true }
    G_reader_settings:saveSetting("dicts_disabled", dictionary.dicts_disabled)
    dictionary:updateSdcvDictNamesOptions()
    t:hold(t:word_box("river"))
    t:wait(0.8)
    t:shot("switched_off")
    t:check(t:card_text():find("All dictionaries are switched off", 1, true), "or that they are off: " .. t:card_text())
    t:tap_action("choose_dictionaries")
    t:wait(0.4)
    t:check(t:find_text("^Tiny$", 1, true), "KOReader's list of dictionaries opens")
    local row = t:find_text("^Tiny$", 1, true)
    t:tap(20, row.box.y + row.box.h / 2) -- the box in front of the name
    t:shot("list")
    t:tap(t:top().footer_ok.dimen) -- the tick at the bottom
    t:wait_for(function() return t:card_shows("a small definition") end)
    t:eq(t:card_text(), "a small definition", "and once one is on, the word is looked up")
    t:close_card()
end
