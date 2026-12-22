--@variants card small_menu
--@settings { ["default_highlight_action"] = "dictionary", ["floatingdictionary_smallmenu_buttons"] = { "wikipedia", "translate" } }
-- Wikipedia and Translate are asked for the text as it is printed in the book. For its dictionaries, KOReader takes the dashes
-- and the quotation marks out of it, which joins words.
return function(t)
    local ui = t:load("words")(t).open_book({ "He saw the river—which was high—again.", "“Tom couldn’t swim,” he said." })
    local NetworkMgr = require("ui/network/manager")
    NetworkMgr.runWhenOnline = function(_, callback) callback() end
    NetworkMgr.willRerunWhenOnline = function() return false end
    local asked
    require("ui/translator").showTranslation = function(_, text) asked = text end
    require("ui/wikipedia").searchAndGetIntros = function(_, text)
        asked = text
        return { { title = "An article", extract = "About " .. text .. ".", length = 2000, index = 0 } }
    end
    for _, case in ipairs({ { "saw", "was", "saw the river—which was" }, { "Tom", "swim", "Tom couldn’t swim" } }) do
        for _, button in ipairs({ { "wikipedia", "^Wiki$" }, { "translate", "^Translate$" } }) do
            local action, label = button[1], button[2]
            local first, last = t:word_box(case[1]), t:word_box(case[2])
            t:hold_drag(first, { x = last.x + last.w - 3, y = last.y + last.h / 2 })
            t:wait(0.8)
            asked = nil
            if t.variant == "card" then
                t:tap_action(action)
            else
                t:tap_text(label)
            end
            t:wait_for(function() return asked end)
            t:eq(asked, case[3], action)
            t:wait(0.5)
            t:close_windows()
            ui.highlight:clear()
        end
    end
end
