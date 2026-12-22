-- Paging to another dictionary must not leave the small menu in the window stack twice.
return function(t)
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:eq(t:n_windows(), 3, "card and small menu are open over the book")
    t:card():onNextDictionary()
    t:wait(0.5)
    t:eq(t:card_dictionary(), "Rig Español", "the next dictionary is shown")
    t:eq(t:n_windows(), 3, "still one card and one small menu")
    t:eq(t:n_duplicate_windows(), 0, "no window is in the stack twice")
    t:tap(t:find_text("^Highlight$").box)
    t:wait(0.4)
    t:eq(#t:ui().annotation.annotations, 1, "Highlight in the small menu makes one highlight")
end
