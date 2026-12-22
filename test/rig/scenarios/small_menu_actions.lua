--@variants classic kobo kindle
-- What the buttons of the small menu do, with the card still open beside it.
return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local ui = t:ui()
    local river = t:word_box("river")
    local function look_up()
        t:hold(river)
        t:wait_for(function() return t:small_menu() end)
        t:wait(0.2)
    end
    local function tap_in_menu(id)
        for i, action in ipairs(t:small_menu().actions) do
            if action.id == id then
                t:tap(t:small_menu().buttons[i].dimen)
                t:wait(0.4)
                return
            end
        end
        t:check(false, "the small menu has no button " .. id)
    end

    look_up()
    t:shot("start")
    t:check(not t:action_button("highlight").disabled, "the word can be highlighted")
    tap_in_menu("highlight")
    t:shot("highlighted")
    t:eq(#ui.annotation.annotations, 1, "Highlight in the small menu does that")
    t:check(t:card() and not t:small_menu() and t:n_windows() == 2, "the card stays for the reader to read on")
    t:check(t:action_button("highlight").disabled, "its own Highlight has nothing left to do")
    t:tap_action("highlight")
    t:check(t:card() and #ui.annotation.annotations == 1, "and does nothing")
    t:tap_action("nav_next")
    t:wait(0.3)
    local button = t:action_button("highlight")
    t:check(not button or button.disabled, "also on the next entry")
    t:tap_action("vocabulary")
    t:check(t:saved_words().river.context:find("^The river ran past"), "the word can still be saved with its sentence")
    t:close_card()
    t:check(t:n_windows() == 1 and not ui.highlight.selected_text, "the card closes as usual")
    ui.annotation.annotations[1] = nil

    look_up()
    tap_in_menu("sm_add_note")
    t:shot("note")
    t:check(t:top().getInputText, "Note asks for the note")
    t:eq(#ui.annotation.annotations, 1, "about the new highlight")
    t:top():setInputText("A note")
    t:tap_text("^Save$")
    t:wait(0.4)
    t:eq(ui.annotation.annotations[1].note, "A note", "it is saved with it")
    t:check(t:card() and t:n_windows() == 2 and t:action_button("highlight").disabled, "then the card is there again")
    t:close_card()
    t:check(t:n_windows() == 1 and not ui.highlight.selected_text, "and closes as usual")
end
