--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_card_height_ratio"] = 0.7 }
-- Older dictionaries write their tags in capitals. Their entries have the same lines, lists and links as any others.
return function(t)
    local lower = '<b>river</b> <i>n.</i><br>from Latin<br/>ripa<p>first paragraph</p><p>second paragraph</p>'
        .. '<ol><li>sense one</li><li>sense two</li></ol><p>see <a href="bword://stream">stream</a></p>'
    local function to_capitals(html)
        return (html:gsub("(</?)(%l+)", function(bracket, tag)
            return bracket .. tag:upper()
        end):gsub("href=", "HREF="))
    end
    local function look(name, html)
        t:show_entry(html, { dict = "Rig English" }) -- which has the word that the link leads to
        t:shot(name)
        local lines, y = 0, -100
        for _, w in ipairs(t:card_words()) do
            if w.y > y + 5 then
                lines, y = lines + 1, w.y
            end
        end
        local text = t:card_text()
        local link = t:link_box(1)
        if t:check(link, name .. ": the link is there") then
            t:tap(link)
            t:wait(0.8)
            t:eq(t:card_word(), "stream", name .. ": it can be tapped")
        end
        t:close_windows()
        return lines, text
    end
    local lines, text = look("small_letters", lower)
    t:eq(lines, 8, "every line has its own place")
    -- MuPDF reads entries without mistakes in another way than those with an open "<br>".
    for name, html in pairs({ capitals = lower, capitals_without_mistakes = lower:gsub("<br>", "<br/>") }) do
        local lines_upper, text_upper = look(name, to_capitals(html))
        t:eq(lines_upper, lines, name .. ": the same lines")
        t:eq(text_upper, text, name .. ": nothing is missing")
    end
end
