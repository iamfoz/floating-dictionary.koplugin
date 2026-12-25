-- KOReader has a second folder for dictionaries, data/dict_ext, for those with many words but poor definitions. They come
-- after all others in its own window, also with FastDict, and also if some of the others are left to sdcv.
--@settings { ["floatingdictionary_enabled"] = false, ["floatingdictionary_small_menu_enabled"] = false }
return function(t)
    local dictionary = t:ui().dictionary
    t:write_dictionary("poor", "bookname=A Big Word List", { { "river", "a river" } })
    local lfs = require("libs/libkoreader-lfs")
    lfs.mkdir(dictionary.data_dir .. "_ext")
    assert(os.rename(dictionary.data_dir .. "/poor", dictionary.data_dir .. "_ext/poor"))
    t:reload_dictionaries()
    t:eq(dictionary.enabled_dict_names[1], "A Big Word List", "KOReader lists it first")

    local function ask(is_fast)
        t:set("floatingdictionary_fastdict_enabled", is_fast)
        local names = {}
        local _, results = dictionary:rawSdcv({ "river" }, dictionary.enabled_dict_names, true, false)
        for i, entry in ipairs(results[1]) do
            names[i] = entry.dict
        end
        return table.concat(names, ", ")
    end
    local wanted
    require("ui/trapper"):wrap(function() wanted = ask(false) end)
    t:wait_for(function() return wanted end, 10)
    t:check(wanted:find(", A Big Word List$"), "KOReader's own search asks it last: " .. tostring(wanted))
    t:eq(ask(true), wanted, "and so does FastDict")
end
