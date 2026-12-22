-- KOReader's own menu for several words has a button that saves them for review, with their sentence. It is only there for
-- those who save words at all.
--@variants epub pdf
--@book rig.pdf
return function(t)
    local ui = t:ui()
    local from, to, phrase, sentence = "old", "mill", "old mill", "The river ran past the old mill, and a small stream joined the river near the bridge."
    if t.variant == "epub" then
        ui:switchDocument(os.getenv("KO_HOME") .. "/books/rig.epub")
        t:wait(1)
        ui = t:ui()
        from, to, phrase = "apple", "tree", "apple tree"
        sentence = "The river ran past the old apple tree, and a small stream joined the river near the well-known café."
    end
    local plugin = t:plugin()
    local function select(a, b)
        local last = t:word_box(b or to)
        t:hold_drag(t:word_box(a or from), { x = last.x + last.w - 3, y = last.y + last.h / 2 })
        t:wait(0.4)
        t:check(t:find_text("^Add note$"), "KOReader's menu is open")
    end

    select()
    t:shot("menu")
    t:check(t:tap_text("^Save for review$"), "it has the button")
    t:wait(0.4)
    t:shot("saved")
    t:check(t:find_text("^Saved ✓$"), "a message says that it is saved")
    t:check(not ui.highlight.selected_text and not ui.highlight.highlight_dialog, "the menu is closed, and nothing is left selected")
    local entry = t:saved_words()[phrase]
    t:check(entry, "the words are saved without the comma behind them")
    t:eq(entry and entry.word, phrase, "as they are in the book")
    t:eq(entry and entry.context, sentence, "with their sentence")
    t:wait_for(function() return t:n_windows() == 1 end)

    select()
    t:check(t:tap_text("^Saved ✓$"), "the next time the button says that they are saved")
    t:wait(0.4)
    t:check(t:find_text("^Vocabulary Builder keeps the word until you delete it there%.$"), "and takes them out again, as far as possible")
    t:eq(t:saved_words()[phrase], nil, "which is true")
    t:wait_for(function() return t:n_windows() == 1 end)
    t:set("floatingdictionary_save_destination", "word_review")
    plugin.sent_to_vocab_builder = {} -- as after the next start
    for _, step in ipairs({ { "Save for review", "^Saved ✓$" }, { "Saved ✓", "^No longer saved%.$" } }) do
        select()
        t:tap_text("^" .. step[1] .. "$")
        t:wait(0.4)
        t:check(t:find_text(step[2]), step[1] .. ", without Vocabulary Builder")
        t:wait_for(function() return t:n_windows() == 1 end)
    end

    -- on the list from before
    select()
    t:tap_text("^Save for review$")
    t:wait_for(function() return t:n_windows() == 1 end)
    plugin.saves = {} -- as after another look-up
    for _, step in ipairs({ { "Save for review", "^Saved ✓$" }, { "Saved ✓", "^It stays on your list, as it was before%.$" } }) do
        select()
        t:tap_text("^" .. step[1] .. "$")
        t:wait(0.4)
        t:check(t:find_text(step[2]) and not t:find_text("^No longer saved%.$"), step[1] .. ": the message is true")
        t:check(t:saved_words()[phrase], "the words are on the list")
        t:wait_for(function() return t:n_windows() == 1 end)
    end

    -- taken out in another place
    select()
    t:tap_text("^Save for review$")
    t:wait(0.4)
    t:check(t:saved_words()[phrase], "they can be saved again")
    t:wait_for(function() return t:n_windows() == 1 end)
    t:module("WordStore").removeAll() -- as in the list of the words
    select()
    t:check(t:find_text("^Save for review$"), "the button knows if the list does not have them any more")
    t:close_windows()
    ui.highlight:clear()

    -- a highlight that is there already
    select()
    t:tap_text("^Highlight$")
    t:wait(0.4)
    t:tap(t:word_box(from))
    t:wait(0.4)
    t:tap_text("^…$")
    t:wait(0.4)
    t:check(t:tap_text("^Save for review$"), "the menu of a highlight has the button as well")
    t:wait(0.4)
    t:check(t:saved_words()[phrase], "and it works")
    t:eq(#ui.annotation.annotations, 1, "the highlight stays")
    t:check(not ui.highlight.selected_text, "and is not left selected")
    t:close_windows()
    t:wait_for(function() return t:n_windows() == 1 end)

    -- Nobody learns a paragraph by heart.
    local words = t.variant == "epub" and { "river", "dog" } or { "river", "table" }
    select(words[1], words[2])
    t:check(not t:find_text("^Save for review$"), "it is not there for a paragraph")
    t:shot("paragraph")
    t:close_windows()
    ui.highlight:clear()

    -- those who have taken the button away
    plugin:setActionVisible("vocabulary", false)
    select()
    t:check(t:find_text("^Saved ✓$"), "as long as the small menu has it, this menu does, too")
    t:close_windows()
    ui.highlight:clear()
    t:set("floatingdictionary_smallmenu_buttons", { "highlight" })
    select()
    t:check(not t:find_text("^Save for review$") and not t:find_text("^Saved ✓$"), "but not when it is nowhere else")
    t:close_windows()
    ui.highlight:clear()
end
