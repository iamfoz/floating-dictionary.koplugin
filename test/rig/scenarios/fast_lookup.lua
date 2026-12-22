-- FastDict answers normal lookups by itself: sdcv only runs for a word no dictionary has, or for a format FastDict
-- cannot read, and then only for that dictionary.
return function(t)
    local Trapper = require("ui/trapper")
    local dictionary = t:ui().dictionary
    local PLAIN = "Rig Plain Dictionary With A Very Long Name That Will Not Fit On One Line Of The Card"
    local commands = {}
    local popen = Trapper.dismissablePopen
    Trapper.dismissablePopen = function(self, command, ...)
        commands[#commands + 1] = command
        return popen(self, command, ...)
    end

    -- Looks a word up as typed; returns the headwords and dictionaries the card pages through.
    local function look_up(word)
        commands = {}
        dictionary:onLookupWord(word, true)
        t:wait_for(function() return t:card() end)
        t:wait(0.3)
        local list = {}
        for _ = 1, t:card() and t:card().result_count or 0 do
            list[#list + 1] = t:card_word() .. " (" .. t:card_dictionary() .. ")"
            t:card():onNextDictionary()
            t:wait(0.15)
        end
        t:plugin():popCard()
        t:wait(0.2)
        return table.concat(list, ", ")
    end

    t:eq(look_up("river"), "river (Rig English), river (Rig Español), river (" .. PLAIN .. ")", "a word three dictionaries have")
    t:eq(look_up("Runs"), "run (Rig English), run (Rig English), run (Rig Español)", "another form of a word")
    t:eq(#commands, 0, "without starting sdcv")
    t:check(look_up("rivre"):find("^river"), "a misspelt word finds words like it")
    t:eq(#commands, 1, "with the help of sdcv")

    -- A format FastDict does not read (WordNet data), and a dictionary installed while KOReader runs.
    local function write(name, extension, content)
        local file = io.open(dictionary.data_dir .. "/rig/" .. name .. "." .. extension, "wb")
        file:write(content)
        file:close()
    end
    for name, sequence in pairs({ WordNet = "n", New = "m" }) do
        local text = "to pour"
        write(name, "idx", "decant\0\0\0\0\0\0\0\0" .. string.char(#text))
        write(name, "dict", text)
        write(name, "ifo", "StarDict's dict ifo file\nversion=2.4.2\nbookname=" .. name
            .. "\nwordcount=1\nidxfilesize=15\nsametypesequence=" .. sequence .. "\n")
        table.insert(dictionary.enabled_dict_names, name)
    end
    table.sort(dictionary.enabled_dict_names)
    t:eq(look_up("Decanted"), "decant (New), decant (WordNet)", "a new dictionary, and one in another format")
    t:eq(#commands, 1, "with one start of sdcv")
    t:check(commands[1] and commands[1]:find("WordNet", 1, true) and not commands[1]:find("Rig English", 1, true),
        "for that dictionary only")
    t:eq(look_up("river"), "river (Rig English), river (Rig Español), river (" .. PLAIN .. ")", "the others still answer")
    local status
    for _, row in ipairs(t:crawl_menu()) do
        status = status or row.text:match("^Status: .*")
    end
    t:eq(status, "Status: 4 dictionaries via FastDict, 1 via sdcv", "the status row says so")
end
