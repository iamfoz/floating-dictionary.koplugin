-- Saved words for the scenarios about Word Review: the files that versions up to 6.2.4 kept them in, and the list as the
-- reader sees it.
--     local words = t:load("words")(t)
local DocSettings = require("docsettings")
local Screen = require("device").screen
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

return function(t)
    local words = { BOOKS = t.out .. "/home/books/", FILE = t.out .. "/home/settings/floatingdictionary_words.lua" }

    function words.read(path)
        local file = io.open(path, "rb")
        local content = file and file:read("*a")
        if file then
            file:close()
        end
        return content
    end

    function words.write(path, content)
        util.makePath((path:match("^(.*)/")))
        local file = assert(io.open(path, "wb"))
        file:write(content)
        file:close()
        return path
    end

    -- A book that was opened at some time: it is in the history and has its metadata.
    function words.old_book(name, title, location)
        local path = words.write(words.BOOKS .. name, "<html><body><p>" .. title .. "</p></body></html>")
        require("readhistory"):addItem(path, os.time() - 1000)
        local before = G_reader_settings:readSetting("document_metadata_folder")
        G_reader_settings:saveSetting("document_metadata_folder", location or "doc")
        local settings = DocSettings:open(path)
        settings:saveSetting("doc_props", { title = title, authors = "A. Writer" })
        settings:saveSetting("partial_md5_checksum", util.partialMD5(path))
        settings:flush()
        G_reader_settings:saveSetting("document_metadata_folder", before)
        return path
    end

    -- Opens a book with these paragraphs.
    function words.open_book(paragraphs)
        local path = words.write(words.BOOKS .. "paragraphs.html", '<html><head><meta charset="utf-8"/><title>Paragraphs</title></head>'
            .. "<body><p>" .. table.concat(paragraphs, "</p><p>") .. "</p></body></html>")
        t:ui():switchDocument(path)
        t:wait(1)
        return t:ui()
    end

    -- What a version up to 6.2.4 has written for a book: { { "river", "The river ran.", mastered = true }, … }
    function words.old_file(book, list, location, time)
        local entries = {}
        for i, item in ipairs(list) do
            entries[item[1]:lower()] = { word = item[1], count = item.count or 1, last_ts = (time or 1700000000) + i,
                context = item[2], mastered = item.mastered }
        end
        return words.write(DocSettings:getSidecarDir(book, location or "doc") .. "/wordreview_history.lua",
            "return " .. require("dump")({ words = entries }))
    end

    function words.open_list(tab)
        t:open_menu("Floating Dictionary", "Word Review", t:ui() and "Manage saved words") -- the file browser has a short menu
        t:tap_text(tab or "^All")
        t:wait(0.3)
    end

    -- Saves words in the open book, each in the same sentence. The first one is the last one saved.
    function words.add(...)
        local list = { ... }
        for i = #list, 1, -1 do
            t:module("WordStore").add(t:ui(), list[i], "Nobody said " .. list[i] .. " until the evening came.", list[i])
        end
    end

    -- The words on the screen, line by line: { "apple boat river", "tree" }.
    function words.lines()
        local lines, y = {}, nil
        for _, entry in ipairs(t:texts(true)) do
            local button = entry.owner
            if button and button.hold_callback and button.text and entry.box then
                if entry.box.y ~= y then
                    lines[#lines + 1] = {}
                    y = entry.box.y
                end
                table.insert(lines[#lines], t:plain(entry.text))
            end
        end
        for i, line in ipairs(lines) do
            lines[i] = table.concat(line, " ")
        end
        return lines
    end

    -- The list without the way through the menus.
    function words.show()
        t:module("WordReview"):showManageWordsScreen(t:plugin())
        t:wait(0.3)
        return t:top()
    end

    -- The flashcard on the screen: "river 2/4", or "river 2/4 1/3" on the side with the definitions, or "end".
    function words.flashcard()
        local cards = t:top()
        local row = cards.rows[cards.index]
        if not row then
            return "end"
        end
        local place = row.word .. " " .. cards.index .. "/" .. #cards.rows
        return cards.is_turned and place .. " " .. cards.entry_index .. "/" .. #cards.entries or place
    end

    -- A swipe across the screen, at the given height of it.
    function words.swipe(direction, height)
        local from, to = 0.75, 0.25
        if direction == "right" then
            from, to = to, from
        end
        local W, H = Screen:getWidth(), Screen:getHeight()
        t:swipe(from * W, (height or 0.5) * H, to * W, (height or 0.5) * H)
    end

    -- Opens the menu of the list, and taps on one of its rows.
    function words.menu(row)
        t:tap(t:top().menu_button.image.dimen)
        t:wait(0.3)
        t:tap_text(row)
        t:wait(0.3)
    end

    -- Whether each of the given words is in the list: "river+ apple-".
    function words.listed(tab, ...)
        words.open_list(tab)
        local found = {}
        for i, word in ipairs({ ... }) do
            found[i] = word .. (t:find_text("^" .. word .. "$", 1, true) and "+" or "-")
        end
        t:close_windows()
        return table.concat(found, " ")
    end

    -- The way a reader saves a word.
    function words.save(word)
        t:hold(t:word_box(word))
        t:wait_for(function() return t:card() end)
        t:wait(0.3)
        t:tap_action("vocabulary")
        t:wait(0.3)
    end

    -- A disk that is full: whatever is written to one of our files gets lost.
    function words.fill_disk()
        local open = io.open
        io.open = function(path, mode)
            if mode and mode:find("w") and path:find("floatingdictionary_words", 1, true) then
                path = "/dev/full"
            end
            return open(path, mode)
        end
        return function() io.open = open end
    end

    function words.exists(path)
        return lfs.attributes(path, "mode") ~= nil
    end

    return words
end
