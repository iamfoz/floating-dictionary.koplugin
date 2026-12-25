-- A look-up from the card that comes to nothing changes nothing about the word in the book: it stays marked and selected as
-- long as its card is open. KOReader has a form for a word without results if its fuzzy search is off.
--@variants form tap found fuzzy
--@settings { ["disable_fuzzy_search"] = os.getenv("FD_VARIANT") ~= "tap" }
return function(t)
    local ui, plugin = t:ui(), t:plugin()
    local river = t:word_box("river")
    t:hold(river)
    t:wait(0.6)
    t:eq(t:card_word(), "river", "the card of the word in the book")

    if t.variant == "tap" then
        ui.dictionary.startSdcv = function(dictionary)
            dictionary:dismissLookupInfo() -- the tap closes "Looking up"
            return { { no_result = true, dict = "", word = "", definition = "" }, lookup_cancelled = true }
        end
    end
    plugin:lookupInDefinition(t.variant == "found" and "stream" or t.variant == "fuzzy" and "strem" or "zzqqx")
    t:wait(1)
    if t.variant == "found" or t.variant == "fuzzy" then
        if t.variant == "fuzzy" then
            if not t:check(t:find_text("^Fuzzy search$"), "KOReader's form") then
                return
            end
            t:tap_text("^Fuzzy search$")
            t:wait(1.5)
            t:check(#plugin.cascade_history == 2, "a second card with what is spelt alike")
        else
            t:eq(t:card_word(), "stream", "the card of the word in the definition")
        end
        t:shot("second")
        t:check(t:is_marked(river), "the word in the book is still marked")
        t:key("Back")
        t:wait(0.5)
        if t:card() then
            t:key("Back")
            t:wait(0.5)
        end
        t:check(not t:card(), "the cards are closed")
        t:check(not t:is_marked(river) and not ui.highlight.selected_text, "and the mark is gone")
        return
    end
    if t.variant == "form" then
        if not t:check(t:find_text("No results found"), "KOReader's form") then
            return
        end
        t:tap_text("^Cancel$")
        t:wait(1.5)
    end
    ui.dictionary.startSdcv = nil
    t:shot("cancelled")
    t:eq(t:card_word(), "river", "the first card is still there")
    t:check(t:is_marked(river) and ui.highlight.selected_text, "the word is still marked and selected in the book")
    t:eq(plugin.pending_cascade_step, false, "the card does not wait for an answer any more")
    t:tap_action("highlight")
    t:wait(0.6)
    t:eq(#ui.annotation.annotations, 1, "and can be highlighted")
end
