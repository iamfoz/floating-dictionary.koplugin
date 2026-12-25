--@settings { ["floatingdictionary_wordreview_source_mode"] = "random" }
-- Picking a random word costs the same for a large dictionary as for a small one, and gives whole words, wherever in the
-- index the part begins that is read.
return function(t)
    local N = 300000
    local folder = t:ui().dictionary.data_dir .. "/big"
    require("util").makePath(folder)
    local function number(n)
        return string.char(math.floor(n / 2 ^ 24) % 256, math.floor(n / 2 ^ 16) % 256, math.floor(n / 2 ^ 8) % 256, n % 256)
    end
    -- Words of many lengths. The places are high numbers, whose bytes look like letters.
    local function word(i)
        return ("ü"):rep(i % 7) .. ("w%d "):format(i) .. ("x"):rep(i % 23) .. "."
    end
    local index = {}
    for i = 1, N do
        index[i] = word(i) .. "\0" .. number(0x41424344 + i * 97) .. number(i % 5 == 0 and 0x41424344 or 90)
    end
    index = table.concat(index)
    for extension, content in pairs{
        idx = index, dict = "x",
        ifo = "StarDict's dict ifo file\nversion=2.4.2\nbookname=Big\nwordcount=" .. N .. "\nidxfilesize=" .. #index .. "\nsametypesequence=m\n",
    } do
        local file = assert(io.open(folder .. "/big." .. extension, "wb"))
        file:write(content)
        file:close()
    end
    index = nil
    t:reload_dictionaries()
    t:set("floatingdictionary_dictionary_order", { "Big" })

    local WordReview = t:module("WordReview")
    collectgarbage()
    collectgarbage("stop")
    local before = collectgarbage("count")
    WordReview:pickFallbackWord(t:plugin())
    local allocated = collectgarbage("count") - before
    collectgarbage("restart")
    t:check(allocated < 1024, ("one word takes less than 1 MB of memory: %.0f KB"):format(allocated))

    local seen, n_seen, n_wrong, first, last = {}, 0, 0, N, 1
    for _ = 1, 2000 do
        local choice = WordReview:pickFallbackWord(t:plugin())
        local i = choice and tonumber(choice.word:match("w(%d+) "))
        if not i or choice.word ~= word(i) then
            n_wrong = n_wrong + 1
            t:log("wrong:", choice and choice.word)
        elseif not seen[i] then
            seen[i], n_seen = true, n_seen + 1
            first, last = math.min(first, i), math.max(last, i)
        end
    end
    t:eq(n_wrong, 0, "all of 2000 words are whole")
    t:check(n_seen > 1900 and first < N / 50 and last > N * 0.98, ("they come from all over the dictionary: %d words, %d to %d"):format(n_seen, first, last))
end
