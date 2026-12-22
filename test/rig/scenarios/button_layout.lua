-- "Test button layout" in KOReader's dictionary settings (since v2026.07) shows its own window with an example.
return function(t)
    local ui = t:ui()
    local items = {}
    ui.dictionary:addToMainMenu(items)
    local function find(list, text, depth)
        for _, item in ipairs(list or {}) do
            if (item.text or item.text_func and item.text_func()) == text then
                return item
            end
            local found = depth < 5 and find(item.sub_item_table or item.sub_item_table_func and item.sub_item_table_func(), text, depth + 1)
            if found then
                return found
            end
        end
    end
    local item
    for _, top in pairs(items) do
        item = item or find({ top }, "Test button layout", 0)
    end
    if not t:check(item, "KOReader has that menu entry") then
        return
    end
    t:hold(t:word_box("river"))
    t:wait(0.3)
    t:check(t:card() and t:small_menu(), "the card and the small menu for a word")
    t:close_card()
    item.callback()
    t:wait(0.6)
    t:check(not t:card() and t:find_text("^Wikipedia$") and t:find_text("^Close$"), "KOReader's own window opens, with its buttons")
    t:check(not t:small_menu(), "without the small menu")
end
