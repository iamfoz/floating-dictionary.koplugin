-- Dictionaries that do things in their own way: two copies with the same name, a name that is given twice, and headwords with a
-- number for words that are spelt alike. FastDict shows the same entries as KOReader's own search (sdcv).
--@settings { ["disable_fuzzy_search"] = true, ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_wordreview_on_resume"] = true }
return function(t)
    local dictionary = t:ui().dictionary
    t:write_dictionary("first", "bookname=Copy", { { "river", "from the first copy" } })
    t:write_dictionary("second", "bookname=Copy", { { "river", "from the second copy" } })
    t:write_dictionary("names", "bookname=A Name\nbookname=Another Name", { { "river", "from the one with two names" } })
    t:write_dictionary("numbers", "bookname=0 Numbers", { { "light(1)", "not dark" }, { "light(2)", "not heavy" } },
        { { "light", 1 }, { "light", 2 } })
    t:reload_dictionaries()
    t:log("KOReader's dictionaries:", table.concat(dictionary.enabled_dict_names, " | "))

    -- The definitions the card pages through.
    local function look_up(word)
        t:close_windows()
        t:ui().highlight:clear()
        t:hold(t:word_box(word))
        t:wait_for(function() return t:card() end)
        t:wait(0.5)
        local list = {}
        for i = 1, t:card().result_count or 1 do
            local text = t:card().html_body:gsub("<[^>]*>", "")
            list[i] = t:card_word() .. ": " .. text:sub(1, 30)
            t:card():onNextDictionary()
            t:wait(0.15)
        end
        table.sort(list) -- which of two copies comes first is a matter of the file system
        return table.concat(list, "\n")
    end
    local found = {}
    for _, is_fast in ipairs({ false, true }) do
        t:set("floatingdictionary_fastdict_enabled", is_fast)
        local name = is_fast and "FastDict" or "sdcv"
        local entries = look_up("river")
        for _, text in ipairs({ "from the first copy", "from the second copy", "from the one with two names" }) do
            t:check(entries:find(text, 1, true), name .. " shows the entry " .. text)
        end
        found[#found + 1] = entries
    end
    t:eq(found[2], found[1], "the entries")

    -- Only one of the copies is switched on. KOReader stores that by file.
    t:set("dicts_disabled", { [dictionary.data_dir .. "/first/first.ifo"] = true })
    dictionary:updateSdcvDictNamesOptions()
    t:check(look_up("river"):find("from the second copy", 1, true), "the other copy is still there")

    -- The word that is saved is "light", not "light(1)", which no other dictionary has.
    t:log(look_up("light"))
    t:eq(t:card_word() .. ", " .. t:card_counter(), "light(1), 1/3", "the heading is the one of the dictionary")
    t:shot("numbered")
    local function button()
        return t:action_button("vocabulary").text
    end
    t:tap_action("vocabulary")
    t:wait(0.3)
    local words = {}
    for _, entry in pairs(t:saved_words()) do
        words[#words + 1] = entry.word
    end
    t:eq(table.concat(words, ", "), "light", "the saved word")
    for i = 1, 3 do
        t:check(button():find("✓", 1, true), t:card_word() .. " (" .. t:card_dictionary() .. ") is saved, says the button: " .. button())
        t:card():onNextDictionary()
        t:wait(0.2)
    end
    t:close_windows()
    t:broadcast("Suspend")
    t:broadcast("Resume")
    t:wait_for(function() return t:plugin().review_card end)
    t:wait(0.3)
    t:shot("review")
    t:eq(t:card_word(), "light", "the word on the review card")
    t:tap_action("show_meaning")
    t:wait(0.4)
    t:eq(t:card_counter(), "1/3", "with the entries of all dictionaries")
end
