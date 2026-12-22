--@size 1072x1448 600x800
-- The list of the saved words: its order, scrolling, selecting and deleting.
return function(t)
    local words = t:load("words")(t)
    local Screen = require("device").screen
    local function open_list()
        t:module("WordReview"):showManageWordsScreen(t:plugin())
        t:wait(0.3)
        return t:top()
    end
    local function first()
        return (words.lines()[1] or ""):match("^%S+")
    end

    -- the order, and the same word from two books
    words.old_file(words.old_book("other.html", "Another Book"), { { "fox", "The quick fox." }, { "sky", "The blue sky." } })
    words.add("zebra", "éxito", "Dog", "fox")
    open_list()
    t:shot("sorted")
    t:eq(table.concat(words.lines(), " / "), "Dog éxito fox / zebra", "in the order of the alphabet, the last line from the left")
    local function left(word)
        return t:find_text("^" .. word .. "$", 1, true).box.x
    end
    t:eq(left("zebra"), left("Dog"), "the last line begins where the others do")
    t:tap_text("^All")
    t:wait(0.3)
    t:shot("two-books")
    t:check(t:find_text("^fox · Rig Book", 1, true) and t:find_text("^fox · Another Book", 1, true),
        "the same word from two books can be told apart")
    t:check(t:find_text("^sky$", 1, true), "other words have no book")

    -- selecting
    t:hold_text("^Dog$")
    t:wait(0.3)
    t:check(t:find_text("^1 word%(s%) selected$", 1, true), "a long-press selects a word")
    t:eq(t:count_flashes(function()
        t:tap_text("^zebra$")
    end), 0, "a tap selects another one, without a flash")
    t:shot("selected")
    t:check(t:find_text("^2 word%(s%) selected$", 1, true), "the title counts them")
    t:tap_text("^zebra$")
    t:wait(0.2)
    t:check(t:find_text("^1 word%(s%) selected$", 1, true), "and another tap takes it back")
    t:tap_text("^This Book")
    t:check(t:find_text("^sky$", 1, true), "the tabs wait until the reader is done")
    t:key("Back")
    t:check(t:n_windows() == 2 and t:find_text("^Word Review %(6%)$", 1, true), "the back key ends the selection, not the list")
    words.menu("^Select multiple$")
    words.menu("^Select all$")
    t:check(t:find_text("^6 word%(s%) selected$", 1, true), "all words of the tab")
    words.menu("^Deselect all$")
    t:check(t:find_text("^0 word%(s%) selected$", 1, true), "and none")
    t:tap_text("^sky$")
    t:tap_text("^Delete selected$")
    t:wait(0.3)
    t:check(t:find_text("^Delete 1 selected word%(s%)%?$"), "it asks first")
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:check(not t:find_text("^sky$", 1, true) and t:find_text("^Word Review %(5%)$", 1, true), "deletes the word, and is a list again")
    words.menu("^Delete all saved words$")
    t:check(t:find_text("from every book"), "it asks before it deletes all words")
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:shot("empty")
    t:check(t:find_text("No words saved yet", 1, true) and t:find_text("“Save”", 1, true), "an empty list says how to fill it")
    t:tap_text("^Flashcards$")
    t:tap_text("^Random$")
    t:eq(t:n_windows(), 2, "without words, there are no flashcards")
    t:key("Back")
    t:eq(t:n_windows(), 1, "the back key closes the list")

    -- many words
    local many = {}
    for i = 1, 200 do
        many[i] = ("word%03d"):format(i)
    end
    words.add(unpack(many))
    local list = open_list()
    t:shot("many")
    local n = #words.lines()
    t:eq(first(), "word001", "the first word")
    local bottom = t:find_text("^Flashcards$", 1, true).box
    local function check_lines(where)
        for _, entry in ipairs(t:texts(true)) do
            if entry.text:find("^word%d") then
                if entry.box.y + entry.box.h > bottom.y or entry.box.y < 0 then
                    t:check(false, where .. ": " .. entry.text .. " is cut off")
                    return
                end
            end
        end
        t:check(#words.lines() == n, where .. ": as many lines as before (" .. #words.lines() .. ")")
    end
    check_lines("at the top")
    local W, H = Screen:getWidth(), Screen:getHeight()
    local after_swipe = ("word%03d"):format(3 * n + 1)
    t:swipe(W / 2, H * 0.8, W / 2, H * 0.3)
    t:eq(first(), after_swipe, "a swipe up shows the next lines")
    check_lines("after a swipe")
    t:key("RPgFwd")
    t:eq(first(), ("word%03d"):format(6 * n + 1), "so does the page key")
    t:key("RPgBack")
    t:eq(first(), after_swipe, "and back")
    t:swipe(W * 0.8, H / 2, W * 0.2, H / 2)
    t:eq(first(), ("word%03d"):format(6 * n + 1), "a swipe to the left does the same")
    t:swipe(W * 0.2, H / 2, W * 0.8, H / 2)
    local line_height = t:find_text("^" .. ("word%03d"):format(3 * n + 4) .. "$", 1, true).box.y
        - t:find_text("^" .. after_swipe .. "$", 1, true).box.y
    t:drag(W / 2, H * 0.7, W / 2, H * 0.7 - 2.2 * line_height)
    t:eq(first(), ("word%03d"):format(3 * (n + 2) + 1), "a finger drags the lines along")
    local before = first()
    t:shot("scrolled")

    -- the list stays where it is
    t:hold_text("^" .. before .. "$")
    t:wait(0.3)
    t:eq(first(), before, "when words are being selected")
    t:key("Back")
    t:eq(first(), before, "when that ends")
    t:tap_text("^" .. before .. "$")
    t:wait(0.3)
    t:tap_text("Exit Flashcards")
    t:wait(0.3)
    t:eq(first(), before, "after a look at a flashcard")
    for _ = 1, 30 do
        t:event("NextPage")
    end
    check_lines("at the end")
    t:check(t:find_text("^word200$", 1, true), "the last word can be reached")
    t:shot("end")

    -- only what is on the screen is built
    local n_buttons = 0
    t:walk(list, function(widget)
        if rawget(widget, "hold_callback") then
            n_buttons = n_buttons + 1
        end
    end)
    t:check(n_buttons <= 3 * n + 3, "the words on the screen are built, not all of them (" .. n_buttons .. ")")

    -- rotation
    before = first()
    Screen:setRotationMode(Screen.DEVICE_ROTATED_CLOCKWISE)
    t:broadcast("ScreenResize", Screen:getSize())
    t:shot("rotated")
    local box = t:find_text("^Flashcards$", 1, true).box
    t:check(box.y + box.h <= Screen:getHeight() and box.x + box.w <= Screen:getWidth(), "everything is on the rotated screen")
    t:eq(first(), before, "it begins with the same word")
    Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
    t:broadcast("ScreenResize", Screen:getSize())
end
