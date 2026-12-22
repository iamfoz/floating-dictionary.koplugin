-- "Buttons shown in preview": the buttons of the card are moved and hidden one by one. A button of another plugin that is not
-- there at the moment keeps its place.
return function(t)
    local KEY = "floatingdictionary_actions_order"
    local menu
    local function open()
        t:close_windows()
        menu = t:open_menu("Floating Dictionary", "Context menu", "Buttons shown in preview")
    end
    local function numbered()
        local rows = {}
        for _, text in ipairs(t:row_texts(menu)) do
            rows[#rows + 1] = text:match("^%d%. (.*)")
        end
        return table.concat(rows, ", ")
    end

    open()
    t:eq(numbered(), "Previous result (shown), Highlight (shown), Fulltext search (shown), Wikipedia (shown), Save for review (shown), "
        .. "Translate (shown), Next result (shown)", "the buttons of the card")
    t:set(KEY, { "ext:missing", "nav_prev", "highlight", "search_book", "ext:other", "wikipedia", "vocabulary", "translate", "nav_next" })
    open()
    t:tap_row(menu, "3. Fulltext search")
    t:tap_row(menu, "Move up: Fulltext search")
    t:tap_row(menu, "Hide: Fulltext search")
    t:eq(numbered(), "Previous result (shown), Fulltext search (hidden), Highlight (shown), Wikipedia (shown), Save for review (shown), "
        .. "Translate (shown), Next result (shown)", "moved and hidden")
    local kept = {}
    for i, id in ipairs(t:get(KEY)) do
        if id == "ext:missing" or id == "ext:other" then
            kept[#kept + 1] = id .. " " .. i
        end
    end
    t:eq(table.concat(kept, ", "), "ext:missing 1, ext:other 5", "the places of buttons that are missing at the moment")
end
