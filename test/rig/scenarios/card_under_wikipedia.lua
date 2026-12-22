--@book rig.pdf
-- KOReader opens the Wikipedia article above or below the word in the book, wherever there is room. That also works from
-- the card and from the small menu, and on the pages of a PDF, which are drawn larger than they are.
return function(t)
    local ui = t:ui()
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    local boxes
    ui.wikipedia.onLookupWikipedia = function(self, word, _, word_boxes, _, _, when_closed)
        boxes = word_boxes
        self:showDict(word, { { dict = "Wikipedia EN", word = word, definition = ("A short article. "):rep(12), lang = "en" } }, word_boxes, nil, when_closed)
        return true
    end
    t:event("SetZoomMode", "page") -- the text no longer begins at the top of the screen
    t:wait(0.5)
    local river = t:word_box("river", 2)
    local function check(name)
        t:shot(name)
        t:check(boxes and boxes[1] and math.abs(boxes[1].y - river.y) < river.h, name .. ": Wikipedia is told where the word is on the screen")
        local window = t:top().dict_frame
        t:check(window and window.dimen:notIntersectWith(river), name .. ": the article does not hide the word")
        t:close_windows()
        ui.highlight:clear()
        boxes = nil
    end
    t:hold(river)
    t:wait(0.4)
    t:tap_action("wikipedia")
    t:wait(0.5)
    check("from the card")

    t:set("floatingdictionary_smallmenu_buttons", { "wikipedia" })
    t:hold(river)
    t:wait(0.4)
    t:tap_text("^Wiki$")
    t:wait(0.5)
    check("from the small menu")
end
