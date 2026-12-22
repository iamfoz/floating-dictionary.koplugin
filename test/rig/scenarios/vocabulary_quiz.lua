--@variants classic kobo kindle
-- A word tapped in the list of KOReader's Vocabulary Builder opens the card, with the answers to its question: "Forgot"
-- and "Got it". They are for this look-up only.
local DataStorage = require("datastorage")
local SQ3 = require("lua-ljsqlite3/init")

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    t:hold(t:word_box("river"))
    t:wait(0.3)
    t:tap_action("vocabulary")
    t:check(not t:find_text("^Got it$"), "a normal look-up asks nothing")
    t:close_windows()
    t:ui().highlight:clear()

    local function database(query)
        local db = SQ3.open(DataStorage:getSettingsDir() .. "/vocabulary_builder.sqlite3")
        local rows = db:exec(query)
        db:close()
        return rows
    end
    database("UPDATE vocabulary SET due_time = 1")
    local function reviews()
        return tonumber(database("SELECT review_count FROM vocabulary WHERE word = 'river'")[1][1])
    end

    t:event("ShowVocabBuilder")
    t:wait(0.5)
    t:tap_text("^river$")
    t:wait(0.6)
    t:shot("question")
    t:eq(t:card_word(), "river", "the card opens over the list")
    local card = t:card()
    local forgot, got_it = card.buttons["ext:forgot"], card.buttons["ext:got_it"]
    t:check(forgot and got_it, "with the two answers")
    t:check(forgot.dimen.y == got_it.dimen.y and got_it.dimen.x ~= forgot.dimen.x, "beside each other")
    t:check(got_it.dimen.x + got_it.dimen.w <= card.container.dimen.x + card.container.dimen.w, "on the card")
    for id, button in pairs(card.buttons) do
        t:check(button == forgot or button == got_it or button.dimen.y > got_it.dimen.y or t.variant == "kindle" and button.dimen.y < forgot.dimen.y - 100,
            "in a row above the others: " .. id)
    end
    local before = reviews()
    t:tap(got_it.dimen)
    t:wait(0.6)
    t:check(not t:card(), "an answer closes the card")
    t:event("Close")
    t:close_windows()
    t:eq(reviews(), before + 1, "and Vocabulary Builder has it")

    local rows = table.concat(t:row_texts(t:open_menu("Floating Dictionary", "Context menu", "Other plugins")), "\n")
    t:check(not rows:find("Got it", 1, true) and not rows:find("Forgot", 1, true), "the settings do not list them")
end
