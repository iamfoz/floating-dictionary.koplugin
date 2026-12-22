-- A change of the plugin's language is there at once, everywhere: on the card, in the small menu and in the settings.
--@variants en es
--@settings { floatingdictionary_language = os.getenv('FD_VARIANT') }
return function(t)
    local is_english = t.variant == "en"

    -- The button for a highlight on the card, and the buttons of the small menu.
    local function look_up()
        t:close_windows()
        t:ui().highlight:clear()
        t:hold(t:word_box("river"))
        t:wait(0.5)
        local button = t:action_button("highlight") -- which is a tab in the Kindle style
        local labels = { button and button.text or "" }
        for i, action in ipairs(t:small_menu().actions) do
            labels[i + 1] = action.text
        end
        return table.concat(labels, ", ")
    end
    t:eq(look_up(), is_english and "Highlight, Highlight, Note, Save" or "Resaltar, Resaltar, Nota, Guardar", "the buttons at first")

    t:close_windows()
    local rows, errors = t:crawl_menu()
    t:eq(#errors, 0, "every row of the settings works " .. table.concat(errors, " "))
    local before = {}
    for _, row in ipairs(rows) do
        before[row.text] = true
    end
    local menu = is_english and t:open_menu("Floating Dictionary", "Appearance", "Language: English")
        or t:open_menu("Diccionario Flotante", "Apariencia", "Idioma: Español")
    t:tap_row(menu, "Português (Brasil)")
    t:wait(0.3)
    t:eq(t:n_windows(), 1, "the menu closes, because its texts are in the old language")
    t:eq(look_up(), "Destacar, Destacar, Nota, Salvar", "the buttons are in the new language")
    t:shot("card")

    -- the style with whole words on the card
    t:set("floatingdictionary_popup_style", "kindle")
    look_up()
    t:check(t:walk(t:card(), function(w) return w.text == "Destacar" end), "so are the ones of the Kindle style")
    t:shot("kindle")
    t:close_windows()

    -- All texts are, apart from names, numbers, and what KOReader and other plugins contribute.
    local same, seen, n = {}, {}, 0
    for _, row in ipairs(t:crawl_menu()) do
        n = n + 1
        local is_listed_name = row.path:find("/Idioma: Português (Brasil)/", 1, true) or row.path:find("/Fonte", 1, true)
            or row.text:find("%.svg$") or row.text:find("^%d%. Rig ")
        local is_from_elsewhere = row.path:find("/Estilos de destaque/", 1, true) -- KOReader's names of colours and styles
            or row.text:find("Forgot$") or row.text:find("Got it$") -- buttons of KOReader's Vocabulary Builder
        if before[row.text] and not seen[row.text] and not is_listed_name and not is_from_elsewhere then
            seen[row.text] = true
            same[#same + 1] = row.text
        end
    end
    table.sort(same)
    t:check(n > 100, "the settings were read: " .. n .. " rows")
    t:eq(table.concat(same, ", "), is_english and "Kindle, Kobo"
        or "Ambos, Kindle, Kobo, Ocultar: Resultado anterior, Regenerar índices, Subir: Resultado anterior, Subir: Rig English",
        "the texts that are the same in both languages")
end
