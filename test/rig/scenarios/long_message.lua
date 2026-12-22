--@size 1072x1448 600x800
-- KOReader's window for short messages has one line and cuts off what does not fit. A longer message can be read to its end,
-- and goes by itself as well.
return function(t)
    local short, long = "It is saved.", "Vocabulary Builder keeps the word until you delete it there, and this message needs two lines."
    for _, message in ipairs({ short, long }) do
        t:plugin():notify(message)
        t:wait(0.3)
        t:shot(message == short and "short" or "long")
        local shown = t:walk(t:top(), function(w)
            return type(rawget(w, "text")) == "string" and w.text == message and (w.vertical_string_list or w.isTruncated) and w
        end)
        t:check(shown and not (shown.isTruncated and shown:isTruncated()), "all of it can be read: " .. message)
        t:wait_for(function() return t:n_windows() == 1 end, 8)
        t:eq(t:n_windows(), 1, "it goes by itself")
    end
end
