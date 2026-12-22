-- "Highlight styles" holds everything of KOReader's own "Highlights" menu, in any language. A tap on the
-- mark of a style picks it, a tap on its name opens its settings, a long press makes it the default.
--@variants en es
--@runs 2
--@settings { language = os.getenv('FD_VARIANT') }
--@settings { floatingdictionary_language = 'en' }
--@settings { floatingdictionary_fancy_highlight_thickness = { grid = 12, diagonal = 2, wavy_underline = 5, crosshatch = 1 } }
--@settings { floatingdictionary_underline_darkness = { grid = 1, diagonal = 0.75, plain_underline = 1, fine_underline = 0 } }
return function(t)
    local ui = t:ui()
    local KO_ = require("gettext")
    local highlight = ui.view.highlight

    local function open(...)
        return t:open_menu("Floating Dictionary", "Appearance", "Highlight styles", ...)
    end
    local function row(menu, label)
        for i, text in ipairs(t:row_texts(menu)) do
            if text:find(label, 1, true) then
                return menu.item_table[i], text
            end
        end
    end
    -- Taps the up or down arrow of the number window, then "Set".
    local function set_number(arrow, times)
        for _ = 1, times do
            t:tap_text(arrow)
        end
        t:tap_text("^Set$")
        t:wait(0.2)
    end

    if t.run == 2 then
        -- after a restart
        t:eq(highlight.saved_drawer, "grid", "the style picked for this book is still there")
        t:check(select(2, row(open("Grid"), "Thickness")) == "Thickness: 10 px", "and so is its thickness")
        t:close_windows()
        ui:switchDocument(os.getenv("KO_HOME") .. "/books/second.epub")
        t:wait(1.5)
        t:eq(t:ui().view.highlight.saved_drawer, "diagonal", "a new book starts with the default style")
        return
    end

    -- What an earlier version saved.
    t:check(select(2, row(open("Grid"), "Darkness")) == "Darkness: 40 %", "an old default gives way to the new one")
    t:check(select(2, row(open("Grid"), "Thickness")) == "Thickness: 12 px", "a thickness the user picked stays")
    t:check(select(2, row(open("Wavy underline"), "Thickness")) == "Thickness: 5 px", "whatever the style")
    t:check(select(2, row(open("Diagonal"), "Darkness")) == "Darkness: 75 %", "and so does a darkness that was typed in")
    t:check(select(2, row(open("Fine underline"), "Darkness")) == "Darkness: 0 %", "or one that hides the line")
    t:eq(t:get("floatingdictionary_underline_darkness"), nil, "the old settings are gone")
    t:close_windows()

    -- All of KOReader's own rows can be reached.
    local menu = open("Colour, note marker and more")
    local texts = table.concat(t:row_texts(menu), "\n")
    for _, text in ipairs{ "Highlight color: %1", "Gray highlight opacity: %1", "Note marker: %1" } do
        local beginning = KO_(text):match("^(.-)%%1")
        t:check(texts:find(beginning, 1, true), "the menu has a row for " .. beginning)
    end
    t:shot("more")
    local line_height = row(menu, KO_("Highlight line height: %1\xE2\x80\xAF%"):match("^(.-)%%1"))
    for style, is_enabled in pairs({ lighten = true, solid_medium = true, grid = true, wavy_underline = false }) do
        highlight.saved_drawer = style
        t:eq(line_height.enabled_func(), is_enabled, "can the line height be changed for " .. style .. "?")
    end
    highlight.saved_drawer = "lighten"
    menu:backToUpperMenu()
    t:wait(0.2)
    t:check(row(menu, KO_("Apply current style and color to all highlights")), "the menu can apply a style to all highlights")
    t:shot("styles")

    -- Picking a style: the mark in front of the name.
    t:check(highlight.saved_drawer ~= "grid", "another style is in use")
    local box = t:row_box(menu, "Grid")
    t:tap(box.x + 20, box.y + box.h / 2)
    t:eq(highlight.saved_drawer, "grid", "a tap on the mark picks the style")
    t:check(row(menu, "Grid"), "and the list of styles stays open")
    t:tap_row(menu, "Grid")
    t:check(row(menu, "Use this style").checked_func(), "a tap on the name opens its settings")
    t:shot("grid")

    -- Its settings.
    t:tap_row(menu, "Thickness")
    t:shot("thickness")
    set_number("▼", 2)
    t:eq(select(2, row(menu, "Thickness")), "Thickness: 10 px", "the thickness is changed")
    t:tap_row(menu, "Darkness")
    set_number("▲", 2)
    t:eq(select(2, row(menu, "Darkness")), "Darkness: 60 %", "the darkness is changed")
    t:eq(t:get("floatingdictionary_highlight_darkness").grid, 0.6, "and saved")
    t:tap_row(menu, "Darkness")
    set_number("▼", 2)
    t:eq(t:get("floatingdictionary_highlight_darkness").grid, nil, "a default is not saved")
    menu:backToUpperMenu()
    t:wait(0.2)

    -- The default for new books. KOReader itself is given a style that it knows.
    t:hold(t:row_box(menu, "Diagonal"))
    t:eq(select(2, row(menu, "Diagonal")), "Diagonal   ★", "a long press marks the default style")
    t:eq(select(2, row(menu, KO_("Lighten"))), KO_("Lighten"), "and no other style has a star")
    t:eq(t:get("highlight_drawing_style"), "lighten", "KOReader's own setting holds a style it knows")
    t:eq(highlight.saved_drawer, "grid", "the open book keeps its style")
    t:close_windows()

    -- The language of the plugin.
    t:open_menu("Floating Dictionary", "Appearance", "Language", "Português (Brasil)")
    local names = {}
    for _, style in ipairs(require("apps/reader/modules/readerhighlight").getHighlightStyles()) do
        names[style[2]] = style[1]
    end
    t:eq(names.grid, "Grade", "KOReader's style windows use the new language at once")
    t:set("floatingdictionary_language", "en")
    t:close_book()
end
