--@variants card koreader
-- A long-press by accident, tapped away at once: no menu turns up when its look-up is closed already.
local Screen = require("device").screen

return function(t)
    if t.variant == "koreader" then
        t:set("floatingdictionary_enabled", false)
    end
    local river = t:word_box("river")
    for _, seconds in ipairs({ 0, 0.03, 0.1 }) do
        t:hold_and_tap(river, seconds, Screen:getWidth() * 0.9, 60)
        t:wait(1)
        t:check(not t:small_menu() and t:n_windows() == 1, "a tap " .. seconds .. " s later closes everything")
        t:check(not t:ui().highlight.selected_text, "and nothing is left selected")
        t:close_windows()
        t:ui().highlight:clear()
    end
end
