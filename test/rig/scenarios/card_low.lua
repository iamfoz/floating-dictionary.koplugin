--@size 1448x1072 800x600 1072x1448
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- A low card, as on a screen held sideways or with a large text, has no line to waste: its first page shows more than the
-- word itself, and the name of the dictionary is still there.
local Screen = require("device").screen

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local sizes = Screen:getWidth() > Screen:getHeight() and { 16, 20 } or { 20, 28 }
    for _, size in ipairs(sizes) do
        t:set("floatingdictionary_popup_font_size", size)
        t:hold(t:word_box("river"))
        t:wait(0.6)
        t:shot("size_" .. size)
        local card = t:card()
        t:check(t:card_text():find("natural", 1, true), size .. ": the first meaning is on the first page")
        local name = t:walk(card, function(w)
            return type(rawget(w, "text")) == "string" and w.text:find("Rig English", 1, true)
        end)
        t:check(name and not (name.isTruncated and name:isTruncated()), size .. ": the name of the dictionary can be read")
        t:check(card.container.dimen:notIntersectWith(t:word_box("river")), size .. ": and so can the word in the book")
        t:close_windows()
    end

    -- a name that needs more than a line, on a card with room for it
    t:set("floatingdictionary_popup_font_size", 20)
    local long_name = ("A Dictionary with a Name as Long as Some of Them Have "):rep(2) .. "(the end)"
    t:show_entry("<p>short</p>", { dict = long_name })
    t:shot("long_name")
    local name = t:walk(t:card(), function(w)
        return type(rawget(w, "text")) == "string" and w.text:find(long_name, 1, true)
    end)
    local room = t:card().htmlwidget.dimen.w
    t:check(name and name:getSize().w <= room, "a long name stays on the card")
    if Screen:getWidth() < Screen:getHeight() then
        t:check(name.getAllLineCount and name:getAllLineCount() > 1 and name:getAllLineCount() * name:getLineHeight() <= name:getSize().h,
            "and can be read to its end")
    end
end
