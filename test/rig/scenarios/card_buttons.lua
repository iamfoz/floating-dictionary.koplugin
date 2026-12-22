--@size 1072x1448 600x800
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- The buttons never make the card wider than the screen, whatever stands on them. They get smaller if they have to, and
-- only then the longest texts lose their ends.
local Screen = require("device").screen

return function(t)
    local kindle = t.variant == "kindle"
    -- Returns what the buttons read, and the widgets by these texts.
    local function open(name)
        t:hold(t:word_box("river"))
        t:wait(0.6)
        t:shot(name)
        local card, labels, buttons = t:card(), {}, {}
        local inside = card.container.dimen
        t:check(inside.x >= 0 and inside.x + inside.w <= Screen:getWidth(), name .. ": the card is as wide as the screen at most")
        t:check(card.htmlwidget.dimen.x < Screen:getWidth() * 0.1, name .. ": the definition begins at the left")
        t:walk(card, function(w)
            if w.onTapSelectButton or w.onTapBreadcrumbWord then
                local label = w.text or "[" .. w.icon_file:match("([^/]+)%.svg$") .. "]"
                labels[#labels + 1], buttons[label] = label, w
                t:check(w.dimen.x >= inside.x and w.dimen.x + w.dimen.w <= inside.x + inside.w, name .. ": '" .. label .. "' is on the card")
            end
        end)
        t:log(name, table.concat(labels, " "))
        return table.concat(labels, " "), buttons
    end
    local function is_cut(button)
        return button.label_widget:isTruncated()
    end

    t:set("floatingdictionary_popup_style", t.variant)
    for _, name in ipairs({ "Übersetzen", "日本語辞書", "A button with a rather long name" }) do
        t:ui().dictionary:addToDictButtons({ id = "rig_" .. name, text = name, callback = function() end })
    end
    local row, buttons = open("others")
    if kindle then
        t:eq(row, "Dictionary Highlight Fulltext search Wikipedia Save for review Translate A button with a rather long name "
            .. "Übersetzen 日本語辞書 P N", "every button is there")
        t:check(not is_cut(buttons.Highlight) and not is_cut(buttons["日本語辞書"]), "and short names are there in full")
    else
        t:eq(row, "P H S W S T A Ü 日 N", "every button is there")
        t:eq(buttons.H.face.orig_size, 20, "in the size of the definition, as there is room for it")
    end
    t:close_card()
    t:set("floatingdictionary_popup_font_size", 44)
    open("others_44")
    t:close_card()

    -- names that the reader gave
    local short = { highlight = "Highlight", search_book = "Search", wikipedia = "Wiki", vocabulary = "Save",
        translate = "Translate", nav_prev = "Prev", nav_next = "Next" }
    t:set("floatingdictionary_action_custom_labels", short)
    _, buttons = open("short_names")
    for _, name in pairs(short) do
        t:check(not is_cut(buttons[name]), "'" .. name .. "' is there in full")
    end
    t:close_card()
    local long = { highlight = "Highlight this", search_book = "Search in the book", wikipedia = "Wikipedia article",
        vocabulary = "Save for review", translate = "Translate the word", nav_prev = "Previous entry", nav_next = "Next entry" }
    t:set("floatingdictionary_action_custom_labels", long)
    for _, size in ipairs({ 16, 26, 44 }) do
        t:set("floatingdictionary_popup_font_size", size)
        open("long_names_" .. size)
        t:close_card()
    end

    -- icons
    local icons = {}
    for id in pairs(short) do
        icons[id] = "LUPA.svg"
    end
    t:set("floatingdictionary_action_custom_icons", icons)
    open("icons_44")
    t:close_card()

    -- a tap reaches the button that it lands on
    t:set("floatingdictionary_popup_font_size", 26)
    t:set("floatingdictionary_action_custom_icons", {})
    _, buttons = open("tap")
    local translated
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    require("ui/translator").showTranslation = function(_, text) translated = text end
    t:tap(buttons[long.translate].dimen)
    t:wait(0.3)
    t:eq(translated, "river", "Translate translates")
end
