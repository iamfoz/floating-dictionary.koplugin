-- The Assistant plugin reads the selection in the book while it works. So the word stays selected until its answer has
-- been closed, or for as long as the card stays open beside it.
return function(t)
    local UIManager = require("ui/uimanager")
    local Answer = require("ui/widget/infomessage"):extend({ text = "An answer" })
    function Answer:onCloseWidget() end
    package.loaded["assistant_viewer"] = Answer
    local sees
    t:ui().dictionary:addToDictButtons({
        id = "assistant_dictionary",
        text = "Assistant",
        callback = function()
            UIManager:scheduleIn(3, function() -- longer than we would wait for the window of any other plugin
                sees = t:ui().highlight.selected_text and t:ui().highlight.selected_text.text
                UIManager:show(Answer:new())
            end)
        end,
    })
    t:set("floatingdictionary_smallmenu_buttons", { "highlight", "ext:assistant_dictionary" })
    local river = t:word_box("river")
    local function wait_for_answer()
        sees = nil
        t:wait_for(function() return sees end)
        t:wait(0.2)
        t:eq(sees, "river", "it can read the selection")
        t:check(t:top().text == "An answer" and t:is_marked(river), "the word stays marked while its answer is open")
        UIManager:close(t:top())
        t:wait(0.3)
    end

    t:hold(river)
    t:wait(0.6)
    t:tap_action("ext:assistant_dictionary")
    t:eq(t:n_windows(), 1, "its button closes the card and the small menu")
    wait_for_answer()
    t:check(not t:is_marked(river) and not t:ui().highlight.selected_text, "closing the answer ends the look-up")

    t:hold(river)
    t:wait(0.6)
    local button
    for i, action in ipairs(t:small_menu().actions) do
        button = action.text == "Assistant" and t:small_menu().buttons[i] or button
    end
    t:tap(button.dimen)
    t:eq(t:n_windows(), 2, "in the small menu, it leaves the card open")
    wait_for_answer()
    t:check(t:card() and t:is_marked(river), "with the word selected")
    t:tap_action("highlight")
    t:wait(0.4)
    t:eq(#t:ui().annotation.annotations, 1, "so that it can still be highlighted")
end
