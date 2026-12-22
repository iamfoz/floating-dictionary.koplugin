--@size 1072x1448 600x800
-- The flashcards: the word in its sentence, and the definitions.
return function(t)
    local words = t:load("words")(t)
    local Screen = require("device").screen
    local function has(pattern)
        return t:find_text(pattern, 1, true) ~= nil
    end
    -- "river 3/4": the word on the card, and the numbers in its corner
    local function card()
        local numbers
        for _, entry in ipairs(t:texts(true)) do
            if entry.text:find("^%d+/%d+$") then
                numbers = entry.text
            elseif numbers and entry.text ~= "›" then
                return entry.text .. " " .. numbers
            end
        end
    end
    -- The scroll bar of a long text: its low and high say which part is on the screen
    local function scroll_bar()
        local found
        t:walk(t:top(), function(widget)
            found = found or rawget(widget, "v_scroll_bar")
        end)
        return found or {}
    end
    local function swipe_across_text()
        local area = scroll_bar().touch_dimen
        words.swipe("left", (area.y + area.h / 2) / Screen:getHeight())
    end

    -- a word from the list
    words.add("river", "apple", "set", "stream", "dog")
    words.show()
    t:tap_text("^river$")
    t:wait(0.3)
    t:eq(card(), "river 3/5", "a tap on a word shows its card")
    t:eq(t:count_flashes(function()
        words.swipe("left")
    end), 0, "the next card comes without a flash")
    t:eq(card(), "set 4/5", "a swipe shows the next word")
    words.swipe("left")
    words.swipe("left")
    t:eq(card(), "apple 1/5", "the first word follows the last one")
    words.swipe("right")
    t:eq(card(), "stream 5/5", "and back")
    words.swipe("right")
    words.swipe("right")
    t:eq(t:count_flashes(function()
        t:tap_text("^See Definition$")
    end), 0, "the definition comes without a flash")
    t:eq(card(), "river 1/3", "the first one of three")
    t:check(has("^river\nA large natural stream of water%.\nA copious flow%.$"), "each meaning begins a new line")
    t:shot("definition")
    words.swipe("left")
    t:eq(card(), "river 2/3", "a swipe shows the next dictionary")
    t:tap_text("^›$")
    t:eq(card(), "river 3/3", "so does the arrow")
    words.swipe("left")
    t:eq(card(), "river 1/3", "the first one follows the last one")
    t:tap_text("Context")
    t:eq(card(), "river 3/5", "back to the sentence")

    -- a long definition
    words.swipe("left")
    t:tap_text("^See Definition$")
    t:shot("long")
    t:eq(scroll_bar().low, 0, "a long definition has a scroll bar")
    local area = scroll_bar().touch_dimen
    local x, bottom, top = Screen:getWidth() / 2, area.y + area.h * 0.8, area.y + area.h * 0.2
    t:swipe(x, bottom, x, top)
    local page = scroll_bar().low
    t:check(page and page > 0, "a swipe up shows more of it")
    t:key("RPgFwd")
    t:check(scroll_bar().low > page, "so does the page key")
    t:key("RPgBack")
    t:eq(scroll_bar().low, page, "and back")
    t:drag(x, bottom, x, top)
    local place = scroll_bar().low
    t:check(place > page, "and it can be dragged")
    t:tap_text("^Mark as Mastered$")
    t:check(has("Move to Review") and has("^Words mastered: 1$"), "a word can be marked as learnt")
    t:eq(scroll_bar().low, place, "while the definition stays where it is")
    t:shot("scrolled")
    swipe_across_text()
    t:eq(card(), "stream 5/5", "a swipe across it shows the next word")
    words.swipe("left")
    words.swipe("left")
    t:tap_text("^See Definition$")
    words.swipe("left")
    t:eq(card(), "dog 2/2", "the second dictionary has a long text")
    swipe_across_text()
    t:eq(card(), "dog 1/2", "and a swipe across that one shows the first one")

    -- learnt
    t:tap_text("^Words mastered")
    t:wait(0.3)
    t:check(has("^Mastered %(1%)$") and has("^set$") and not has("^dog$"), "the list shows the learnt words")
    t:shot("mastered")
    t:tap_text("^set$")
    t:wait(0.3)
    t:tap_text("Move to Review")
    t:check(has("^Mark as Mastered$") and has("^Words mastered: 0$"), "it can be taken back")
    t:key("Back")
    t:wait(0.3)
    t:check(has("^No words in this view$"), "back in the list")

    -- deleting
    t:tap_text("^All")
    t:tap_text("^apple$")
    t:wait(0.3)
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:check(t:find_text("^Delete \"apple\" from your saved words%?$"), "it asks first")
    t:tap_text("^Delete$")
    t:wait(0.3)
    t:check(has("^All %(4%)$") and not has("^apple$"), "and is a list without the word again")

    -- in a language that is written from right to left
    local BD = require("ui/bidi")
    BD.setup("ar")
    t:tap_text("^river$")
    t:wait(0.3)
    t:shot("mirrored")
    t:check(has("^Nobody said river until the evening came%.$"), "an English sentence still reads from left to right")
    words.swipe("right")
    t:eq(card(), "set 3/4", "a swipe to the right shows the next word")
    t:close_windows()
    BD.setup("en")
end
