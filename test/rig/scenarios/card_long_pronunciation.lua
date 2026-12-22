--@size 600x800 1072x1448
--@settings { ["floatingdictionary_small_menu_enabled"] = false, ["floatingdictionary_popup_style"] = "kindle" }
-- The Kindle style takes the pronunciation out of the entry and puts it beside the word, where all of it can be read.
return function(t)
    for _, size in ipairs({ 20, 28 }) do
        t:set("floatingdictionary_popup_font_size", size)
        t:show_entry('<b>interdisciplinary</b> <span class="pron">BrE /ˌɪntədɪsəˈplɪnəri/; NAmE /ˌɪntərˈdɪsəplɪneri/, /ˌɪntərdɪsəˈplɪnəri/</span>'
            .. "<p>involving different areas of knowledge</p>", { word = "interdisciplinary" })
        t:shot("size_" .. size)
        local label = t:walk(t:card().heading, function(w)
            return type(rawget(w, "text")) == "string" and w.text:find("BrE", 1, true) ~= nil
        end)
        t:check(t:card_text():find("NAmE", 1, true) or label and not (label.isTruncated and label:isTruncated()),
            "text size " .. size .. ": it is not cut off")
        t:close_card()
    end
end
