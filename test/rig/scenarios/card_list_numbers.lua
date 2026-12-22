-- The numbers of a long list are there in full, however wide the digits of the font are.
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_card_height_ratio"] = 0.7, ["floatingdictionary_popup_font_size"] = 16 }
return function(t)
    local items = {}
    for i = 1, 12 do
        items[i] = "<li>sense</li>"
    end
    for _, style in ipairs({ "classic", "kindle" }) do
        t:set("floatingdictionary_popup_style", style)
        for _, font in ipairs({ "Noto Serif", "Noto Sans", "FreeSerif", "Droid Sans Mono" }) do
            local name = style .. ", " .. font
            t:set("floatingdictionary_font_family", font)
            t:show_entry("<ol>" .. table.concat(items) .. "</ol>", { is_html = true })
            t:wait(0.4)
            t:shot(style .. "_" .. font:gsub(" ", "_"))
            local page = t:card().htmlwidget.dimen
            local function number(nth)
                local word = t:card_word_box("sense", nth)
                return t:ink({ x = page.x, y = word.y, w = word.x - page.x - 2, h = word.h })
            end
            local two, twelve = number(2), number(12)
            t:check(two and twelve and twelve.x > page.x, name .. ": the number is not cut off at the edge")
            t:check(two and twelve and twelve.w > two.w * 1.3, name .. ": 12 has one digit more than 2")
            t:close_card()
        end
    end
end
