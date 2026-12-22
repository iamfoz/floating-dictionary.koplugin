-- The button of a plugin that is missing at the moment, because it is switched off or only has a button for certain words,
-- keeps its place among the buttons of the card while others are moved.
return function(t)
    local KEY = "floatingdictionary_actions_order"
    local function saved()
        local ids = {}
        for _, id in ipairs(t:get(KEY)) do
            if id == "ext:missing" or not id:find("^ext:") then -- Vocabulary Builder has buttons as well
                table.insert(ids, id)
            end
        end
        return table.concat(ids, ", ")
    end
    t:set(KEY, { "highlight", "ext:missing", "wikipedia", "translate", "search_book", "vocabulary", "nav_prev", "nav_next" })
    local menu = t:open_menu("Floating Dictionary", "Context menu", "Buttons shown in preview")
    t:check(not table.concat(t:row_texts(menu), "\n"):find("missing", 1, true), "it is not on the list")
    t:tap_row(menu, "Move down: Highlight")
    t:eq(saved(), "ext:missing, wikipedia, highlight, translate, search_book, vocabulary, nav_prev, nav_next", "another button is moved past it")
    t:tap_row(menu, "Move up: Highlight")
    t:eq(saved(), "ext:missing, highlight, wikipedia, translate, search_book, vocabulary, nav_prev, nav_next", "and back by one place on the list")
end
