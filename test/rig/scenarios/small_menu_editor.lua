-- Moving or removing a small-menu button goes back to the list, which shows the new order.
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

    menu:backToUpperMenu()
    t:wait(0.2)
    t:eq(numbered(menu), "", "back leaves the list")
    t:check(t:find_text("Small menu buttons"), "for the Context menu")
end
