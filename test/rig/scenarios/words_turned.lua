-- The screen is turned while a window is open that was opened from the list of the words or from a flashcard. It stays on top,
-- and KOReader's menu, which it opens anew then, comes back below the list.
--@variants menu question flashcard browser
--@settings { ["floatingdictionary_save_destination"] = "word_review" }
return function(t)
    local ffi = require("ffi")
    local SDL = require("ffi/SDL3")
    pcall(ffi.cdef, "bool SDL_SetWindowSize(struct SDL_Window *window, int w, int h);")
    local UIManager = require("ui/uimanager")
    local Screen = require("device").screen
    local W, H = Screen:getWidth(), Screen:getHeight()
    local words = t:load("words")(t)
    words.add("river", "apple", "boat")
    if t.variant == "browser" then
        t:close_book()
        t:wait(0.5)
    end

    words.open_list()
    local list = t:top()
    if t.variant == "question" then
        words.menu("^Select multiple$")
        t:tap_text("^apple$")
        t:wait(0.2)
        words.menu("^Delete selected$")
    elseif t.variant == "flashcard" then
        t:tap_text("^apple$")
        t:wait(0.4)
        UIManager:show(require("ui/widget/textviewer"):new({ title = "Translation", text = "manzana" }))
    else
        t:tap(list.menu_button.image.dimen)
    end
    t:wait(0.3)

    local function order()
        local menu, names = (t:ui() or t:fm()).menu.menu_container, {}
        for _, window in ipairs(UIManager._window_stack) do
            local widget = window.widget
            names[#names + 1] = widget == menu and "menu" or widget == list and "list" or widget.is_panel_with_words and "flashcards"
                or widget == t:top() and "dialog" or nil
        end
        return table.concat(names, " ")
    end
    local expected = t.variant == "flashcard" and "menu list flashcards dialog" or "menu list dialog"
    t:eq(order(), expected, "the windows, from below to the top")
    local dialog = t:top()
    for _, size in ipairs({ { H, W }, { W, H } }) do
        SDL.SDL.SDL_SetWindowSize(SDL.screen, unpack(size))
        t:wait_for(function() return Screen:getWidth() == size[1] end, 5)
        t:wait(0.8)
        t:shot(size[1])
        t:eq(order(), expected, "turned: they are in the same order")
        t:check(t:top() == dialog, "the last one opened is on top")
        t:check(list.dimen.w == size[1] and list.dimen.h == size[2], "the list fills the screen")
    end
    UIManager:close(dialog)
    t:wait(0.3)
    if t.variant == "flashcard" then
        t:key("Back")
        t:wait(0.3)
    end
    t:check(t:top() == list, "closed one by one, they lead back to the list")
    t:check(t:find_text("^boat$"), "which shows the words")
end
