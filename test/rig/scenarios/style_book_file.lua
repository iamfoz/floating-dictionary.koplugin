-- Book files (and the copy of the highlights for other devices) hold styles that a KOReader without this
-- plugin knows; ours come back with the plugin. What was changed without the plugin in between stays.
--@runs 4
--@settings { annotations_export_on_closing = true }
--@settings { highlight_drawing_style = 'outline_thick' }
return function(t)
    local ui = t:ui()
    local STOCK = { lighten = true, underscore = true, strikeout = true, invert = true }

    local function file()
        return dofile(require("docsettings"):getSidecarDir(ui.document.file) .. "/metadata.epub.lua")
    end
    local function plugin_off(is_off)
        local list = t:get("plugins_disabled")
        list.floatingdictionary = is_off or nil
        t:set("plugins_disabled", list)
    end
    local function styles(list)
        local by_word = {}
        for _, item in ipairs(list) do
            by_word[item.text] = item.drawer
        end
        return by_word
    end

    if t.run == 1 then
        t:eq(ui.view.highlight.saved_drawer, "outline_thick", "a new book starts with the default style, also one of ours")
        t:eq(t:get("highlight_drawing_style"), "lighten", "which KOReader's own setting no longer names")
        for word, style in pairs{ river = "wavy_underline", apple = "grid", dog = "solid_medium", light = "invert" } do
            local box = t:word_box(word)
            t:highlight(box, box, { drawer = style, color = "yellow" })
        end
        ui.view.highlight.saved_drawer = "crosshatch"

        -- KOReader writes the file while the book stays open, then a new highlight is made.
        ui:saveSettings()
        local saved = file()
        for _, item in ipairs(saved.annotations) do
            t:check(STOCK[item.drawer], item.text .. " is saved in a style KOReader knows: " .. item.drawer)
        end
        t:eq(saved.highlight_drawer, "lighten", "and so is the style in use")
        t:eq(styles(ui.annotation.annotations).river, "wavy_underline", "the open book keeps our style")
        t:wait(0.3)
        local box = t:word_box("stream")
        t:highlight(box, box, { drawer = "double_underline", color = "yellow" })
        -- This is how KOReader saves when a book is marked as finished: without asking for the settings.
        ui.doc_settings:flush()
        t:eq(#file().annotations, 5, "no highlight is missing from the file")

        -- the copy for other devices
        ui.annotation:onExportAnnotations(true)
        for _, item in ipairs(dofile(ui.annotation:getExportAnnotationsFilepath()).annotations) do
            t:check(STOCK[item.drawer], item.text .. " is copied in a style KOReader knows: " .. item.drawer)
        end
        plugin_off(true)
        t:close_book()

    elseif t.run == 2 then
        t:check(not t:plugin(), "this KOReader runs without the plugin")
        t:repaint()
        t:shot("without_plugin")
        local by_word = styles(ui.annotation.annotations)
        t:eq(by_word.river, "underscore", "our underlines are underlined")
        t:eq(by_word.apple, "lighten", "and our patterns are filled")
        local box = t:word_box("river")
        t:check(t:grey(box.x + 5, box.y + box.h) < 250, "a highlight can be seen on the page")
        ui.highlight:onCycleHighlightStyle()
        t:check(STOCK[ui.view.highlight.saved_drawer], "KOReader can switch to the next style")
        -- one highlight gets another style, another one a colour
        for _, item in ipairs(ui.annotation.annotations) do
            if item.text == "apple" then
                item.drawer = "strikeout"
            elseif item.text == "dog" then
                item.color = "green"
            end
        end
        plugin_off(false)
        t:close_book()

    elseif t.run == 3 then
        local by_word = styles(ui.annotation.annotations)
        t:eq(by_word.river, "wavy_underline", "with the plugin, our style is back")
        t:eq(by_word.stream, "double_underline", "also for the highlight made after saving")
        t:eq(by_word.dog, "solid_medium", "and for the one that got another colour")
        t:eq(by_word.apple, "strikeout", "a style picked without the plugin stays")
        t:eq(by_word.light, "invert", "KOReader's own styles are not touched")
        for _, item in ipairs(ui.annotation.annotations) do
            t:eq(item.floatingdictionary_drawer, nil, item.text .. ": nothing is left behind in the open book")
        end
        -- for the last run: a file from another device
        local export = ui.annotation:getExportAnnotationsFilepath()
        ui.annotation:onExportAnnotations(true)
        local other = dofile(export)
        other.device_id = "another device"
        other.datetime = "2099-01-01 00:00:00"
        for _, item in ipairs(other.annotations) do
            item.datetime_updated = "2099-01-01 00:00:00"
        end
        t:set("annotations_export_on_closing", nil)
        t:close_book()
        require("util").writeToFile("return " .. require("dump")(other), export)

    else
        local by_word = styles(ui.annotation.annotations)
        t:eq(by_word.river, "wavy_underline", "highlights copied from another device have our style as well")
        t:eq(by_word.dog, "solid_medium", "all of them")
    end
end
