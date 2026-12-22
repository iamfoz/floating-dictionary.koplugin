--@runs 3
--@settings { ["floatingdictionary_wordreview_on_open"] = false }
-- The words that an older version saved for the books on a memory card are taken over as well if the card was not in the
-- device when the new version was used for the first time.
return function(t)
    local words = t:load("words")(t)
    local card, elsewhere = words.BOOKS .. "card", words.BOOKS .. "taken_out"
    local function n_imported()
        return select(2, words.read(words.FILE):gsub("wordreview_history%.lua", ""))
    end
    if t.run == 1 then
        words.old_file(words.BOOKS .. "rig.epub", { { "river", "The river ran." } })
        words.old_file(words.old_book("card/far.html", "Far Away"), { { "lantern", "She lit the lantern." } })
        os.rename(card, elsewhere)
        t:eq(words.listed("^All", "river", "lantern"), "river+ lantern-", "the words that can be found")
        os.rename(elsewhere, card)
    elseif t.run == 2 then
        t:eq(words.listed("^All", "river", "lantern"), "river+ lantern+", "the others are there once the card is back")
        t:eq(n_imported(), 2, "both files are noted")
        words.open_list()
        t:tap_text("^lantern$")
        t:wait(0.3)
        t:tap_text("^Delete$")
        t:wait(0.3)
        t:tap_text("^Delete$")
        t:wait(0.5)
        t:close_windows()
    else
        t:eq(words.listed("^All", "river", "lantern"), "river+ lantern-", "and are not read again: what was deleted stays so")
    end
end
