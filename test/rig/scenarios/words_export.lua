-- The saved words go to a file that Anki and spreadsheets can read.
--@settings { ["floatingdictionary_wordreview_on_open"] = false }
return function(t)
    local words = t:load("words")(t)
    local WordStore = t:module("WordStore")
    local path = t.out .. "/home/floatingdictionary_words.tsv"
    local yesterday = os.time() - 86400
    local old = words.old_book("other.html", 'A "quoted" <title> & more')
    words.old_file(old, { { "river", "The river\tof another <book>." }, { "tree", "A tree.", mastered = true } })
    WordStore.add(t:ui(), "zzqqx", 'He said "zzqqx" & left.', "zzqqx")
    WordStore.add(t:ui(), "river", "The rivers were high.", "rivers")

    -- The file as a program would read it: lines of fields, without their quotation marks.
    local function read()
        local lines = {}
        for line in (words.read(path) or ""):gmatch("([^\n]*)\n") do
            local fields = {}
            for field in (line .. "\t"):gmatch("([^\t]*)\t") do
                table.insert(fields, field:match('^"(.*)"$') and field:sub(2, -2):gsub('""', '"') or field)
            end
            table.insert(lines, fields)
        end
        return lines
    end
    local function export(row)
        os.remove(path)
        words.menu(row)
        t:wait_for(function() return t:find_text("exported to this file") or t:find_text("could not be written") end, 20)
    end

    words.open_list("^All")
    export("^Export these words$")
    t:shot("message")
    t:check(t:find_text("^2 word%(s%) exported"), "it says how many words there are")
    local lines = read()
    t:eq(#lines, 4, "two lines for Anki, and one for each word")
    t:eq(lines[1][1] .. " " .. lines[2][1], "#separator:tab #html:true", "how to read the file")
    local river, unknown = lines[3], lines[4]
    t:eq(#river, 6, "the word of two books has one line")
    t:eq(river[1], "river", "the word")
    require("ffi/util").copyFile(path, t.out .. "/exported.tsv")
    t:check(#river[2] > 10 and not river[2]:find("<a") and not river[2]:find("<img"), "its definition: " .. river[2])
    t:eq(river[3], "The <b>rivers</b> were high.<br>The <b>river</b> of another &lt;book&gt;.", "both sentences")
    t:check(river[4]:find('A "quoted" &lt;title&gt; &amp; more', 1, true), "both books: " .. river[4])
    t:eq(river[6], os.date("%Y-%m-%d"), "the day it was saved")
    t:eq(unknown[1] .. "|" .. unknown[2] .. "|" .. unknown[3], 'zzqqx||He said "<b>zzqqx</b>" &amp; left.', "a word without a definition")

    t:close_windows()
    words.open_list("^Mastered")
    export("^Export these words$")
    t:eq(#read(), 3, "the list of mastered words has one")
    t:eq(read()[3][1], "tree", "and this is it")
    t:close_windows()

    -- The other book has the newer save of a word, whichever comes first in the list.
    for i, name in ipairs({ "a.html", "b.html" }) do
        words.old_file(words.old_book(name, "Book " .. i), { { "same", "The same " .. i .. "." }, { "pair", "A pair " .. i .. "." } },
            nil, yesterday + (i == 1 and 10 or 0))
    end
    WordStore.rows(t:ui())
    words.open_list("^All")
    export("^Export these words$")
    for _, line in ipairs(read()) do
        if line[1] == "same" or line[1] == "pair" then
            t:check(line[3]:find("1%.<br>.*2%."), "the last sentence comes first: " .. line[3])
        end
    end
    t:close_windows()

    words.open_list("^All")
    t:hold(t:find_text("^zzqqx$").box)
    t:wait(0.3)
    export("^Export selected$")
    t:eq(#read() .. " " .. read()[3][1], "3 zzqqx", "only the selected word")
    t:close_windows()

    -- Many words, and a tap that stops it.
    local list = {}
    for i = 1, 40 do
        list[i] = "word" .. i
    end
    words.add(unpack(list))
    local findEntries = t:plugin().findEntries
    t:plugin().findEntries = function(...)
        require("ffi/util").sleep(1)
        return findEntries(...)
    end
    os.remove(path)
    words.open_list("^All")
    words.menu("^Export these words$")
    t:wait_for(function() return t:find_text("^Looking up the saved words: [1-9]") end, 20)
    t:shot("progress")
    t:check(t:find_text("^Looking up the saved words: [1-9]"), "it says how far it is")
    t:tap(10, 10)
    t:wait(3)
    t:check(not t:find_text("Looking up the saved words"), "a tap stops it")
    t:check(not words.exists(path), "without a file")
    t:plugin().findEntries = findEntries

    local give_space = words.fill_disk()
    t:close_windows()
    words.open_list("^Mastered")
    words.menu("^Export these words$")
    t:wait_for(function() return t:find_text("could not be written") end, 10)
    t:check(t:find_text("could not be written"), "a full disk is not a success")
    give_space()
end
