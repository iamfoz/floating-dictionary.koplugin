--@variants classic kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- On a reader with keys and no touch screen, the menu of the heading has the buttons of the card as well.
return function(t)
    local Device = require("device")
    t:set("floatingdictionary_popup_style", t.variant)
    local river = t:word_box("river")
    t:hold(river)
    t:wait(0.6)
    t:key("Menu")
    t:check(not t:find_text("^Save", 1, true), "with a touch screen, it does not repeat them")
    t:key("Back")
    t:check(t:card() and t:n_windows() == 2, "the back key closes the menu, not the card")
    t:key("Back")
    t:check(not t:card(), "and then the card")

    Device.isTouchDevice = function() return false end
    t:hold(river)
    t:wait(0.6)
    t:key("Press")
    t:shot("menu")
    local rows = {}
    for _, entry in ipairs(t:texts(true)) do
        rows[#rows + 1] = t:plain(entry.text)
    end
    rows = table.concat(rows, "|")
    for _, name in ipairs({ "1. Rig English", "Change the word…", "Highlight", "Save", "Translate" }) do
        t:check(rows:find(name, 1, true), name .. " is there")
    end
    t:check(not rows:find("Previous", 1, true) and not rows:find("Next", 1, true), "the page keys turn the card already")

    -- down to "Save", and press
    local menu = t:top()
    for _ = 1, 12 do
        local item = menu:getFocusItem()
        if item and item.text and item.text:find("^Save") then
            break
        end
        t:key("Down")
    end
    t:key("Press")
    t:wait(0.3)
    t:check(t:saved_words().river, "a word can be saved with keys alone")
    t:key("Press")
    t:check(t:find_text("^Save.* ✓$", 1, true), "and the menu says so")
    t:shot("saved")
end
