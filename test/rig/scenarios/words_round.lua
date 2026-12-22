-- A round through all words: the reader says of each one whether they knew it.
return function(t)
    local words = t:load("words")(t)
    local Screen = require("device").screen
    local W, H = Screen:getWidth(), Screen:getHeight()
    local function has(pattern)
        return t:find_text(pattern, 1, true) ~= nil
    end


    words.add("river", "nosuchword", "stream")
    words.show()
    t:tap_text("^Flashcards$")
    t:wait(0.3)
    t:eq(words.flashcard(), "nosuchword 1/3", "the big button begins a round")
    t:check(not has("^Delete$"), "which has no button to delete words")
    words.swipe("right")
    t:eq(words.flashcard(), "nosuchword 1/3", "nothing comes before the first word")
    t:tap_text("^Again$")
    t:eq(words.flashcard(), "river 2/3", "an answer leads to the next word")
    t:tap_text("^Got it$")
    words.swipe("right")
    t:check(has("^Got it ✓$"), "a look back shows the answer")
    words.swipe("left")
    t:key("RPgFwd")
    t:key("RPgFwd")
    t:eq(words.flashcard(), "end", "the round has an end")
    t:check(has("^That was the last word%.$") and has("Got it: 1\nAgain: 1"), "that says how it went")
    t:shot("end")
    words.swipe("left")
    t:tap(W * 0.5, H * 0.4)
    t:eq(words.flashcard(), "end", "nothing comes after it")
    words.swipe("right")
    t:eq(words.flashcard(), "stream 3/3", "but it can be left")
    words.swipe("left")
    t:tap_text("^Repeat 1 word%(s%)$")
    t:eq(words.flashcard(), "nosuchword 1/1", "the words that were not known, once more")
    t:tap_text("^Got it$")
    t:tap_text("^Start again$")
    t:eq(words.flashcard(), "nosuchword 1/3", "or all of them")
    for _ = 1, 3 do
        words.swipe("left")
    end
    t:tap_text("^Exit Flashcards$")
    t:wait(0.3)
    t:eq(t:n_windows(), 2, "and the list is back")

    t:tap_text("^Random$")
    t:wait(0.3)
    local order = {}
    for i, row in ipairs(t:top().rows) do
        order[i] = row.word
    end
    table.sort(order)
    t:eq(table.concat(order, " "), "nosuchword river stream", "a random round has every word once")
    t:key("Back")
    t:key("Back")
    t:eq(t:n_windows(), 1, "the back key closes the cards, and the list")
end
