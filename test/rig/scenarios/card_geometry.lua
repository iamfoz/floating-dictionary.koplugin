--@size 1072x1448 600x800 1448x1072
-- The card and the small menu stay inside the screen margins, whatever the style and border,
-- and their rounded corners are drawn without gaps.
local Screen = require("device").screen

-- Every pixel column of a rounded bottom corner holds a piece of the outline.
local function corner_is_closed(t, box, radius)
    for i = 1, radius do
        local dark_left, dark_right = false, false
        for y = box.y + box.h - radius - 2, box.y + box.h - 1 do
            dark_left = dark_left or t:grey(box.x + i, y) < 200
            dark_right = dark_right or t:grey(box.x + box.w - 1 - i, y) < 200
        end
        if not (dark_left and dark_right) then
            return false
        end
    end
    return true
end

return function(t)
    local margins = { classic = 10, kobo = 6, kindle = 0 }
    for _, style in ipairs({ "classic", "kobo", "kindle" }) do
        for _, border in ipairs({ 1, 6 }) do
            local name = style .. ", border " .. border
            t:set("floatingdictionary_popup_style", style)
            t:set("floatingdictionary_popup_border_thickness", border)
            t:hold(t:word_box("river"))
            t:wait(0.6)
            local plugin = t:plugin()
            local card = plugin.current_popup.container.dimen
            local margin = Screen:scaleBySize(margins[style])
            t:eq(card.x, margin, name .. ": left margin")
            t:eq(Screen:getWidth() - card.x - card.w, margin, name .. ": right margin")
            local menu = plugin.action_menu_popup.card.dimen
            t:check(menu.x >= 0 and menu.x + menu.w <= Screen:getWidth() and menu.y >= 0
                and menu.y + menu.h <= Screen:getHeight(), name .. ": the small menu is on the screen")
            t:shot(style .. "_" .. border)
            if style == "classic" then
                local radius = Screen:scaleBySize(14)
                t:check(corner_is_closed(t, card, radius), name .. ": the card's corners have no gaps")
                t:check(corner_is_closed(t, menu, radius), name .. ": the small menu's corners have no gaps")
            end
            plugin:popCard()
            t:wait(0.3)
        end
    end

    -- without any button, nothing but the frame reaches both edges
    t:set("floatingdictionary_popup_style", "classic")
    t:set("floatingdictionary_popup_border_thickness", 2)
    t:set("floatingdictionary_visible_actions", { nav_prev = false, highlight = false, search_book = false, wikipedia = false,
        vocabulary = false, translate = false, nav_next = false })
    t:hold(t:word_box("set"))
    t:wait(0.6)
    t:shot("no_buttons")
    local card, margin = t:plugin().current_popup.container.dimen, Screen:scaleBySize(margins.classic)
    t:eq(Screen:getWidth() - card.x - card.w, margin, "without any button: right margin")
end
