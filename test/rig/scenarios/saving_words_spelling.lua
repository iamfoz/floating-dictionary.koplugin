--@variants phrases capitals numbered no_entry
--@settings { ["default_highlight_action"] = "dictionary", ["floatingdictionary_smallmenu_buttons"] = { "vocabulary" } }
--@settings { ["floatingdictionary_save_destination"] = "word_review", ["floatingdictionary_wordreview_on_resume"] = true }
-- Words are saved as they are spelt: phrases with their apostrophes and dashes, "Weg" (way) apart from "weg" (gone), and
-- "light" without the number that some dictionaries give to words that are spelt alike. The review finds them again.
return function(t)
    local words = t:load("words")(t)
    local function saved()
        local list = {}
        for _, entry in pairs(t:saved_words()) do
            list[#list + 1] = entry.word
        end
        table.sort(list)
        return table.concat(list, " | ")
    end
    -- from is a word on the page, or the first one of several
    local function save(from, to, in_small_menu)
        local first, last = t:word_box(from), t:word_box(to or from)
        t:hold_drag(first, { x = last.x + last.w - 3, y = last.y + last.h / 2 })
        t:wait(0.8)
        t:shot("save_" .. from)
        if in_small_menu then
            t:tap_text("^Save$")
        else
            t:tap_action("vocabulary")
        end
        t:wait(0.4)
        t:close_windows()
        t:ui().highlight:clear()
    end
    -- the word on the card that comes up when the device wakes up
    local function review()
        t:broadcast("Suspend")
        t:broadcast("Resume")
        local card
        t:wait_for(function()
            local cards = t:plugin().review_popup_stack or {}
            card = cards[#cards]
            return card
        end)
        t:shot("review")
        return card and card.word
    end

    if t.variant == "phrases" then
        words.open_book({ "Tom told the boys that he couldn’t care less about them.", "He saw the river—which was high—again.",
            "The (deep) “river”, he said." })
        save("that", "less")
        save("saw", "was", true)
        save("deep", "said")
        t:eq(saved(), "deep) “river”, he said | saw the river—which was | that he couldn’t care less", "as printed")

    elseif t.variant == "capitals" then
        t:write_dictionary("more", "bookname=Rig More", { { "Weg", "Weg, der: way, path." }, { "weg", "weg: gone, away." } })
        t:reload_dictionaries()
        words.open_book({ "Der Weg war lang und steil.", "Das Geld war weg." })
        save("Weg")
        save("weg", nil, true)
        t:eq(saved(), "Weg | weg", "two words")

    elseif t.variant == "numbered" then
        t:write_dictionary("numbers", "bookname=0 Numbers", { { "light(1)", "not dark" }, { "light(2)", "not heavy" } },
            { { "light", 1 }, { "light", 2 } })
        t:reload_dictionaries()
        t:set("floatingdictionary_dictionary_order", { "0 Numbers", "Rig English" })
        save("light")
        t:eq(saved(), "light", "the word itself is saved")
        save("light", nil, true)
        t:eq(saved(), "light", "from the small menu, too")
        t:eq(review(), "light(1)", "the review finds its entries")

    else
        words.open_book({ "Tom told the boys that he couldn’t care less about them." })
        save("couldn", "t")
        t:eq(saved(), "couldn’t", "a word that is in no dictionary, as printed")
        t:write_dictionary("more", "bookname=Rig More", { { "couldn't", "couldn't: could not" } })
        t:reload_dictionaries()
        t:eq(review(), "couldn't", "the review finds it in a dictionary that is installed later")
    end
end
