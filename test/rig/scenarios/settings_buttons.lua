-- "Buttons shown in preview" and "Other plugins": the buttons of the card are moved and hidden one by one. A button of
-- another plugin that is not there at the moment keeps its place.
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

    -- The button of another plugin can stand between the card's own buttons. The number in the list is its place on the card.
    t:set(KEY, nil)
    t:set("floatingdictionary_visible_actions", { search_book = false })
    for _, name in ipairs({ "One", "Two" }) do
        t:ui().dictionary:addToDictButtons({ id = "rig_" .. name:lower(), text = name, callback = function() end })
    end
    local function places()
        local rows = {}
        for _, text in ipairs(t:row_texts(menu)) do
            rows[#rows + 1] = text:match("^%d+%. .*")
        end
        return table.concat(rows, ", ")
    end
    local function on_card()
        t:close_windows()
        t:hold(t:word_box("river"))
        t:wait(0.5)
        local ids = {}
        for i, action in ipairs(t:card().actions) do
            ids[i] = action.id
        end
        t:close_card()
        return table.concat(ids, " ")
    end
    t:eq(on_card(), "nav_prev highlight wikipedia vocabulary translate ext:rig_one ext:rig_two nav_next",
        "the buttons of other plugins come last, before the arrow")
    menu = t:open_menu("Floating Dictionary", "Context menu", "Other plugins")
    -- Vocabulary Builder has two buttons for its quiz.
    t:eq(places(), "6. Forgot (shown), 7. Got it (shown), 8. One (shown), 9. Two (shown)", "their places")
    t:tap_row(menu, "8. One")
    for i = 7, 1, -1 do
        t:tap_row(menu, "Move up: One")
        t:check(places():find(i .. ". One (shown)", 1, true), "up to place " .. i)
    end
    t:tap_row(menu, "Move up: One")
    t:eq(places(), "1. One (shown), 7. Forgot (shown), 8. Got it (shown), 9. Two (shown)", "and no further")
    t:tap_row(menu, "Move down: One")
    t:tap_row(menu, "Move down: One")
    t:eq(on_card(), "nav_prev highlight ext:rig_one wikipedia vocabulary translate ext:rig_two nav_next",
        "on the card, it is between two of the card's own buttons")
end
