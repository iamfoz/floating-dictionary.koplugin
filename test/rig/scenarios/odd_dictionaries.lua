-- Dictionaries that do things in their own way: two copies with the same name, and a name that is given twice. FastDict shows
-- the same entries as KOReader's own search (sdcv).
--@settings { ["disable_fuzzy_search"] = true, ["floatingdictionary_small_menu_enabled"] = false }
return function(t)
    local dictionary = t:ui().dictionary
    t:write_dictionary("first", "bookname=Copy", { { "river", "from the first copy" } })
    t:write_dictionary("second", "bookname=Copy", { { "river", "from the second copy" } })
    t:write_dictionary("names", "bookname=A Name\nbookname=Another Name", { { "river", "from the one with two names" } })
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
end
