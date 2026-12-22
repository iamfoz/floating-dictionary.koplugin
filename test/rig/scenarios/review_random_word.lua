--@runs 2
--@settings { ["floatingdictionary_wordreview_on_resume"] = true, ["floatingdictionary_wordreview_source_mode"] = "random" }
--@settings { ["device_id"] = "rig" }
-- Random words are others after every start of KOReader, and come from the dictionaries that are on for the open book, so
-- that there always is one.
return function(t)
    -- KOReader draws a device_id at its very first start only, which would mix the numbers.
    local number = tostring(math.random())
    if t.run == 1 then
        t:set("rig_first_number", number)
        return
    end
    t:check(number ~= t:get("rig_first_number"), "KOReader starts with other random numbers every time")

    t:write_dictionary("french", "bookname=Rig French", { { "chat", "chat" }, { "chien", "chien" }, { "maison", "maison" }, { "oiseau", "oiseau" } })
    t:reload_dictionaries()
    t:set("floatingdictionary_dictionary_order", { "Rig French" })
    local dictionary = t:ui().dictionary
    local function count()
        local n = 0
        for _ = 1, 6 do
            t:broadcast("Suspend")
            t:broadcast("Resume")
            t:wait(1.3)
            n = n + #(t:plugin().review_popup_stack or {})
            t:close_windows()
        end
        return n
    end
    t:eq(count(), 6, "a word comes up every time")
    dictionary.doc_disabled_dicts = { ["Rig French"] = true } -- as "Dictionaries for this book" does
    dictionary:updateSdcvDictNamesOptions()
    t:eq(count(), 6, "also if the first dictionary is off for this book: there are others")
end
