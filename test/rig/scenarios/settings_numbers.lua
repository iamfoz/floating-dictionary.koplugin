-- The windows in which a number is chosen have buttons in the language of the plugin, whatever the language of KOReader is.
--@settings { ["floatingdictionary_language"] = "es" }
return function(t)
    local menu = t:open_menu("Diccionario Flotante", "Apariencia")
    local function text_of(row)
        for _, text in ipairs(t:row_texts(menu)) do
            if text:find(row, 1, true) then
                return text
            end
        end
    end
    for _, case in ipairs({
        { "Tamaño de letra", "Tamaño de letra: 20", "Tamaño de letra: 16" },
        { "Grosor del borde", "Grosor del borde: 1", "Grosor del borde: 0" },
        { "Intensidad del borde", "Intensidad del borde: 100 %", "Intensidad del borde: 90 %" },
    }) do
        local name, usual, lower = case[1], case[2], case[3]
        t:tap_row(menu, name)
        t:wait(0.3)
        t:shot(name:gsub(" ", "_"))
        t:check(t:find_text("^Cerrar$", 1, true) and t:find_text("^Aplicar$", 1, true), name .. ": both buttons are in Spanish")
        t:tap_text("▼")
        t:key("Back")
        t:wait(0.3)
        t:eq(text_of(name), usual, name .. ": closing the window changes nothing")

        t:tap_row(menu, name)
        t:wait(0.3)
        t:tap_text("▼")
        t:tap_text("^Aplicar$")
        t:wait(0.3)
        t:eq(text_of(name), lower, name .. ": a lower number")
    end
end
