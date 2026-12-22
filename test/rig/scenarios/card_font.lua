--@book rig.pdf
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["cre_font"] = "FreeSerif" }
-- A book that brings its own fonts, such as a PDF: the card uses the font set for all other books.
return function(t)
    local function width()
        t:show_entry("<p>first line</p><p>antidisestablishmentarianism</p>")
        local box = t:card_word_box("antidisestablishmentarianism")
        t:shot("font_" .. tostring(t:get("floatingdictionary_font_family")))
        t:close_card()
        return math.floor(box.w + 0.5)
    end
    local own = width()
    t:set("floatingdictionary_font_family", "FreeSerif")
    local serif = width()
    t:set("floatingdictionary_font_family", "Noto Sans")
    t:check(width() ~= serif, "the two fonts can be told apart")
    t:eq(own, serif, "the card uses the reader's default font")
    t:set("floatingdictionary_font_family", true) -- from a settings file that somebody has edited
    t:eq(width(), own, "something that is no font is ignored")
    t:eq(select(2, t:crawl_menu())[1], nil, "in the menu, too")
end
