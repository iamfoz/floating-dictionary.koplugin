--@size 1072x1448 600x800
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- The heading of the card: the whole headword on up to three lines, which one of its entries this is, its pronunciation,
-- and the name of the dictionary. The style sheet of a dictionary has no say in it.
local Geom = require("ui/geometry")
local Screen = require("device").screen

-- The part of the card above the definition. (Up to version 6.2.4: the first line of the page with the definition.)
local function heading_box(t)
    local card = t:card()
    local top, body = card.container.dimen, card.htmlwidget.htmlbox_widget.dimen
    if card.word then
        return Geom:new{ x = top.x + 10, y = top.y + 10, w = top.w - 20, h = body.y - top.y - 12 }
    end
    local word = t:card_words()[1]
    return Geom:new{ x = body.x, y = body.y, w = body.w, h = word.h }
end

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)

    for _, word in ipairs({ "well known", "take care of", "a bird in the hand" }) do
        t:show_entry("<p>the definition</p>", { word = word })
        t:eq(t:card_word(), word, "the heading is the whole headword")
        t:close_card()
    end

    -- three dictionaries have it, and the last one has a very long name
    t:hold(t:word_box("river"))
    t:wait(0.6)
    for number = 1, 3 do
        if number > 1 then
            local body = t:card().htmlwidget.dimen
            t:swipe(body.x + body.w * 0.8, body.y + 20, body.x + body.w * 0.2, body.y + 20)
            t:wait(0.4)
        end
        t:shot("entry_" .. number)
        t:eq(t:card_counter(), number .. "/3", "the card says which entry it shows")
        local function has_text(text)
            return function(w)
                return type(rawget(w, "text")) == "string" and w.text:find(text, 1, true)
            end
        end
        local function isComplete(widget)
            if widget.isTruncated then
                return not widget:isTruncated()
            end
            return widget:getAllLineCount() * widget:getLineHeight() <= widget:getSize().h
        end
        local counter = t:walk(t:card(), has_text(number .. "/3"))
        t:check(counter and isComplete(counter), "in full")
        local line = t:walk(t:card(), function(w) -- the row that it stands in
            for _, child in ipairs(w) do
                if child == counter then
                    return true
                end
            end
        end)
        line = counter and counter.getAllLineCount and counter or line -- behind a long name, on its last line
        t:check(line and line:getSize().w <= t:card().htmlwidget.dimen.w, "and not over the edge")
        local name = t:walk(t:card(), has_text(t:card_dictionary()))
        t:check(name and name:getSize().w <= t:card().htmlwidget.dimen.w, "nor is the name of the dictionary")
        t:check(name and isComplete(name), "which can be read to its end")
    end
    t:close_card()

    for _, size in ipairs({ 20, 28, 44 }) do
        t:set("floatingdictionary_popup_font_size", size)
        for _, word in ipairs({ "Donaudampfschifffahrtsgesellschaftskapitän", "antidisestablishmentarianism and floccinaucinihilipilification" }) do
            t:show_entry("<p>short</p>", { word = word })
            t:shot("long_" .. size .. "_" .. word:sub(1, 5))
            local card, width, lines = t:card(), 0, 1
            if card.word then
                t:walk(card.heading, function(w)
                    if type(rawget(w, "text")) == "string" then
                        width = math.max(width, w:getSize().w)
                        if w.getAllLineCount then
                            lines = w:getVisLineCount()
                        else
                            t:check(not w:isTruncated(), "a word on one line is whole")
                        end
                    end
                end)
                t:check(lines <= 3, "it takes three lines at most")
            else
                for _, w in ipairs(t:card_words()) do
                    width = math.max(width, w.x + w.w - card.htmlwidget.dimen.x)
                end
            end
            t:check(width > 0 and width <= card.htmlwidget.dimen.w + 1,
                ("text size %d: '%s' is not cut off at the edge"):format(size, word:sub(1, 20)))
            t:check(card.container.dimen.h <= Screen:getHeight(), "and the card is not taller than the screen")
            t:close_card()
        end
    end
    t:set("floatingdictionary_popup_font_size", 20)

    local definition = '<div class="hw">river</div><div class="sense">A large natural stream of water.</div>'
    local plain
    for _, css in ipairs({ ".sense { margin: 0 }", "body { font-size: 60% }", "div { margin-left: 2em; color: #aaa }" }) do
        t:show_entry(definition, { css = css })
        local ink, darkest = t:ink(heading_box(t))
        plain = plain or ink
        t:check(ink.x == plain.x and ink.w == plain.w and ink.h == plain.h and darkest < 60,
            "the heading looks the same with a dictionary that says " .. css)
        t:close_card()
    end

    if t.variant == "kindle" then
        -- the pronunciation stands beside the word when that can be done without damage
        local function shown(html)
            t:show_entry(html)
            local card, text = t:card(), t:card_text()
            t:shot("pronunciation_" .. #html)
            t:close_card()
            return card.pronunciation, text
        end
        local beside, text = shown('<b>river</b> <span class="pron">/ˈrɪvə/</span> <p>A large stream.</p>')
        t:eq(beside, "/ˈrɪvə/", "a pronunciation moves beside the word")
        t:check(not text:find("ˈrɪvə", 1, true), "and is not repeated in the definition")
        for name, html in pairs({
            ["with inner markup"] = '<b>river</b> <span class="pron">/<span class="ipa">ˈrɪvə</span>/</span> <p>A large stream.</p>',
            ["in brackets"] = '<b>river</b> [<span class="pron">ˈrɪvə</span>] <p>A large stream.</p>',
            ["one of two"] = '<b>river</b> UK <span class="pron">/ˈrɪvə/</span>, US <span class="pron">/ˈrɪvər/</span> <p>A large stream.</p>',
        }) do
            beside, text = shown(html)
            t:check(not beside and text:gsub(" ", ""):find("ˈrɪvə", 1, true), "a pronunciation " .. name .. " stays whole in its place")
            t:check(not text:gsub(" ", ""):find("[]", 1, true) and not text:find("UK ,", 1, true), "and leaves nothing odd behind")
        end
    end
end
