--@size 1448x1072
--@variants 3x20 3x28 5x20
--@book second.epub
--@settings { ["floatingdictionary_card_height_ratio"] = 0.7, ["floatingdictionary_popup_font_size"] = tonumber(os.getenv("FD_VARIANT"):match("x(%d+)")) }
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "sm_add_note", "vocabulary", os.getenv("FD_VARIANT"):find("^5") and "wikipedia", os.getenv("FD_VARIANT"):find("^5") and "translate" } }
-- A card that takes most of a screen held sideways may leave no room for the small menu. The menu then stands at the edge
-- where the card leaves more of the page free, beside the word.
local Geom = require("ui/geometry")
local Screen = require("device").screen

return function(t)
    local W, H = Screen:getWidth(), Screen:getHeight()
    t:event("GotoPage", 3) -- text from top to bottom
    local words, entries, has_entry = {}, {}, {}
    for _, place in ipairs({ { 0.15, 0.3 }, { 0.3, 0.2 }, { 0.36, 0.5 }, { 0.42, 0.8 }, { 0.48, 0.4 }, { 0.54, 0.6 }, { 0.6, 0.2 }, { 0.8, 0.5 } }) do
        for y = H * place[1], H, H * 0.01 do
            local hit = t:ui().document:getWordFromPosition({ x = W * place[2], y = y })
            if hit and hit.sbox and #hit.word > 2 and not hit.word:find("[%d%p]") then
                table.insert(words, Geom:new({ x = hit.sbox.x, y = hit.sbox.y, w = hit.sbox.w, h = hit.sbox.h }))
                local word = hit.word:lower()
                if not has_entry[word] then
                    has_entry[word] = true
                    table.insert(entries, { word, ("a long definition of this word, one after the other; "):rep(80) })
                end
                break
            end
        end
    end
    table.sort(entries, function(a, b) return a[1] < b[1] end)
    t:write_dictionary("long", "bookname=Rig Long", entries)
    t:reload_dictionaries()
    t:set("floatingdictionary_dictionary_order", { "Rig Long" })

    local n_over_card = 0
    for i, word in ipairs(words) do
        t:hold(word)
        t:wait_for(function() return t:card() and t:small_menu() end)
        t:wait(0.3)
        local menu, card = t:small_menu().card.dimen, t:card().container.dimen
        t:check(menu:notIntersectWith(word), i .. ": the menu does not hide the word")
        if not menu:notIntersectWith(card) then
            n_over_card = n_over_card + 1
            t:shot("word" .. i)
            t:eq(menu.y < H - menu.y - menu.h, card.y >= H - card.y - card.h, i .. ": it is at the edge where the card leaves more room")
        end
        t:close_windows()
        t:ui().highlight:clear()
    end
    t:check(#words == 8 and n_over_card > 0, "there are words for which it does not fit: " .. n_over_card .. " of " .. #words)
end
