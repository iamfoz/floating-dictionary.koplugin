--@size 600x800 1072x1448
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_card_height_ratio"] = 0.7 }
-- In a dictionary of plain text, a text without spaces stays inside the card, and a line that begins with a Hebrew or an
-- Arabic word runs from right to left. KOReader's own window does the same.
return function(t)
    for name, text in pairs({
        Thai = ("แม่น้ำคือกระแสน้ำธรรมชาติขนาดใหญ่ที่ไหลลงสู่ทะเลหรือทะเลสาบ"):rep(6),
        ["a long word"] = ("Donaudampfschifffahrtselektrizitätenhauptbetriebswerk"):rep(4) .. " end",
    }) do
        t:show_entry(text, { is_html = false })
        t:shot(name:gsub(" ", "_"))
        local box, right = t:card().htmlwidget.htmlbox_widget.dimen, 0
        for _, w in ipairs(t:card_words()) do
            right = math.max(right, w.x + w.w)
        end
        t:check(right <= box.x + box.w + 2, ("%s ends at %d, the card's text area at %d"):format(name, right, box.x + box.w))
        t:close_card()
    end

    for name, case in pairs({
        Hebrew = { "נהר (river) זרם stream מים", "נהר", "מים" },
        Arabic = { "نهر (river) مجرى stream مائي", "نهر", "مائي" },
    }) do
        t:show_entry(case[1] .. "\n\nan English line", { is_html = false })
        t:shot(name)
        local first, last, english, line
        for _, w in ipairs(t:card_words()) do
            first = first or w.word:find(case[2], 1, true) and w
            last = last or w.word:find(case[3], 1, true) and w
            english = english or w.word == "an" and w
            line = line or w.word == "line" and w
        end
        if t:check(first and last and english and line, name .. ": all words are there: " .. t:card_text()) then
            t:check(first.x > last.x, name .. ": the first word stands right of the last one")
            t:check(english.x < line.x and english.x < 60, name .. ": an English line begins on the left")
            t:check(english.y > first.y + 1.7 * first.h, name .. ": the blank line is kept")
        end
        t:close_card()
    end
end
