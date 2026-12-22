-- The extra highlight styles are visible, leave the letters whole, keep their colour (also in night
-- mode) and show the mark of a highlight with a note, just like KOReader's own styles.
--@variants grey colour night
return function(t)
    local Blitbuffer = require("ffi/blitbuffer")
    local Screen = require("device").screen
    local ui = t:ui()
    ui:handleEvent(require("ui/event"):new("GotoPage", 2))
    if t.variant == "night" then
        ui:handleEvent(require("ui/event"):new("ToggleNightMode"))
    end
    t:wait(0.5)
    local first, last = t:word_box("while"), t:word_box("river")
    local color = t.variant == "grey" and "gray" or "red"
    local is_dark_page = t.variant == "night"

    -- Up to v2026.07.2 KOReader draws a grey highlight without any colour, later with a light grey.
    local getHighlightColor = ui.highlight.getHighlightColor
    if t.variant == "grey" then
        ui.highlight.getHighlightColor = function(_, name)
            return Blitbuffer.colorFromName(name)
        end
    end

    local function pixels()
        t:repaint()
        local list = {}
        for y = first.y, first.y + first.h - 1 do
            for x = first.x, last.x + last.w - 1 do
                local r, g, b = t:rgb(x, y)
                list[#list + 1] = { r = r, g = g, b = b, grey = 0.299 * r + 0.587 * g + 0.114 * b }
            end
        end
        return list
    end

    local function check(style, plain)
        local index = t:highlight(first, last, { drawer = style, color = color })
        local marked = pixels()
        if style == "grid" or style == "wavy_underline" then
            t:shot(style)
        end
        local changed, letters, faded, wrong_colour = 0, 0, 0, 0
        for i, old in ipairs(plain) do
            local new = marked[i]
            if math.abs(new.grey - old.grey) > 8 then
                changed = changed + 1
            end
            -- a pixel in the middle of a letter
            local is_letter = is_dark_page and old.grey > 230 or not is_dark_page and old.grey < 25
            if is_letter then
                letters = letters + 1
                -- On black paper a colour can only lie on top, which tints the letters.
                if math.abs(new.grey - old.grey) > (is_dark_page and 190 or 60) then
                    faded = faded + 1
                end
            end
            if color == "red" and new.b > new.r + 20 then
                wrong_colour = wrong_colour + 1
            end
        end
        t:check(changed > 60, style .. ": the highlight can be seen (" .. changed .. " pixels)")
        t:check(faded <= letters * 0.02, style .. ": the letters stay whole (" .. faded .. " of " .. letters .. " faded)")
        t:eq(wrong_colour, 0, style .. ": red stays red")
        ui.highlight:deleteHighlight(index)
    end

    local plain = pixels()
    local styles = require("apps/reader/modules/readerhighlight").getHighlightStyles()
    t:check(#styles >= 19, "KOReader's four styles and our fifteen are there")
    for _, style in ipairs(styles) do
        if style[2] ~= "invert" and style[2] ~= "strikeout" then
            check(style[2], plain)
        end
    end

    -- Thick lines leave less and less of the paper free. They do not end at the edge of the tile that a pattern repeats.
    if t.variant == "grey" then
        local function share_of_paper(style, thickness)
            t:set("floatingdictionary_highlight_thickness", { [style] = thickness })
            local index = t:highlight(first, last, { drawer = style, color = color })
            local marked, paper, inked = pixels(), 0, 0
            for i, old in ipairs(plain) do
                if old.grey > 250 then
                    paper = paper + 1
                    inked = inked + (old.grey - marked[i].grey > 8 and 1 or 0)
                end
            end
            ui.highlight:deleteHighlight(index)
            return inked / paper
        end
        for style, shares in pairs({
            dotted_fill = { [1] = 1 / 36, [5] = 25 / 36, [20] = 1 }, wavy_fill = { [1] = 1 / 12, [8] = 8 / 12, [20] = 1 },
            diagonal = { [2] = 2 / 7, [5] = 5 / 7 }, grid = { [4] = 40 / 49 },
        }) do
            for thickness, expected in pairs(shares) do
                local share = share_of_paper(style, thickness)
                t:check(math.abs(share - expected) < 0.05,
                    ("%s, %d px: %.2f of the paper is inked, expected %.2f"):format(style, thickness, share, expected))
            end
        end
        t:set("floatingdictionary_highlight_thickness", nil)
    end
    ui.highlight.getHighlightColor = getHighlightColor

    -- "Invert highlight color in night mode" goes for our fills and patterns as well.
    if is_dark_page and Screen.bb:getInverse() == 1 then
        for _, style in ipairs({ "solid_medium", "grid" }) do
            local index = t:highlight(first, last, { drawer = style, color = "yellow" })
            local function blue_and_red()
                t:repaint()
                local r, _, b = t:rgb(first.x + 1, first.y + 1)
                return b - r
            end
            local usual = blue_and_red()
            t:set("highlight_selection_invert_highlight_color", true)
            t:check(usual < -20 and blue_and_red() > 20, style .. ": yellow turns blue if the reader wants that")
            t:set("highlight_selection_invert_highlight_color", nil)
            ui.highlight:deleteHighlight(index)
        end
    end

    -- Notes: the line in the margin, and the black line below the text.
    ui.view.highlight.note_mark = "sideline"
    ui.view:setupNoteMarkPosition()
    local margin = Screen:getWidth() - 16
    local function has_side_line()
        t:repaint()
        for x = margin, Screen:getWidth() - 1 do
            local r, g, b = t:rgb(x, first.y + 10)
            if is_dark_page and r + g + b > 60 or not is_dark_page and r + g + b < 700 then
                return true
            end
        end
    end
    t:check(not has_side_line(), "no line in the margin without a note")
    for _, style in ipairs(styles) do
        local index = t:highlight(first, last, { drawer = style[2], color = color, note = "a note" })
        t:check(has_side_line(), style[2] .. ": a note is marked in the margin")
        ui.highlight:deleteHighlight(index)
    end
end
