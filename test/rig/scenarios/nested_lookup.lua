-- Lookups started inside a definition: tapping a cross-reference, long-pressing a word, dragging over several. And the way
-- back to the word before.
return function(t)
    t:ui().dictionary:addToDictButtons({ id = "rig", text = "Rig", callback = function() end,
        show_func = function(window) return window.highlight ~= nil end })
    local river = t:word_box("river")
    t:hold(river)
    t:wait(0.6)
    t:check(t:is_marked(river), "the word is marked in the book")
    t:check(t:action_button("ext:rig"), "another plugin has a button for words selected in the book")
    local before = t:card().container.dimen:copy()
    t:tap(t:link_box(1))
    t:wait(0.6)
    t:eq(t:card_word(), "stream", "tapping a cross-reference opens it")
    t:eq(t:card_dictionary(), "Rig English", "in the dictionary it came from")
    t:check(t:find_text("^river$") and t:find_text("^stream$"), "with a breadcrumb back to the first word")
    t:eq(t:card().container.dimen.y, before.y, "at the same place on the screen")
    t:eq(t:n_windows(), 3, "book, card and small menu")

    t:tap_text("^river$")
    t:wait(0.5)
    t:eq(t:card_word(), "river", "the breadcrumb goes back")
    t:check(t:action_button("ext:rig"), "with that button of the other plugin")

    t:card():onNextDictionary()
    t:wait(0.3)
    t:hold(t:card_word_box("río"))
    t:wait(0.6)
    t:eq(t:card_word(), "río", "a word in the entry of the second dictionary is looked up")
    t:tap_text("^river$")
    t:wait(0.5)
    t:eq(t:card_word() .. ", " .. t:card_dictionary(), "river, Rig Español", "the breadcrumb goes back to that dictionary")
    t:card():onPrevDictionary()
    t:wait(0.3)

    -- a selection dragged past the edge of the card still ends in a lookup
    local link = t:link_box(1)
    local card = t:card().container.dimen
    t:hold_drag(link, { x = link.x + link.w / 2, y = card.y + card.h + 60 })
    t:wait(0.6)
    t:check(t:card_word() ~= "river", "a selection released outside the card is looked up")

    t:tap(536, 1300)
    t:wait(0.5)
    t:eq(t:n_windows(), 1, "a tap outside closes everything")
    t:check(not t:is_marked(river), "and the word is no longer marked in the book")
end
