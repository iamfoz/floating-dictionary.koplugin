--@size 1072x1448 600x800
--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- The card is as tall as its definition: a short one is all there, a long one gets the height the reader allows, two
-- lines of it are always visible, and the word in the book is not covered. Only a reader who allows more than half of the
-- screen gets that much of it wherever the word is.
local Geom = require("ui/geometry")
local Screen = require("device").screen

local SHORT = {
    { "one line", "<p>a wide stream</p>" },
    { "two lines", "<p>gypsy jump</p><p>quickly</p>" },
    { "Japanese", "<p>川、河川</p>" },
    { "Hindi", "<p>नदी</p>" },
    { "Hebrew", "<p>נהר</p>" },
    { "Thai", "<p>แม่น้ำ</p>" },
    { "Bengali", "<p>নদী</p>" },
    { "preformatted", "<pre>first\nsecond</pre>" },
    { "list", "<ol><li>sense</li><li>another sense</li></ol>" },
}

local function repeated(from, count, to)
    local out = {}
    for i = 1, count do
        out[i] = from:gsub("#", i)
    end
    return table.concat(out):gsub("^", (to or ""):match("^[^|]*")) .. (to or ""):match("[^|]*$")
end

local LONG = {
    { "table", function(n) return repeated("<tr><td>form #</td><td>value</td></tr>", n, "<table>|</table>") end },
    { "quotations", function(n) return repeated("<blockquote>quote #</blockquote>", n) end },
    { "terms", function(n) return repeated("<dt>term #</dt><dd>meaning</dd>", n, "<dl>|</dl>") end },
}

return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local height = Screen:getHeight()

    for _, case in ipairs(SHORT) do
        t:show_entry(case[2])
        local words, pages = t:card_words()
        t:eq(pages, 1, case[1] .. ": the whole definition is on the card")
        local last, box = words[#words], t:card().htmlwidget.htmlbox_widget.dimen
        t:check(last and box.y + box.h - (last.y + last.h) < last.h, case[1] .. ": and no empty space below it")
        local area, painted = t:card().area, t:card().container.dimen
        t:check(area.x == painted.x and area.y == painted.y and area.w == painted.w and area.h == painted.h,
            case[1] .. ": the card stands where the small menu takes it to be")
        t:close_card()
    end

    t:set("floatingdictionary_card_height_ratio", 0.7)
    for _, case in ipairs(LONG) do
        local tall
        for _, count in ipairs({ 4, 60 }) do
            t:show_entry(case[2](count), { boxes = { Geom:new{ x = 200, y = 0, w = 80, h = 30 } } })
            local card = t:card().container.dimen
            t:check(card.h <= height * 0.7 + 1, case[1] .. ": the card keeps to the height the reader allows")
            t:check(not tall or card.h >= tall, case[1] .. ": more text does not make it smaller")
            tall = card.h
            t:close_card()
        end
        t:check(tall > height * 0.7 * 0.9, case[1] .. ": a long entry uses the height the reader allows")
    end

    t:set("floatingdictionary_card_height_ratio", 0.2)
    for _, size in ipairs({ 20, 26, 44 }) do
        t:set("floatingdictionary_popup_font_size", size)
        t:show_entry("<p>" .. ("some more words of the definition "):rep(20) .. "</p>")
        t:shot("size_" .. size)
        local words = t:card_words()
        t:check(words[1] and words[1].word == "some" and words[#words].line >= 2,
            "text size " .. size .. ", lowest card: two lines of the definition are visible")
        t:close_card()
    end
    t:set("floatingdictionary_popup_font_size", 20)

    for _, ratio in ipairs({ 0.5, 0.7 }) do
        t:set("floatingdictionary_card_height_ratio", ratio)
        for _, mode in ipairs({ "near_word", "screen_edge" }) do
            t:set("floatingdictionary_popup_position_mode", mode)
            for _, at in ipairs({ 0.1, 0.33, 0.45, 0.6, 0.9 }) do
                local word = Geom:new{ x = 300, y = math.floor(height * at), w = 90, h = math.floor(height / 27) }
                t:show_entry("<p>" .. ("some words of a long definition "):rep(80) .. "</p>", { boxes = { word } })
                local card = t:card().container.dimen
                local name = ("%s, %d %% of the screen, word at %d %%: "):format(mode, ratio * 100, at * 100)
                local is_free = card.y + card.h <= word.y or card.y >= word.y + word.h
                if ratio == 0.5 or at == 0.1 or at == 0.9 then
                    t:check(is_free, name .. "the card leaves the word visible")
                else
                    t:check(card.h > height * 0.7 * 0.9, name .. "the card is as tall as the reader allows")
                end
                t:check(card.y >= 0 and card.y + card.h <= height, name .. "it is on the screen")
                t:close_card()
            end
        end
        t:show_entry("<p>a wide stream</p>", { boxes = { Geom:new{ x = 300, y = height * 0.45, w = 90, h = height / 27 } } })
        local card = t:card().container.dimen
        t:check(card.y >= height * 0.45 + height / 27 or card.y + card.h <= height * 0.45, "a short entry never hides the word")
        t:close_card()
    end
end
