--@variants old mixed gone none
--@settings { ["floatingdictionary_smallmenu_buttons"] = ({ old = { "sm_highlight", "sm_word_review", "sm_wikipedia" }, mixed = { "sm_search_book", "sm_add_note", "sm_select_mode", "sm_translate" }, gone = { "sm_select_mode", "sm_extend_last" }, none = {} })[os.getenv("FD_VARIANT")] }
-- Up to version 6.1.1, most buttons of the small menu had other names in the settings. A choice that was made then is still
-- valid. If no button of it is left, the usual ones are shown, but not if the reader has turned all of them off.
return function(t)
    local expected = {
        old = { "Highlight", "Save", "Wiki" },
        mixed = { "Search", "Note", "Translate" },
        gone = { "Highlight", "Note", "Save" },
    }
    t:hold(t:word_box("river"))
    t:wait(0.8)
    t:shot("menu")
    local labels = {}
    if t:small_menu() then
        t:walk(t:small_menu(), function(w)
            if type(rawget(w, "text")) == "string" and labels[#labels] ~= w.text then
                table.insert(labels, w.text)
            end
        end)
    end
    t:eq(table.concat(labels, " "), table.concat(expected[t.variant] or {}, " "), "the buttons of the small menu")
end
