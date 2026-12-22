--@variants fast sdcv
--@settings { ["floatingdictionary_fastdict_enabled"] = os.getenv("FD_VARIANT") == "fast", ["disable_fuzzy_search"] = true }
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- A book prefers a dictionary that is not on the device. The reader looks something up, then downloads the dictionary: it
-- answers from then on, with FastDict as without.
return function(t)
    local dictionary = t:ui().dictionary
    local function look_up()
        dictionary.preferred_dictionaries = { "Rig Later" } -- as read from the metadata of the book
        dictionary:updateSdcvDictNamesOptions()
        dictionary:onLookupWord("river", true)
        t:wait_for(function() return t:card() end)
        t:wait(0.5)
        local names = {}
        for i = 1, t:card().result_count do
            names[i] = t:card_dictionary()
            t:card():onNextDictionary()
            t:wait(0.15)
        end
        t:close_windows()
        return table.concat(names, " | ")
    end
    t:check(not look_up():find("Rig Later", 1, true), "it is not there yet")
    t:write_dictionary("later", "bookname=Rig Later", { { "river", "from the dictionary that came later" } })
    t:reload_dictionaries()
    t:eq(look_up():match("^[^|]*"), "Rig Later ", "it answers, before the others")
end
