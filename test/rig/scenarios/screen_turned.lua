-- When a phone or tablet is turned, or the window of a computer gets another size, the card and the small menu close: the
-- word is somewhere else then, and they may not fit the screen any more.
--@settings { ["floatingdictionary_wordreview_on_open"] = true, ["floatingdictionary_wordreview_source_mode"] = "random" }
return function(t)
    local ffi = require("ffi")
    local SDL = require("ffi/SDL3")
    pcall(ffi.cdef, "bool SDL_SetWindowSize(struct SDL_Window *window, int w, int h);")
    local Screen = require("device").screen
    local function resize(w, h)
        SDL.SDL.SDL_SetWindowSize(SDL.screen, w, h)
        t:wait_for(function() return Screen:getWidth() == w end, 5)
        t:wait(1)
    end
    local W, H = Screen:getWidth(), Screen:getHeight()

    t:close_windows() -- the review card of opening the book
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(t:card() and t:small_menu(), "the card and the small menu are open")
    resize(H, W)
    t:eq(Screen:getWidth(), H, "the screen was turned")
    t:shot("turned")
    t:eq(t:n_windows(), 1, "both are closed")
    t:check(not t:ui().highlight.selected_text, "nothing is selected any more")

    t:hold(t:word_box("small"))
    t:wait(0.6)
    t:check(t:card() and t:small_menu(), "both open for the new page")
    for _, e in ipairs(t:texts(true)) do
        if e.box and (e.box.x < 0 or e.box.x + e.box.w > Screen:getWidth() or e.box.y + e.box.h > Screen:getHeight()) then
            t:check(false, "outside the screen: " .. e.text)
        end
    end
    t:close_windows()
    t:ui().highlight:clear()

    t:plugin():scheduleWordReview(false)
    t:wait(0.6)
    t:check(t:plugin().review_card, "the review card is open")
    resize(W, H)
    t:eq(t:n_windows(), 1, "it is closed, too")
    t:check(not t:plugin().review_card, "and forgotten")

    t:set("highlight_prompt", "style")
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:tap(t:walk(t:small_menu(), function(w) return w.callback and w.text == "Highlight" end).dimen)
    t:wait(0.4)
    resize(H, W)
    t:check(not t:card(), "the card closes while KOReader asks for the style of a highlight")
    t:tap_text("^Underline$")
    t:wait(0.5)
    t:eq(#t:ui().annotation.annotations, 1, "and the word gets the one that is picked")
end
