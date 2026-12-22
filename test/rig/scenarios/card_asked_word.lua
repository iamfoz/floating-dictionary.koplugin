--@size 1072x1448 600x800
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- When the entry is not for the very word that was asked for, the heading says so: "rivers → river" for a form of the word,
-- "Montagues ≈ montage" for a word that begins the same, and a note above it for one that is only spelt like it.
return function(t)
    t:set("floatingdictionary_popup_style", t.variant)

    -- The heading as it is printed, one row after the other, without the mark of its menu.
    local function heading()
        local texts, card = {}, t:card()
        t:walk(card.heading, function(w)
            if type(rawget(w, "text")) == "string" and w.text ~= "▾" and w.text ~= card.dictionary_name then
                texts[#texts + 1] = w.text
                t:check(w:getSize().w <= card.htmlwidget.dimen.w, "'" .. w.text .. "' is not wider than the card")
                t:check(not w.isTruncated or not w:isTruncated(), "nor cut off")
            end
        end)
        return t:plain(table.concat(texts, " "))
    end

    t:hold(t:word_box("rivers"))
    t:wait(0.6)
    t:check(heading():find("^rivers → river"), "a form of the word: " .. heading())
    t:shot("form")
    t:close_card()
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(heading():find("^river"), "the word itself stands alone: " .. heading())
    t:close_card()
    t:hold(t:word_box("ripe")) -- is in no dictionary
    t:wait_for(function() return t:card() end)
    t:wait(0.3)
    t:check(heading():find("^No entry for “ripe”%. Similar word: "), "only a similar word: " .. heading())
    t:shot("similar")
    t:close_card()

    for _, case in ipairs({
        -- asked for, headword, is it a guess, heading
        { "River", "river", false, "river" },
        { "bank", "bank (2)", false, "bank (2)" },
        { "bank", "bank²", false, "bank²" },
        { "don't", "don’t", false, "don’t" },
        { "went", "go", false, "went → go" },
        { "riv*", "river", false, "riv* → river" },
        { "apples", "apple", nil, "apples → apple" }, -- nil: it is not known, as sdcv has answered alone
        { "ripe", "river", nil, "ripe ≈ river" },
        { "Montagues", "montage", true, "Montagues ≈ montage" },
        { "mice", "dice", true, "No entry for “mice”. Similar word: dice" },
        { "unforgiveablenesses", "unforgivingness and forgetfulness", false,
            "unforgiveablenesses → unforgivingness and forgetfulness" },
        { "a sentence that has been selected", "assent", true,
            "No entry for “a sentence that has been selec…”. Similar word: assent" },
    }) do
        local asked, word, is_similar, expected = unpack(case)
        t:show_entry("<p>the definition</p>", { asked = asked, word = word, is_similar_word = is_similar })
        t:eq(heading(), expected, asked)
        t:shot((word:gsub("%W", "_")))
        t:close_card()
    end

    t:set("floatingdictionary_popup_font_size", 44)
    t:show_entry("<p>the definition</p>", { asked = "unforgiveablenesses", word = "unforgivingness", is_similar_word = false })
    heading()
    t:shot("large_text")
    t:close_card()
end
