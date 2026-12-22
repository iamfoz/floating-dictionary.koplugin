--@size 1072x1448 600x800
-- The list of the saved words: its order, scrolling, selecting and deleting.
return function(t)
    local ffi = require("ffi")
    local SDL = require("ffi/SDL3")
    pcall(ffi.cdef, "bool SDL_SetWindowSize(struct SDL_Window *window, int w, int h);")
    local words = t:load("words")(t)
    local Screen = require("device").screen

    -- The part of the list that is on the screen, if it is longer than that
    local function view()
        local list = t:top().cropping_widget
        return list and list._is_scrollable and list:getCropRegion()
    end
    -- The boxes of the words, also those that are partly on the screen
    local function boxes()
        local found, area = {}, view()
        for _, entry in ipairs(t:texts(true)) do
            if rawget(entry.owner or {}, "onHold") and not (area and entry.box:notIntersectWith(area)) then
                table.insert(found, entry)
            end
        end
        return found
    end
    -- { "apple boat river", "tree" }
    local function lines()
        local found, y = {}, nil
        for _, entry in ipairs(boxes()) do
            if entry.box.y ~= y then
                found[#found + 1], y = entry.text, entry.box.y
            else
                found[#found] = found[#found] .. " " .. entry.text
            end
        end
        return found
    end
    local function first()
        return (lines()[1] or ""):match("^%S+")
    end
    local function box(word)
        for _, entry in ipairs(boxes()) do
            if entry.text == word then
                return entry.box
            end
        end
    end
    local function has(pattern)
        return t:find_text(pattern, 1, true) ~= nil
    end
    local function menu(row)
        t:tap_text("^≡$")
        t:tap_text(row)
        t:wait(0.2)
    end

    -- the order, and an incomplete line
    words.old_file(words.old_book("other.html", "Another Book"), { { "sky", "The blue sky." } })
    words.add("zebra", "éxito", "Dog", "fox")
    words.show()
    t:shot("sorted")
    t:eq(table.concat(lines(), " / "), "Dog éxito fox / zebra", "in the order of the alphabet")
    local left = box("Dog").x
    t:eq(box("zebra").x, left, "the last line begins where the others do")
    t:eq(t:count_flashes(function()
        t:tap_text("^All")
    end), 0, "another tab comes without a flash")
    t:eq(table.concat(lines(), " / "), "Dog éxito fox / sky zebra", "with the words of all books")
    t:eq(box("sky").x, left, "also a line of two words begins on the left")

    -- selecting
    t:hold(box("Dog"))
    t:eq(t:count_flashes(function()
        t:tap(box("zebra"))
    end), 0, "a tap selects another word, without a flash")
    t:shot("selected")
    t:tap_text("^≡$")
    t:check(t:find_text("^2 word%(s%) selected$"), "two words are selected")
    t:key("Back")
    t:eq(t:n_windows(), 2, "the back key closes the menu")
    t:key("Back")
    t:eq(t:n_windows(), 2, "ends the selection, not the list")
    t:tap_text("^≡$")
    t:check(t:find_text("^Select multiple$"), "nothing is selected any more")
    t:tap_text("^Select multiple$")
    for _, word in ipairs({ "Dog", "éxito", "fox", "sky" }) do
        t:tap(box(word))
    end
    menu("^Delete selected$")
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:check(t:n_windows() == 2 and has("^Word Review %(1%)$"), "the selected words are deleted")
    t:shot("one")
    t:eq(table.concat(lines(), " / "), "zebra", "one word is left")
    t:eq(box("zebra").x, left, "on the left as well")
    t:key("Back")
    t:eq(t:n_windows(), 1, "the back key closes the list")

    -- many words
    local many = {}
    for i = 1, 200 do
        many[i] = ("word%03d"):format(i)
    end
    words.add(unpack(many))
    words.show()
    t:shot("many")
    local n = #lines()
    local W, H = Screen:getWidth(), Screen:getHeight()
    local function check_lines(where)
        local area, cut_off = view() or Screen:getSize(), nil
        for _, entry in ipairs(boxes()) do
            if entry.box.x < area.x or entry.box.x + entry.box.w > area.x + area.w
                or entry.box.y < area.y or entry.box.y + entry.box.h > area.y + area.h then
                cut_off = cut_off or entry.text
            end
        end
        t:check(not cut_off, where .. ": no word is cut off" .. (cut_off and " -- but " .. cut_off or ""))
    end
    check_lines("at the top")
    t:eq(first(), "word001", "the first word")
    t:swipe(W / 2, H * 0.8, W / 2, H * 0.3)
    local after_swipe = ("word%03d"):format(3 * n + 1)
    t:eq(first(), after_swipe, "a swipe up shows the next lines")
    check_lines("after a swipe")
    t:key("RPgFwd")
    t:eq(first(), ("word%03d"):format(6 * n + 1), "so does the page key")
    check_lines("after the page key")
    t:key("RPgBack")
    t:eq(first(), after_swipe, "and back")
    t:shot("scrolled")

    -- the list stays where it is
    local function check_place(what, change)
        local before = box(first()).y
        local word = first()
        change(word)
        t:wait(0.3)
        t:eq(first() .. " at " .. tostring((box(first()) or {}).y), word .. " at " .. before, what)
    end
    local function look_at(word)
        t:tap(box(word))
        t:wait(0.3)
        t:check(has("^See Definition$"), "the flashcard of " .. word)
        t:tap_text("Exit Flashcards")
    end
    check_place("the list stays where it is when a word is selected", function(word) t:hold(box(word)) end)
    check_place("when that ends", function() t:tap_text("^✕$") end)
    check_place("after a look at a flashcard", look_at)
    check_place("when a word is deleted", function()
        t:tap(boxes()[2].box)
        t:wait(0.3)
        t:tap_text("^Delete$") -- on the card
        t:wait(0.3)
        t:tap_text("^Delete$") -- in the message
    end)
    t:check(has("^Word Review %(200%)$"), "one of 201")
    t:drag(W / 2, H * 0.7, W / 2, H * 0.7 - 100)
    check_place("after dragging it a little, too", function()
        look_at(boxes()[4].text) -- not in the first line, which is only partly on the screen
    end)
    for _ = 1, 6 do
        t:key("RPgFwd")
    end
    check_lines("at the end")
    t:shot("end")
    t:check(box("zebra"), "the last word can be reached")
    check_place("and stays there", look_at)
    t:tap_text("^Mastered")
    t:check(has("^No words in this view$"), "another tab")
    t:tap_text("^All")
    t:eq(first(), "word001", "each tab begins at the top")

    -- the last words are deleted while they are on the screen
    for _ = 1, 6 do
        t:key("RPgFwd")
    end
    menu("^Select multiple$")
    for _, entry in ipairs(boxes()) do
        t:push_tap(entry.box)
        t:wait(0.1)
    end
    menu("^Delete selected$")
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:shot("shorter")
    t:check(#lines() >= n - 1, "then the list ends with a full screen of others -- " .. #lines() .. " lines")
    check_lines("at the new end")

    -- the screen gets another shape
    t:key("RPgBack")
    t:key("RPgBack")
    local before = first()
    local function resize(w, h)
        SDL.SDL.SDL_SetWindowSize(SDL.screen, w, h)
        t:wait_for(function() return Screen:getWidth() == w end, 5)
        t:wait(1)
    end
    resize(H, W)
    t:shot("turned")
    t:eq(first(), before, "after a rotation, it begins with the same word")
    check_lines("after a rotation")
    local button = t:find_text("^Flashcards$", 1, true).box
    t:check(button.x >= 0 and button.x + button.w <= H and button.y + button.h <= W, "the button at the bottom is on the screen")
    look_at(before)
    t:tap_text("^✕$")
    t:eq(t:n_windows(), 1, "and what can be touched is where it can be seen")
    resize(W, H)
end
