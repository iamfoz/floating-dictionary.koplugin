-- Until the reader chooses otherwise, the plugin has the language of KOReader and the text size of its dictionary window.
-- A change of the language is there at once, everywhere.
--@variants es es_ES pt pt_PT pt_BR fr C
--@settings { language = os.getenv('FD_VARIANT'), dict_font_size = 27 }
return function(t)
    local NAMES = {
        es = { "Diccionario flotante", "Resaltar" }, es_ES = { "Diccionario flotante", "Resaltar" },
        pt = { "Dicionário flutuante", "Realçar" }, pt_PT = { "Dicionário flutuante", "Realçar" },
        pt_BR = { "Dicionário flutuante", "Destacar" },
        fr = { "Floating Dictionary", "Highlight" }, C = { "Floating Dictionary", "Highlight" },
    }
    local want = NAMES[t.variant]
    local menu_name = t:menu_table().text_func()
    t:log("the menu entry reads", menu_name)
    t:eq(menu_name:lower(), want[1]:lower(), "the name in KOReader's menu")

    local function label_on_card()
        t:close_windows()
        t:ui().highlight:clear()
        t:hold(t:word_box("river"))
        t:wait(0.5)
        return t:action_button("highlight").text
    end
    t:eq(label_on_card(), want[2], "a button of the card")
    t:eq(t:plugin():getPopupFontSize(), 28, "the text has the size that comes closest to the one of KOReader's window")
    if t.variant ~= "es" and t.variant ~= "C" then
        return
    end

    -- another language
    t:close_windows()
    local rows, errors = t:crawl_menu()
    t:eq(#errors, 0, "every row of the settings works " .. table.concat(errors, " "))
    local before = {}
    for _, row in ipairs(rows) do
        before[row.text] = true
    end
    local appearance = t.variant == "es" and "Apariencia" or "Appearance"
    local menu = t:open_menu(menu_name, appearance)
    t:tap_row(menu, t.variant == "es" and "Idioma" or "Language")
    t:wait(0.3)
    t:shot("languages")
    t:check(menu.item_table[1].checked_func(), "no language is chosen")
    t:tap_row(menu, "Português (Brasil)")
    t:wait(0.3)
    t:eq(t:n_windows(), 1, "the menu closes, because its texts are in the old language")
    t:eq(label_on_card(), "Destacar", "a button of the card is in the new language")
    t:check(t:find_text("^Salvar$"), "all of them are")

    -- All texts are, apart from names, numbers, and what KOReader itself contributes.
    local same, seen, n = {}, {}, 0
    for _, row in ipairs(t:crawl_menu()) do
        n = n + 1
        local is_listed_name = row.path:find("/Idioma: Português (Brasil)/", 1, true) or row.path:find("/Fonte", 1, true)
        local is_koreaders = row.path:find("/Estilos de destaque/", 1, true)
        if before[row.text] and not seen[row.text] and not is_listed_name and not is_koreaders then
            seen[row.text] = true
            same[#same + 1] = row.text
        end
    end
    table.sort(same)
    t:check(n > 100, "the settings were read: " .. n .. " rows")
    t:eq(table.concat(same, ", "), t.variant == "C" and "Kindle, Kobo"
        or "Ambos, Kindle, Kobo, Lupa, Página de texto, Regenerar índices, Resultado anterior, Texto: Wiki, Texto: ‹, Texto: ›",
        "the texts that are the same in both languages")

    -- back to KOReader's language
    t:close_windows()
    menu = t:open_menu(t:menu_table().text_func(), "Aparência")
    t:tap_row(menu, "Idioma")
    t:wait(0.3)
    t:tap_row(menu, menu.item_table[1].text)
    t:wait(0.3)
    t:eq(t:get("floatingdictionary_language"), nil, "the choice is taken back")
    t:eq(label_on_card(), want[2], "and the plugin follows KOReader again")
end
