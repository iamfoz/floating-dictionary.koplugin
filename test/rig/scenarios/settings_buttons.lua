-- "Buttons shown in preview" is a list in which the buttons of the card are ticked and put in order, the arrows and those of
-- other plugins among them. The latter have a list of their own as well.
return function(t)
    local ui = t:ui()
    ui.dictionary:addToDictButtons({ id = "rig_one", text = "One", callback = function() end })
    ui.dictionary:addToDictButtons({ id = "rig_two", text = "Two", callback = function() end })

    local menu
    local function open(...)
        t:close_windows()
        menu = t:open_menu("Floating Dictionary", "Context menu", ...)
        t:wait(0.3)
    end
    local function on_card()
        t:close_windows()
        ui.highlight:clear()
        t:hold(t:word_box("river"))
        t:wait(0.5)
        local ids = {}
        for _, row in ipairs(t:card().button_rows) do
            for _, button in ipairs(row.buttons) do
                ids[#ids + 1] = button.id
            end
        end
        return table.concat(ids, ", ")
    end

    t:eq(on_card(), "nav_prev, highlight, search_book, wikipedia, vocabulary, translate, ext:rig_one, ext:rig_two, nav_next", "everything is shown at first")

    open("Buttons shown in preview")
    t:eq(t:sort_state(), "+Previous result, +Highlight, +Fulltext search, +Wikipedia, +Save for review, +Translate, +One, +Two, "
        .. "+Next result", "the list has them all")
    t:sort_tick("Wikipedia")
    t:check(t:sort_close(false), "after a tick, KOReader asks before it forgets the changes")
    t:eq(t:get("floatingdictionary_visible_actions"), nil, "✕ saves nothing")
    open("Buttons shown in preview")
    t:sort_tick("Wikipedia")
    t:sort_move("Translate", -4)
    t:shot("list")
    t:sort_close(true)
    t:eq(on_card(), "nav_prev, translate, highlight, search_book, vocabulary, ext:rig_one, ext:rig_two, nav_next", "✓ keeps the changes, and the card has them")
    open("Buttons shown in preview")
    t:eq(t:sort_state(), "+Previous result, +Translate, +Highlight, +Fulltext search, -Wikipedia, +Save for review, +One, +Two, "
        .. "+Next result", "a hidden button keeps its place in the list")

    open("Other plugins", "Buttons from other plugins")
    t:eq(t:sort_state(), "+One, +Two", "the buttons of other plugins have a list of their own")
    t:sort_tick("One")
    t:sort_move("Two", -1)
    t:sort_close(true)
    t:eq(on_card(), "nav_prev, translate, highlight, search_book, vocabulary, ext:rig_two, nav_next", "which goes for the card, too")

    -- the switch for all buttons of other plugins
    open("Other plugins")
    t:check(menu.item_table[2].enabled_func(), "the list can be opened")
    t:tap_row(menu, "Show buttons from other plugins")
    t:check(not menu.item_table[2].enabled_func(), "but not while all of them are switched off")
    open("Buttons shown in preview")
    t:check(not t:sort_state():find("Two", 1, true), "nor are they in the list of all buttons then")
    t:eq(on_card(), "nav_prev, translate, highlight, search_book, vocabulary, nav_next", "none is on the card then")

    -- the arrows
    open("Buttons shown in preview")
    t:sort_tick("Previous result")
    t:sort_move("Next result", -5)
    t:sort_close(true)
    t:eq(on_card(), "nav_next, translate, highlight, search_book, vocabulary", "one arrow is hidden, and the other one is moved")
    open("Buttons shown in preview")
    t:sort_tick("Next result")
    t:sort_close(true)
    t:eq(on_card(), "translate, highlight, search_book, vocabulary", "without arrows")
    local counter = t:card_counter()
    t:card():onNextDictionary()
    t:wait(0.3)
    t:check(t:card_counter() ~= counter, "a swipe still leads to the next entry")

    -- what a reader has chosen in version 6.2.4 is kept
    t:set("floatingdictionary_visible_actions", { nav_prev = false, translate = false })
    t:set("floatingdictionary_actions_order", { "nav_prev", "highlight", "nav_next", "search_book", "wikipedia", "vocabulary", "translate" })
    t:set("floatingdictionary_action_custom_labels", { nav_next = "More" })
    t:eq(on_card(), "highlight, nav_next, search_book, wikipedia, vocabulary", "as an earlier version saved them")
    t:check(t:find_text("^More$"), "with the text of the reader")
    open("Buttons shown in preview")
    t:eq(t:sort_state(), "-Previous result, +Highlight, +Next result, +Fulltext search, +Wikipedia, +Save for review, -Translate",
        "and so they are in the list")

    -- the button of another plugin between two of the card's own
    t:plugin():setShowExternalButtonsEnabled(true)
    open("Buttons shown in preview")
    t:sort_move("Two", 2)
    t:sort_close(true)
    t:eq(on_card(), "highlight, nav_next, search_book, ext:rig_two, wikipedia, vocabulary", "it can stand anywhere on the card")

    -- a button of a plugin that is missing at the moment, because it is switched off or only has one for certain words
    local ORDER = "floatingdictionary_actions_order"
    t:close_windows()
    t:set("floatingdictionary_visible_actions", {})
    t:set(ORDER, { "highlight", "ext:missing", "wikipedia", "translate", "search_book", "vocabulary", "nav_prev", "nav_next" })
    open("Buttons shown in preview")
    t:check(not t:sort_state():find("missing", 1, true), "it is not in the list")
    t:sort_move("Highlight", 1)
    t:sort_close(true)
    local ids = {}
    for _, id in ipairs(t:get(ORDER)) do
        if id == "ext:missing" or not id:find("^ext:") then -- the others are there as well
            table.insert(ids, id)
        end
    end
    t:eq(table.concat(ids, ", "), "wikipedia, ext:missing, highlight, translate, search_book, vocabulary, nav_prev, nav_next",
        "but keeps its place while others are moved")
end
