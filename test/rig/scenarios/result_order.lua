-- Results follow the order set in KOReader, then the one set in the plugin, then the book's preferred dictionaries;
-- within a dictionary the word itself comes before entries that only list it as a synonym.
return function(t)
    local dictionary = t:ui().dictionary
    local PLAIN = "Rig Plain Dictionary With A Very Long Name That Will Not Fit On One Line Of The Card"

    -- The dictionaries (or headwords) the card pages through for a word.
    local function pages(word, what)
        t:hold(t:word_box(word))
        t:wait(0.5)
        local list = {}
        for _ = 1, t:card().result_count do
            list[#list + 1] = t[what or "card_dictionary"](t)
            t:card():onNextDictionary()
            t:wait(0.15)
        end
        t:plugin():popCard()
        t:wait(0.2)
        return table.concat(list, ", ")
    end
    -- What KOReader's own "Manage dictionaries" does when it closes.
    local function koreader_setup(order, disabled)
        dictionary.dicts_order, dictionary.dicts_disabled = {}, {}
        for i, folder in ipairs(order) do
            dictionary.dicts_order[dictionary.data_dir .. "/rig/" .. folder .. ".ifo"] = i
        end
        for _, folder in ipairs(disabled or {}) do
            dictionary.dicts_disabled[dictionary.data_dir .. "/rig/" .. folder .. ".ifo"] = true
        end
        G_reader_settings:saveSetting("dicts_order", dictionary.dicts_order)
        G_reader_settings:saveSetting("dicts_disabled", dictionary.dicts_disabled)
        dictionary:sortAvailableIfos()
        dictionary:updateSdcvDictNamesOptions()
        t:log("KOReader's order:", table.concat(dictionary.enabled_dict_names, ", "))
    end

    t:eq(pages("river"), "Rig English, Rig Español, " .. PLAIN, "alphabetical while nothing is set")
    koreader_setup({ "spanish", "plainlong", "english" })
    t:eq(pages("river"), "Rig Español, " .. PLAIN .. ", Rig English", "the order set in KOReader")
    koreader_setup({ "spanish", "plainlong", "english" }, { "spanish" })
    t:eq(pages("river"), PLAIN .. ", Rig English", "without the one turned off there")
    local listed = {}
    for _, name in ipairs(t:plugin():getDictionaryOrderSetting()) do
        listed[#listed + 1] = name
    end
    t:eq(table.concat(listed, ", "), PLAIN .. ", Rig English", "Dictionary order lists the same")

    koreader_setup({ "spanish", "plainlong", "english" })
    local function open()
        t:close_windows()
        t:open_menu("Floating Dictionary", "Dictionary", "Dictionary order")
        t:wait(0.3)
    end
    open()
    t:eq(t:sort_state(), "Rig Español, " .. PLAIN .. ", Rig English", "the list starts with KOReader's order")
    t:sort_close(true)
    t:eq(t:get("floatingdictionary_dictionary_order"), nil, "and leaves it to KOReader if nothing was moved")
    open()
    t:sort_move("Rig English", -2)
    t:sort_close(true)
    t:close_windows()
    t:eq(pages("river"), "Rig English, Rig Español, " .. PLAIN, "the order set in the plugin")

    -- one of them is switched off for a while
    koreader_setup({ "spanish", "plainlong", "english" }, { "spanish" })
    open()
    t:eq(t:sort_state(), "Rig English, " .. PLAIN, "the list only has those that are on")
    t:sort_move("Rig English", 1)
    t:sort_close(true)
    t:close_windows()
    koreader_setup({ "spanish", "plainlong", "english" })
    t:eq(pages("river"), PLAIN .. ", Rig Español, Rig English", "the other one keeps its rank")
    t:set("floatingdictionary_dictionary_order", { "Rig English", "Rig Español", PLAIN })
    dictionary.preferred_dictionaries = { PLAIN }
    dictionary:updateSdcvDictNamesOptions()
    t:eq(pages("river"), PLAIN .. ", Rig English, Rig Español", "the dictionary preferred for this book")

    t:eq(pages("the", "card_word"), "the, jukes, the", "the word itself before an entry that has it as a synonym")
end
