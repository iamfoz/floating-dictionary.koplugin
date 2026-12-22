--@variants en ar
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- Page-turn buttons and swipes on the card. In a right-to-left interface, swipes go the other way, like those on a page.
return function(t)
    if t.variant == "ar" then
        require("ui/bidi").setup("ar")
        t:check(require("ui/bidi").mirroredUILayout(), "the interface goes from right to left")
    end
    local mirrored = t.variant == "ar"
    local function open(word)
        t:hold(t:word_box(word))
        t:wait(0.6)
    end
    local function page()
        return t:card().htmlwidget.htmlbox_widget.page_number
    end
    local function swipe(direction)
        local body = t:card().htmlwidget.dimen
        local x, y = body.x + body.w / 2, body.y + body.h / 2
        local dx, dy = ({ west = -250, east = 250 })[direction] or 0, ({ north = -200, south = 200 })[direction] or 0
        t:swipe(x - dx / 2, y - dy / 2, x + dx / 2, y + dy / 2)
        t:wait(0.4)
    end

    open("river")
    swipe(mirrored and "east" or "west")
    t:eq(t:card_counter(), "2/3", "a swipe goes to the next entry")
    swipe(mirrored and "west" or "east")
    t:eq(t:card_counter(), "1/3", "and back")
    t:check((t:find_text("^N$").box.x > 500) == not mirrored, "the button for the next entry stands on that side")

    t:key("RPgFwd")
    t:eq(t:card_counter(), "2/3", "page forward: the next entry")
    t:key("RPgFwd")
    t:key("RPgFwd")
    t:eq(t:card_counter(), "1/3", "and after the last one the first one again")
    t:key("RPgBack")
    t:eq(t:card_counter(), "3/3", "page back goes the other way round")
    t:key("RPgBack")
    t:eq(t:card_counter(), "2/3", "to the previous one")

    t:key("RPgBack")
    t:hold(t:card_word_box("stream"))
    t:wait(0.8)
    t:shot("trail")
    t:eq(t:card_trail(), mirrored and "river ← stream" or "river → stream", "the arrow of the trail points in the direction of the interface")
    t:check((t:find_text("^river$").box.x < 500) == not mirrored, "and it begins on the side where a line does")
    t:close_card()

    -- an entry with several pages
    open("set")
    t:check(t:card().htmlwidget.htmlbox_widget.page_count > 2, "a long entry has several pages")
    t:key("RPgFwd")
    t:eq(page(), 2, "page forward turns the page")
    swipe("north")
    t:eq(page(), 3, "and so does a swipe")
    t:key("RPgBack")
    t:eq(page(), 2, "page back")
    swipe("south")
    t:eq(page(), 1, "and a swipe the other way")
    t:check(t:card() ~= nil, "without closing the card")
end
