--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_popup_style"] = os.getenv("FD_VARIANT") }
-- A link in a definition is as black as the text around it, so that it can be read on a screen without colours, and has
-- a line below it.
return function(t)
    for name, css in pairs({ ["without a style sheet"] = false, ["with a style sheet"] = ".x { margin: 0; }" }) do
        t:show_entry('<p>see <a href="bword://stream">stream</a> or water</p>', { css = css or nil })
        t:shot(name:gsub(" ", "_"))
        local link, coloured = t:link_box(1), 0
        for y = math.floor(link.y), math.ceil(link.y + link.h) do
            for x = math.floor(link.x), math.ceil(link.x + link.w) do
                local red, green, blue = t:rgb(x, y)
                if red ~= green or green ~= blue then
                    coloured = coloured + 1
                end
            end
        end
        t:eq(coloured, 0, name .. ": no coloured dots in the link")
        local _, darkest = t:ink(link)
        local _, darkest_beside = t:ink(t:card_word_box("water"))
        t:eq(darkest, darkest_beside, name .. ": it is as dark as the other words")
        t:check(t:ink(link).w >= link.w - 2, name .. ": the line below it is there")
        t:close_card()
    end
end
