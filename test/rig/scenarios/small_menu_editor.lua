-- "Small menu buttons" is a list in which up to five buttons are ticked and put in order. What it does not show, because
-- the plugin that a button is from is missing at the moment, stays where it is.
return function(t)
    local KEY = "floatingdictionary_smallmenu_buttons"
    local function open()
        t:close_windows()
        t:open_menu("Floating Dictionary", "Context menu", "Small menu buttons")
        t:wait(0.3)
    end
    local function saved()
        return table.concat(t:get(KEY) or { "nothing saved" }, ", ")
    end
    local function small_menu()
        t:close_windows()
        t:ui().highlight:clear()
        t:hold(t:word_box("river"))
        t:wait(0.5)
        local labels = {}
        for i, action in ipairs(t:small_menu() and t:small_menu().actions or {}) do
            labels[i] = action.text
        end
        return table.concat(labels, ", ")
    end

    open()
    t:shot("list")
    t:eq(t:sort_state(), "+Highlight, +Add Note, +Save for review, -Fulltext search, -Wikipedia, -Translate",
        "the usual buttons are ticked and come first")
    t:sort_close(true)
    t:eq(saved(), "nothing saved", "✓ without a change saves nothing")
    t:check(t:find_text("Small menu buttons"), "the menu is still open behind the list")

    open()
    t:sort_move("Highlight", 1)
    t:eq(t:sort_state(), "+Add Note, +Highlight, +Save for review, -Fulltext search, -Wikipedia, -Translate", "one place down")
    t:sort_tick("Save for review")
    t:sort_close(true)
    t:eq(saved(), "sm_add_note, highlight", "the ticked ones are saved in their order")
    t:eq(small_menu(), "Note, Highlight", "and are in the small menu")

    -- ✕ forgets
    open()
    t:eq(t:sort_state(), "+Add Note, +Highlight, -Fulltext search, -Wikipedia, -Save for review, -Translate", "the ticked ones come first again")
    t:sort_tick("Add Note")
    t:sort_close(false)
    t:eq(saved(), "sm_add_note, highlight", "✕ keeps things as they were")

    -- not more than five
    open()
    for _, name in ipairs({ "Fulltext search", "Wikipedia", "Save for review", "Translate" }) do
        t:sort_tick(name)
    end
    t:check(t:find_text("^Maximum of 5 buttons"), "the sixth is refused, and the reader is told why")
    t:sort_close(true)
    t:eq(saved(), "sm_add_note, highlight, search_book, wikipedia, vocabulary", "five are saved")
    t:eq(small_menu(), "Note, Highlight, Search, Wiki, Save", "five are shown")

    -- a button that is not there at the moment
    t:set(KEY, { "ext:missing", "highlight", "ext:other", "vocabulary", "sm_add_note", "wikipedia", "translate" })
    t:eq(small_menu(), "Highlight, Save, Note, Wiki, Translate", "missing buttons do not count")
    open()
    t:sort_move("Highlight", 1)
    t:sort_tick("Wikipedia")
    t:sort_close(true)
    t:eq(saved(), "ext:missing, vocabulary, ext:other, highlight, sm_add_note, translate", "missing buttons keep their places")

    -- none at all
    open()
    for _, name in ipairs({ "Save for review", "Highlight", "Add Note", "Translate" }) do
        t:sort_tick(name)
    end
    t:sort_close(true)
    t:eq(saved(), "ext:missing, ext:other", "none is ticked")
    t:eq(small_menu(), "", "then there is no small menu, instead of the usual buttons")
    t:check(t:card(), "only the card")
    t:set(KEY, {})
    t:eq(small_menu(), "", "nor is there one after an empty list was saved")
    open()
    t:check(not t:sort_state():find("+", 1, true), "and the list does not claim otherwise: " .. t:sort_state())
end
