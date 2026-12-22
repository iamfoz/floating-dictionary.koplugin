--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_card_height_ratio"] = 0.7 }
-- The definition reads as in KOReader's own window: entities, lists, terms, blank lines, indents, and justified lines.
local function word(t, text)
    for _, w in ipairs(t:card_words()) do
        if w.word == text then
            return w
        end
    end
    t:check(false, "not in the definition: " .. text)
end

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)

    for name, case in pairs({
        ["entities beside a tag"] = { "<i>n.</i> caf&eacute; &amp; co", "café & co" },
        ["entities without a tag"] = { "caf&eacute; &amp; co", "café & co" },
        ["an apostrophe"] = { "the dog&#39;s bowl", "the dog's bowl" },
        ["a dash"] = { "first&nbsp;line &mdash; end", "line — end" },
    }) do
        t:show_entry(case[1])
        local text = t:card_text():gsub("\194\160", " ")
        t:check(text:find(case[2], 1, true), ("%s: '%s' (shown: %s)"):format(name, case[2], text))
        t:close_card()
    end
    -- the same signs are only signs in a dictionary of plain text
    t:show_entry("a < b &amp; <i>c</i>", { is_html = false })
    t:check(t:card_text():gsub(" ", ""):find("a<b&amp;<i>c</i>", 1, true), "plain text is shown as it is: " .. t:card_text())
    t:close_card()

    -- lists: the numbers stand inside the card
    t:set("floatingdictionary_popup_font_size", 16) -- so that all twelve are on the first page
    local list = "<ol>" .. ("<li>sense</li>"):rep(12) .. "</ol>"
    for name, html in pairs({ ["a list"] = list, ["a list after a heading"] = "<h3>head</h3>" .. list }) do
        t:show_entry(html)
        t:shot(name:gsub(" ", "_"))
        local box, senses = t:card().htmlwidget.htmlbox_widget.dimen, {}
        for _, w in ipairs(t:card_words()) do
            if w.word == "sense" then
                senses[#senses + 1] = w
            end
        end
        local function number_width(w)
            local ink = t:ink({ x = t:card().container.dimen.x + 6, y = w.y + 3, w = w.x - t:card().container.dimen.x - 8, h = w.h - 6 })
            return ink and ink.w or 0, ink and ink.x or 0
        end
        local nine, twelve = number_width(senses[9]), number_width(senses[12])
        t:check(twelve > nine * 1.35, ("%s: the number 12 is whole (%d px, 9 has %d px)"):format(name, twelve, nine))
        t:check(select(2, number_width(senses[12])) >= box.x, name .. ": and does not stick out to the left")
        t:close_card()
    end

    t:set("floatingdictionary_popup_font_size", 20)

    -- a list of terms: the meanings are indented
    for _, css in ipairs({ "b { color: black }", false }) do
        t:show_entry("<dl><dt>river, n.</dt><dd>stream of water</dd></dl>", { css = css or nil })
        t:check(word(t, "stream").x > word(t, "river,").x + 5, "meanings stand under their term" .. (css and ", with a style sheet" or ""))
        t:close_card()
    end

    -- plain text: blank lines and indents mean something
    t:show_entry("plain river\nline two\n\n   indented line three", { is_html = false })
    t:shot("plain")
    local first, second, third = word(t, "plain"), word(t, "two"), word(t, "indented")
    t:check(third.x > first.x + 5, "plain text: the indent is kept")
    t:check(third.y - second.y > 1.5 * (second.y - first.y), "plain text: the blank line is kept")
    t:close_card()

    -- justified lines, as set for KOReader's dictionary window
    for _, justify in ipairs({ true, false }) do
        t:set("dict_justify", justify)
        for _, css in ipairs({ "b { color: black }", false }) do
            t:show_entry("<p>" .. ("several ordinary words that wrap around "):rep(8) .. "</p>", { css = css or nil })
            local ends = {}
            for _, w in ipairs(t:card_words()) do
                if w.word ~= "river" and w.word ~= "Rig" then
                    local row = math.floor(w.y / 5)
                    ends[row] = math.max(ends[row] or 0, w.x + w.w)
                end
            end
            local rows = {}
            for row in pairs(ends) do
                rows[#rows + 1] = row
            end
            table.sort(rows)
            local low, high = math.huge, 0
            for i = 1, #rows - 1 do
                low, high = math.min(low, ends[rows[i]]), math.max(high, ends[rows[i]])
            end
            t:eq(high - low < 6, justify, (css and "with" or "without") .. " a style sheet: straight right edge")
            t:close_card()
        end
    end

    -- what KOReader has to say instead of a definition
    t:show_entry("Dictionary lookup interrupted.", { is_html = false, no_result = true, lookup_cancelled = true, dict = "Not available" })
    t:shot("interrupted")
    t:check(t:card_text():find("interrupted", 1, true), "a look-up that was interrupted is not 'not found': " .. t:card_text())
    t:close_card()
end
