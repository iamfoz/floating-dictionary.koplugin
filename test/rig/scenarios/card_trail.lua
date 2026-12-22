--@size 1072x1448 600x800
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- The trail at the top of the card leads back to every word looked up before, and never makes the card too wide.
local Screen = require("device").screen

return function(t)
    local function fits(what)
        local card = t:card()
        local box = card.container.dimen
        t:check(box.x >= 0 and box.x + box.w <= Screen:getWidth(), what .. ": the card is as wide as the screen at most")
        t:check(card.htmlwidget.dimen.x < Screen:getWidth() * 0.1, what .. ": the definition begins at the left")
    end
    local function step(word)
        t:hold(t:card_word_box(word))
        t:wait_for(function() return t:card() and t:card_word() == word end)
        t:wait(0.2)
    end
    local function first_word()
        return t:walk(t:card().trail or {}, function(w) return w.onTapBreadcrumbWord ~= nil end)
    end

    -- a whole sentence, selected in a definition
    t:hold(t:word_box("set"))
    t:wait(0.6)
    t:hold_drag(t:card_word_box("Sense"), t:card_word_box("scrolling"))
    t:wait_for(function() return t:card() and t:card().trail end)
    t:wait(0.4)
    t:shot("sentence")
    local last = t:walk(t:card().trail, function(w) return w[1] == nil and w.text and w.text:find("^Sense number 1") end)
    t:check(last and last:isTruncated(), "a sentence is cut short in the trail")
    t:check(t:card_trail():find("^set → Sense"), "to leave room for the word before it: " .. t:card_trail():sub(1, 30))
    fits("a sentence")
    if t:check(first_word(), "which can be tapped") then
        t:tap(first_word().dimen)
        t:wait(0.5)
        t:eq(t:card_word(), "set", "to go back to it")
    end
    t:close_card()

    -- further and further from where it began
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(not t:card().trail, "no trail for one word")
    local words = { "river" }
    for _ = 1, 3 do
        step("stream")
        step("river")
        words[#words + 1] = "stream"
        words[#words + 1] = "river"
    end
    t:shot("seven")
    t:eq(t:card_trail(), table.concat(words, " → "), "seven steps, all of them there")
    fits("seven words")
    for _ = 1, 4 do
        step("stream")
        step("river")
    end
    t:shot("fifteen")
    t:check(t:card_trail():find("^%.%.%. → "), "if there is no room for all of them, it says so: " .. t:card_trail())
    fits("fifteen words")
    for _ = 1, 15 do
        if first_word() then
            t:tap(first_word().dimen)
            t:wait(0.4)
        end
    end
    t:eq(t:card_word(), "river", "taps on the first word of the trail lead to the one it began with")
    t:check(not t:card().trail, "with nothing before it")
    t:key("Back")
    t:check(not t:card() and t:n_windows() == 1, "nothing is left behind")
end
