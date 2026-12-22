-- "Button texts and icons" has a row for each button of the card, which leads to the reader's own text and icon for it.
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "ext:rig_one" } }
return function(t)
    local ui = t:ui()
    ui.dictionary:addToDictButtons({ id = "rig_one", menu_text = "First of all", text = "One", callback = function() end })
    local menu
    local function open(...)
        t:close_windows()
        menu = t:open_menu("Floating Dictionary", "Context menu", "Button texts and icons", ...)
        t:wait(0.2)
    end
    local function write(row, text)
        t:tap_row(menu, row)
        t:wait(0.3)
        t:top():setInputText(text)
        t:tap_text("^Save$", 1)
        t:wait(0.3)
    end
    local function rows()
        return table.concat(t:row_texts(menu), "\n")
    end
    local function look_up()
        t:close_windows()
        ui.highlight:clear()
        t:hold(t:word_box("river"))
        t:wait(0.5)
    end

    open()
    t:eq(rows(), "Previous result\nHighlight\nFulltext search\nWikipedia\nSave for review\nTranslate\nFirst of all\nNext result", "all buttons have a row")

    open("Highlight")
    t:eq(rows(), "Text: Highlight\nIcon: none", "the usual look")
    write("Text:", "Mark")
    t:eq(t:row_texts(menu)[1], "Text: Mark", "the row shows the new text")
    menu:backToUpperMenu()
    t:wait(0.2)
    t:check(rows():find("Highlight: Mark", 1, true), "so does the row of the button: " .. rows():gsub("\n", " | "))
    look_up()
    t:check(t:action_button("highlight").text == "Mark", "and the card")
    t:check(t:find_text("^Highlight$"), "the small menu has its usual text")

    -- icons have names, whatever their files are called
    open("Highlight", "Icon:")
    local names = rows()
    t:shot("icons")
    t:check(names:find("^None %(use text%)\n") and names:find("\nMagnifying glass", 1, true) and names:find("\nHighlighter", 1, true),
        "the icons have names: " .. names:gsub("\n", " | "))
    t:check(not names:find("LUPA", 1, true) and not names:find("svg", 1, true), "instead of those of their files")
    t:tap_row(menu, "Highlighter")
    menu:backToUpperMenu()
    t:wait(0.2)
    t:eq(rows(), "Text: Mark\nIcon: Highlighter", "the icon is chosen, the text is kept")
    t:check(not menu.item_table[1].enabled_func(), "and greyed out, because the icon takes its place")
    look_up()
    local button = t:action_button("highlight")
    t:check(button.icon_file and button.icon_file:find("RESALTADOR.svg", 1, true) and not button.text, "the card has the icon")
    t:shot("card")

    -- an arrow
    open("Next result", "Icon:")
    t:tap_row(menu, "Box")
    look_up()
    t:check((t:action_button("nav_next").icon_file or ""):find("CAJA.svg", 1, true), "an arrow can look different, too")
    open("Next result", "Icon:")
    t:tap_row(menu, "None (use text)")
    look_up()
    t:eq(t:action_button("nav_next").icon, "chevron.right", "without an icon it is an arrow again")

    -- a button of another plugin has a text for the card and one for the small menu
    open("First of all")
    t:eq(rows(), "Text: One\nIcon: none\nText in the small menu: One", "it starts with its own text")
    write("Text in the small menu", "1st")
    look_up()
    t:check(t:find_text("^1st$") and t:action_button("ext:rig_one").text == "One", "the text for the small menu goes only for that")
    open("First of all")
    t:tap_row(menu, "Text in the small menu")
    t:wait(0.3)
    t:tap_text("^Reset to default$")
    t:wait(0.3)
    t:eq(t:row_texts(menu)[3], "Text in the small menu: One", "and can be reset")
end
