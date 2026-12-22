-- With many dictionaries on a slow reader a look-up takes seconds. A tap made out of impatience does not close the card
-- the moment it appears: KOReader drops such taps for its own window, too.
local Screen = require("device").screen
local ffi = require("ffi")

return function(t)
    pcall(ffi.cdef, "int usleep(unsigned int);")
    local dictionary = t:ui().dictionary
    local river = t:word_box("river")
    local x, y = Screen:getWidth() * 0.9, Screen:getHeight() * 0.9
    dictionary.rawSdcv = function(_, words) -- 3.4 seconds, with a tap in the middle
        ffi.C.usleep(1700000)
        t:push_tap(x, y)
        ffi.C.usleep(1700000)
        return false, { { { dict = "Rig English", word = words[1], definition = "a definition", is_html = false } } }
    end
    t:hold(river)
    t:wait(4.5)
    t:check(t:card_shows("a definition"), "the card is still there")
    t:tap(x, y)
    t:check(not t:card(), "and closes with the next tap")
end
