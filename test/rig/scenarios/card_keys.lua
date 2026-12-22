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
    t:key("RPgFwd")
    t:eq(t:card_counter(), "2/3", "page forward: the next entry")
    t:key("RPgFwd")
    t:key("RPgFwd")
    t:eq(t:card_counter(), "1/3", "after the last one comes the first")
    t:key("RPgBack")
    t:eq(t:card_counter(), "3/3", "page back: the other way round")
    t:key("RPgBack")
    t:key("RPgBack")
    t:eq(t:card_counter(), "1/3", "to the first one")

    swipe(mirrored and "east" or "west")
    t:eq(t:card_counter(), "2/3", "a swipe goes to the next entry")
    swipe(mirrored and "west" or "east")
    t:eq(t:card_counter(), "1/3", "and back")
    local arrow = t:action_button("nav_next")
    t:eq(arrow.icon, mirrored and "chevron.left" or "chevron.right", "the arrow points in that direction")
    t:check((arrow.dimen.x > 500) == not mirrored, "and stands on that side")
    t:hold(t:card_word_box("stream"))
    t:wait(0.8)
    t:eq(t:card_trail(), mirrored and "river ← stream" or "river → stream", "and so does the arrow of the trail")
    local first, second = t:find_text("^river$").box, t:find_text("^stream$").box
    t:check((first.x < second.x) == not mirrored, "from the first word to the second")
    t:key("Back")
    t:check(not t:card(), "Back closes the card")

    -- an entry with several pages
    open("set")
    local last = t:card().htmlwidget.htmlbox_widget.page_count
    t:check(last > 2, "a long entry has several pages")
    t:key("RPgFwd")
    t:eq(page(), 2, "page forward turns the page")
    swipe("north")
    t:eq(page(), 3, "and so does a swipe")
    t:key("RPgBack")
    t:eq(page(), 2, "page back")
    swipe("south")
    t:eq(page(), 1, "and a swipe the other way")
    t:check(t:card() ~= nil, "without closing the card")
    t:close_card()

    t:ui().dictionary:showDict("set", {
        { dict = "One", word = "set", definition = ("<p>a line of it</p>"):rep(60), is_html = true },
        { dict = "Two", word = "set", definition = "<p>short</p>", is_html = true },
    }, { t:word_box("set") })
    t:wait(0.4)
    last = t:card().htmlwidget.htmlbox_widget.page_count
    for _ = 2, last do
        t:key("RPgFwd")
    end
    t:eq(t:card_dictionary(), "One", "all pages of the first entry come first")
    t:key("RPgFwd")
    t:eq(t:card_dictionary(), "Two", "then the second entry")
    t:key("RPgBack")
    t:eq(t:card_dictionary() .. page(), "One" .. last, "and back to the end of the first one")
    t:close_card()

    -- a definition of a single page has nothing to scroll: a swipe closes the card
    for _, y in ipairs({ 200, 1200 }) do
        t:show_entry("<p>a single line</p>", { boxes = { { x = 300, y = y, w = 80, h = 30 } } })
        local above = t:card().anchor_top
        t:eq(above, y == 1200, "the card is on the side with more room")
        swipe(above and "south" or "north")
        t:check(t:card() ~= nil, "a swipe towards the word leaves the card open")
        swipe(above and "north" or "south")
        t:check(not t:card(), "a swipe away from the word closes it")
        if t:card() then
            t:close_card()
        end
    end
end
