--@settings { ["floatingdictionary_show_external_buttons"] = true }
--@variants highlight wikipedia vocabulary translate search_book other_plugin
-- Every button of the card works on the word that the card is about, and ends the look-up without a trace: a window or a
-- selection left behind would make the next tap on the page look the word up again.
return function(t)
    local ui, action = t:ui(), t.variant
    local done_with
    local NetworkMgr = require("ui/network/manager")
    NetworkMgr.runWhenOnline = function(_, callback) callback() end
    NetworkMgr.willRerunWhenOnline = function() return false end
    require("ui/translator").showTranslation = function(_, text) done_with = text end
    local Wikipedia = require("ui/wikipedia")
    Wikipedia.searchAndGetIntros = function(_, text)
        done_with = text
        return { { title = "An article", extract = "About " .. text .. ".", length = 2000, index = 0 } }
    end
    ui.dictionary:addToDictButtons({
        id = "other_plugin",
        text = "Other plugin",
        callback = function(window) done_with = window.word end,
    })
    local save = t:plugin().addSelectionToWordReview
    t:plugin().addSelectionToWordReview = function(self, word, ...)
        done_with = word
        return save(self, word, ...)
    end

    local function run(word)
        done_with = nil
        t:tap_action(action == "other_plugin" and "ext:other_plugin" or action)
        t:wait(0.4)
        if action == "highlight" then
            done_with = ui.annotation.annotations[1] and ui.annotation.annotations[1].text
            ui.annotation.annotations = {}
        elseif action == "search_book" then
            local dialog = t:top()
            done_with = dialog.getInputText and dialog:getInputText()
        end
        t:eq(done_with, word, action .. ": is about the card's word")
        for _ = 1, 6 do
            if t:n_windows() > 1 then
                t:key("Back")
                t:wait(0.4)
            end
        end
        t:wait_for(function() return t:n_windows() == 1 end) -- messages go away by themselves
        t:eq(t:n_windows(), 1, action .. ": nothing is left open")
        t:tap(1000, 700)
        t:eq(t:n_windows(), 1, action .. ": the next page turn opens nothing")
        t:wait_for(function() return not ui.highlight.selected_text end) -- another plugin gets some time to use it
        t:check(not ui.highlight.selected_text and not ui.highlight.hold_pos, action .. ": nothing is left selected")
        t:key("RPgBack")
        t:wait(0.3)
    end

    t:hold(t:word_box("light"))
    t:wait(0.4)
    run("light")

    if action == "highlight" then
        t:event("LookupWord", "river")
        t:wait(0.4)
        local button = t:action_button("highlight")
        t:check(button and button.disabled, "nothing to highlight after a typed look-up")
        t:tap(button.dimen)
        t:wait(0.4)
        t:check(t:card() and #ui.annotation.annotations == 0, "so the button does nothing")
        t:key("Back")
        t:wait(0.4)
    end

    t:hold(t:word_box("rivers"))
    t:wait(0.4)
    t:tap(t:link_box())
    t:wait(0.4)
    t:eq(t:card_word(), "stream", "a word is opened from the definition")
    run(action == "highlight" and "rivers" or "stream") -- only the book can be highlighted
    if action == "vocabulary" then
        local stream = t:saved_words().stream or {}
        t:check(stream.word and not stream.context, "the book's sentence is not saved with another word")
    end
end
