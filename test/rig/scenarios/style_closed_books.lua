--@book none
--@runs 2
--@settings { highlight_drawing_style = "lighten" }
-- KOReader's bookmark browser and its exporter also work with books that are not open. There, too, they find highlights by
-- our styles, and the browser can change them for good. First while another book is open, then in the file browser, right
-- after KOReader has started.
return function(t)
    local BOOKS = os.getenv("KO_HOME") .. "/books/"
    local BOOK = BOOKS .. "rig.epub"
    local function open(path)
        require("apps/reader/readerui"):showReader(path)
        t:wait(1.5)
    end
    local function host()
        return t:ui() or t:fm()
    end

    if t.run == 1 then
        open(BOOK)
        for word, style in pairs({ river = "grid", apple = "underscore", dog = "wavy_underline", light = "lighten" }) do
            local box = t:word_box(word)
            t:highlight(box, box, { drawer = style, color = "yellow" })
        end
        t:ui():switchDocument(BOOKS .. "second.epub")
        t:wait(1.5)
    end
    t:check(t.run == 1 and t:ui() or t.run == 2 and t:fm() and not t:ui(), "KOReader shows what this run is about")

    -- the exporter
    local parser = host().exporter.parser
    if parser.doesHighlightMatch then -- since 2026
        local function exported(style)
            parser.settings.filter = { style = { [style] = true } }
            local texts = {}
            for _, book in pairs(parser:parseHistory()) do
                for _, clipping in ipairs(book) do
                    texts[#texts + 1] = clipping[1].text
                end
            end
            return table.concat(texts, " ")
        end
        for style, word in pairs({ grid = "river", wavy_underline = "dog", underscore = "apple" }) do
            t:eq(exported(style), word, "the exporter finds " .. style)
        end
        parser.settings.filter = nil
    end

    -- the browser
    local has_browser, BookmarkBrowser = pcall(require, "ui/widget/bookmarkbrowser")
    if not has_browser or not BookmarkBrowser.editSelectedBookmarksStyleColor then
        return
    end
    local function browse(style)
        t:set("bookmarks_browser_filter", { style = style and { [style] = true } })
        local browser = BookmarkBrowser:new{ ui = host() }
        browser:show({ [BOOK] = true })
        t:wait(0.4)
        local texts = {}
        for _, item in ipairs(browser.bm_list.item_table) do
            texts[#texts + 1] = item.text_orig
        end
        table.sort(texts)
        return table.concat(texts, " "), browser
    end
    for style, word in pairs({ grid = "river", wavy_underline = "dog", lighten = "light" }) do
        t:eq(browse(style), word, "the browser finds " .. style)
        t:close_windows()
    end
    if t.run == 1 then
        return t:close_book()
    end

    local _, browser = browse()
    for _, item in ipairs(browser.bm_list.item_table) do
        item.dim = item.text_orig == "dog" or item.text_orig == "apple" or nil -- the ones that are ticked
    end
    browser.select_count = 2
    browser:editSelectedBookmarksStyleColor(function() end)
    t:wait(0.3)
    t:tap_text("^Lighten$")
    t:wait(0.3)
    t:close_windows()
    browser:close()
    for _, item in ipairs(dofile(require("docsettings"):getSidecarDir(BOOK) .. "/metadata.epub.lua").annotations) do
        t:check(item.drawer == "lighten", item.text .. " is saved in a style that KOReader knows")
    end
    open(BOOK)
    t:shot("opened")
    for _, item in ipairs(t:ui().annotation.annotations) do
        t:eq(item.drawer, item.text == "river" and "grid" or "lighten", item.text .. " in the open book")
    end
end
