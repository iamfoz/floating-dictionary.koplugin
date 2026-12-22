-- The button of another plugin may show a short message ("Searching…") before the window with its answer. The word stays
-- marked in the book until that window is closed, and nothing else that the reader selects meanwhile is lost.
local InfoMessage = require("ui/widget/infomessage")
local TextViewer = require("ui/widget/textviewer")
local UIManager = require("ui/uimanager")

return function(t)
    local highlight = t:ui().highlight
    local river = t:word_box("river")
    local answer
    t:ui().dictionary:addToDictButtons({ id = "rig_slow", text = "Ask later", callback = function(window)
        UIManager:show(InfoMessage:new({ text = "Searching…", timeout = 0.5 }))
        UIManager:scheduleIn(2, function()
            answer = TextViewer:new({ title = "Answer", text = window.word, height = 400 })
            UIManager:show(answer)
        end)
    end })
    t:hold(river)
    t:wait(0.4)
    t:tap_action("ext:rig_slow")
    t:wait(0.7) -- the message is gone, and the window is still to come
    t:eq(t:n_windows(), 1, "nothing is open")
    t:check(t:is_marked(river) and highlight.selected_text, "the word is marked while the plugin is busy")
    t:wait_for(function() return answer end)
    t:wait(1)
    t:check(highlight.selected_text, "and while its window is open")
    UIManager:close(answer)
    t:wait(1)
    t:check(not highlight.selected_text and not t:is_marked(river), "but not any more once that is closed")

    -- a button without any window
    t:ui().dictionary:addToDictButtons({ id = "rig_slow", text = "Ask later", callback = function() end })
    t:hold(river)
    t:wait(0.4)
    t:tap_action("ext:rig_slow")
    t:hold_drag(t:word_box("old"), t:word_box("tree"), 1.5) -- the finger is still down when we stop waiting for a window
    t:wait(1)
    t:check(highlight.selected_text and t:find_text("^Add note$"), "a phrase selected right afterwards stays selected")
end
