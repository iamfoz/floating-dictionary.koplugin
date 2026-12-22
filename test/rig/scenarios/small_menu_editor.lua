-- Moving or removing a small-menu button goes back to the list, which shows the new order. A menu without any button is
-- not shown, and does not get the default buttons back. What the list does not show, because the plugin that a button is
-- from is missing at the moment, stays where it is.
return function(t)
    local function numbered(menu)
        local rows = {}
        for _, text in ipairs(t:row_texts(menu)) do
            if text:match("^%d%. ") then
                rows[#rows + 1] = text
            end
        end
        return table.concat(rows, ", ")
    end
    local menu = t:open_menu("Floating Dictionary", "Context menu", "Small menu buttons")
    local depth = #menu.item_table_stack
    t:eq(numbered(menu), "1. Highlight, 2. Add Note, 3. Save for review", "the default buttons")

    t:tap_row(menu, "1. Highlight")
    t:tap_row(menu, "Move down")
    t:eq(numbered(menu), "1. Add Note, 2. Highlight, 3. Save for review", "moved down")
    t:eq(#menu.item_table_stack, depth, "one level up again")

    t:tap_row(menu, "3. Save for review")
    t:tap_row(menu, "Remove")
    t:eq(numbered(menu), "1. Add Note, 2. Highlight", "removed")

    t:tap_row(menu, "2. Highlight")
    t:tap_row(menu, "Remove")
    t:tap_row(menu, "1. Add Note")
    t:tap_row(menu, "Remove")
    t:eq(numbered(menu), "", "all of them can be removed")
    t:close_windows()
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(t:card() and not t:small_menu(), "a word that is looked up has the card only")
    t:close_card()
    t:wait(0.6)

    menu = t:open_menu("Floating Dictionary", "Context menu", "Small menu buttons")
    t:tap_row(menu, "Add Note")
    t:eq(numbered(menu), "1. Add Note", "a button that is ticked again is the only one")

    menu:backToUpperMenu()
    t:wait(0.2)
    t:eq(numbered(menu), "", "back leaves the list")
    t:check(t:find_text("Small menu buttons"), "for the Context menu")
    t:close_windows()

    local KEY = "floatingdictionary_smallmenu_buttons"
    t:set(KEY, { "ext:missing", "highlight", "ext:other", "vocabulary" })
    menu = t:open_menu("Floating Dictionary", "Context menu", "Small menu buttons")
    t:eq(numbered(menu), "1. Highlight, 2. Save for review", "missing buttons are not on the list")
    t:tap_row(menu, "1. Highlight")
    t:tap_row(menu, "Move down")
    t:eq(table.concat(t:get(KEY), ", "), "ext:missing, vocabulary, ext:other, highlight", "but keep their places when another is moved")
    t:tap_row(menu, "Translate")
    t:tap_row(menu, "1. Save for review")
    t:tap_row(menu, "Remove")
    t:eq(table.concat(t:get(KEY), ", "), "ext:missing, highlight, ext:other, translate", "added or removed")
end
