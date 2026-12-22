--@variants phrases capitals dictionaries numbered no_entry
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_save_destination"] = "word_review" }
--@settings { ["floatingdictionary_wordreview_on_resume"] = true, ["default_highlight_action"] = "dictionary" }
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
    local function save(from, to)
        local first, last = t:word_box(from), t:word_box(to or from)
        t:hold_drag(first, { x = last.x + last.w - 3, y = last.y + last.h / 2 })
        t:wait(0.6)
        t:tap_action("vocabulary")
        t:wait(0.3)
        t:close_windows()
    end
    -- the word of the entry that the review card has for a saved word, when the device wakes up
    local function review()
        t:broadcast("Suspend")
        t:broadcast("Resume")
        t:wait_for(function() return t:card() end)
        t:tap_text("^Show meaning$")
        t:wait(0.3)
        t:shot("review")
        return t:card_word()
    end

    if t.variant == "numbered" then
        t:write_dictionary("numbers", "bookname=0 Numbers", { { "light(1)", "not dark" }, { "light(2)", "not heavy" } },
            { { "light", 1 }, { "light", 2 } })
        t:reload_dictionaries()
        t:set("floatingdictionary_dictionary_order", { "0 Numbers", "Rig English" })
        save("light")
        t:eq(saved(), "light", "the word itself is saved")
        t:eq(review(), "light(1)", "the review finds its entries")
        return
    elseif t.variant == "no_entry" then
        words.open_book({ "Tom told the boys that he couldn’t care less about them." })
        save("couldn", "t")
        t:eq(saved(), "couldn’t", "a word that is in no dictionary, as printed")
        t:write_dictionary("more", "bookname=Rig More", { { "couldn't", "couldn't: could not" } })
        t:reload_dictionaries()
        t:eq(review(), "couldn't", "the review finds it in a dictionary that is installed later")
        return
    end

    if t.variant == "phrases" then
        t:set("default_highlight_action", nil) -- KOReader's own menu opens
        words.open_book({ "Tom told the boys that he couldn’t care less about them.", "He saw the river—which was high—again." })
        for _, ends in ipairs({ { "that", "less" }, { "saw", "was" } }) do
            local first, last = t:word_box(ends[1]), t:word_box(ends[2])
            t:hold_drag(first, { x = last.x + last.w - 3, y = last.y + last.h / 2 })
            t:wait(0.5)
            t:tap_text("^Save for review$")
            t:wait(0.5)
            t:close_windows()
        end
        t:eq(saved(), "saw the river—which was | that he couldn’t care less", "as printed")
        return
    end

    t:write_dictionary("more", "bookname=Rig More", {
        { "Dog", "Dog: an animal." }, { "Weg", "Weg, der: way, path." }, { "weg", "weg: gone, away." },
    })
    t:reload_dictionaries()
    if t.variant == "capitals" then
        words.open_book({ "Der Weg war lang und steil.", "Das Geld war weg." })
        for _, word in ipairs({ "Weg", "weg" }) do
            t:hold(t:word_box(word))
            t:wait(0.6)
            t:check(t:card_word() == word and t:find_text("^Save$"), "the card is about " .. word .. ", which is not saved yet")
            t:tap_action("vocabulary")
            t:close_windows()
        end
        t:eq(saved(), "Weg | weg", "two words")
        return
    end

    -- One dictionary writes its headwords with a capital: what the button says is about the word that it saves.
    t:set("floatingdictionary_dictionary_order", { "Rig English", "Rig More" })
    local function check(where, wanted)
        t:wait(0.4)
        t:eq(saved(), wanted, where .. ": the words that are saved")
        t:eq(t:find_text("^Saved ✓$") ~= nil, (" | " .. wanted .. " | "):find(" | " .. t:card_word() .. " | ", 1, true) ~= nil,
            where .. ": the button tells the truth about " .. t:card_word())
    end
    t:hold(t:word_box("dog"))
    t:wait(0.6)
    t:tap_action("vocabulary")
    check("saved at the first entry", "dog")
    t:tap_action("nav_next")
    check("the second entry", "dog")
    t:tap_action("vocabulary")
    check("saved there, too", "Dog | dog")
    t:tap_action("nav_prev")
    t:tap_action("vocabulary")
    check("taken back at the first one", "Dog")
    t:tap_action("nav_next")
    check("the second one after that", "Dog")
    t:tap_action("vocabulary")
    check("taken back there", "")
end
