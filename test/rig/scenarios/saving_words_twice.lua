--@size 1072x1448 758x1024
--@variants en es pt_PT pt_BR
--@settings { ["language"] = os.getenv("FD_VARIANT"), ["floatingdictionary_save_destination"] = "word_review" }
-- A second tap in the same place on "Save" takes the word out again. So the other buttons stay where they are when this one
-- says that the word is saved, whatever the language and the look of the card.
return function(t)
    local plugin, opened = t:plugin(), nil
    plugin.lookupWikipedia = function() opened = "Wikipedia" end
    plugin.translateText = function() opened = "the translation" end
    for _, look in ipairs({ { "kindle" }, { "kindle", 28 }, { "kobo" }, { "kobo", 28 }, { "classic", 28 } }) do
        local style, size = unpack(look)
        local name = style .. " " .. (size or "")
        t:set("floatingdictionary_popup_style", style)
        t:set("floatingdictionary_popup_font_size", size)
        t:hold(t:word_box("river"))
        t:wait(0.6)
        local function places()
            local list = {}
            for _, id in ipairs({ "highlight", "search_book", "wikipedia", "vocabulary", "translate" }) do
                local button = t:action_button(id)
                list[#list + 1] = button.dimen.x .. "+" .. button.dimen.w
            end
            return table.concat(list, " ")
        end
        local box, before = t:action_button("vocabulary").dimen:copy(), places()
        t:shot(name .. " before")
        t:tap(box.x + box.w / 2, box.y + box.h / 2)
        t:wait(0.4)
        t:check(t:saved_words().river, name .. ": the first tap saves the word")
        t:eq(places(), before, name .. ": the buttons stay where they are")
        t:shot(name .. " saved")
        t:tap(box.x + box.w / 2, box.y + box.h / 2)
        t:wait(0.4)
        t:check(not t:saved_words().river and not opened, name .. ": the second one takes it out again")
        t:eq(places(), before, name .. ": and leaves them there")
        t:close_card()
    end
end
