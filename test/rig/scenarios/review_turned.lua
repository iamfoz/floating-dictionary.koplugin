--@settings { ["floatingdictionary_wordreview_on_open"] = true, ["floatingdictionary_wordreview_source_mode"] = "random" }
-- When a phone or tablet is turned, or the window of a computer gets another size, the review card closes: it was laid out
-- for the screen as it was.
return function(t)
    local ffi = require("ffi")
    local SDL = require("ffi/SDL3")
    pcall(ffi.cdef, "bool SDL_SetWindowSize(struct SDL_Window *window, int w, int h);")
    local Screen = require("device").screen
    local W, H = Screen:getWidth(), Screen:getHeight()
    local function resize(w, h)
        SDL.SDL.SDL_SetWindowSize(SDL.screen, w, h)
        t:wait_for(function() return Screen:getWidth() == w end, 5)
        t:wait(1)
    end

    t:check(#t:plugin().review_popup_stack == 1 and t:n_windows() == 2, "the review card is open")
    resize(H, W)
    t:shot("turned")
    t:eq(Screen:getWidth(), H, "the screen was turned")
    t:eq(t:n_windows(), 1, "the card is closed")
    t:eq(#t:plugin().review_popup_stack, 0, "and forgotten")

    t:close_windows()
    t:plugin():scheduleWordReview(false)
    t:wait(1)
    t:shot("wide")
    t:check(t:n_windows() == 2 and t:find_text("^Word to review$", 1, true), "another one can come")
    resize(W, H)
    t:eq(t:n_windows(), 1, "and closes when it is turned back")
end
