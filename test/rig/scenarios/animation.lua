-- KOReader's page-turn animation can be had for the card on the devices that have it. On all others there is no row for
-- it in the settings, and nothing of KOReader is changed.
return function(t)
    local Device = require("device")
    local Screen, UIManager = Device.screen, require("ui/uimanager")
    local source = debug.getinfo(UIManager._repaint, "S").source
    t:check(source:find("uimanager.lua", 1, true), "KOReader draws its windows itself: " .. source)

    local function row()
        for _, text in ipairs(t:row_texts(t:open_menu("Floating Dictionary", "Appearance"))) do
            if text:lower():find("animation") then
                return text
            end
        end
    end
    t:check(not Device:canDoSwipeAnimation(), "this device cannot do it")
    t:eq(row(), nil, "so there is no row for it")
    t:close_windows()

    -- a stand-in for a Kindle that can
    local asked = {}
    local canDoSwipeAnimation, setSwipeAnimations, setSwipeDirection = Device.canDoSwipeAnimation, Screen.setSwipeAnimations, Screen.setSwipeDirection
    Device.canDoSwipeAnimation = function() return true end
    Screen.setSwipeDirection = function(_, forward) asked[#asked + 1] = forward and "forward" or "back" end
    Screen.setSwipeAnimations = function(_, on) asked[#asked + 1] = tostring(on) end
    local function done()
        local list = table.concat(asked, " ")
        asked = {}
        return list
    end
    local function next_entry()
        t:card():onNextDictionary()
        t:wait(0.3)
        t:eq(t:card_counter(), "2/3", "the next entry")
    end

    t:check(row(), "the row is there")
    t:close_windows()
    done()
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(done():find("true", 1, true), "the card is animated as it opens")
    next_entry()
    t:eq(done(), "", "but not as it goes on to the next entry")
    t:tap(536, 1380)
    t:wait(0.3)
    t:check(not t:card() and done():find("true", 1, true), "and as it closes")

    local menu = t:open_menu("Floating Dictionary", "Appearance")
    t:tap_row(menu, "Enable card transition animations")
    t:close_windows()
    done()
    t:hold(t:word_box("river"))
    t:wait(0.6)
    next_entry()
    t:tap(536, 1380)
    t:wait(0.3)
    t:check(not t:card(), "the card is closed")
    t:eq(done(), "", "nothing is animated once it is switched off")
    Device.canDoSwipeAnimation, Screen.setSwipeAnimations, Screen.setSwipeDirection = canDoSwipeAnimation, setSwipeAnimations, setSwipeDirection
end
