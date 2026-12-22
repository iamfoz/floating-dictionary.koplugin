--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- An entry that is one long table begins on the first page of the card. The words of two columns do not touch each other,
-- and none of them is torn in two.
return function(t)
    local text = ("This is the whole entry of a dictionary that puts everything into one table. "):rep(12)
    for name, entry in pairs({
        ["a table"] = { "<table><tr><td>" .. text .. "</td></tr></table>" },
        ["with a style sheet"] = { "<table><tr><td>" .. text .. "</td></tr></table>", { css = ".x { color: black; }" } },
    }) do
        t:show_entry(entry[1], entry[2])
        t:shot(name:gsub(" ", "_"))
        local _, pages = t:card_words()
        t:check(pages > 1 and t:card_text():find("whole entry", 1, true), name .. ": the first page of " .. pages .. " has its beginning")
        t:close_card()
    end

    t:show_entry("<table><tr><td>nominative</td><td>der Fluss</td></tr><tr><td>nom.</td><td>x</td></tr></table>")
    t:shot("columns")
    t:check(t:card_word_box("der").x >= t:card_word_box("nominative").x + t:card_word_box("nominative").w + 5, "there is a gap between two columns")
    t:close_card()

    for _, size in ipairs({ 14, 16, 18, 20, 22, 24, 26, 28 }) do
        t:set("floatingdictionary_popup_font_size", size)
        for _, rows in ipairs({
            { { "one", "two" }, { "three", "four" } },
            { { "yo", "corro", "corría" }, { "tú", "corres", "corrías" }, { "nosotros", "corremos", "corríamos" } },
            { { "", "Singular", "Plural" }, { "Nominativ", "der", "die" }, { "Genitiv", "des", "der" } },
        }) do
            local html, expected = "<table>", {}
            for _, row in ipairs(rows) do
                html = html .. "<tr><td>" .. table.concat(row, "</td><td>") .. "</td></tr>"
                for _, word in ipairs(row) do
                    expected[#expected + 1] = word ~= "" and word or nil
                end
            end
            t:show_entry(html .. "</table>")
            local text = t:card_text() -- of the first page
            t:check(#text > 10 and (table.concat(expected, " ") .. " "):find(text .. " ", 1, true) == 1, size .. ": the words are whole: " .. text)
            t:close_card()
        end
    end
end
