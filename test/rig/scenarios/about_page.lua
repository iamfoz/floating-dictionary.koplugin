--@variants reader files ar es
--@settings { ["language"] = os.getenv("FD_VARIANT") == "es" and "es" or "en" }
-- The About page is in memory of the reader who created the plugin: it names them, and shows their farewell word for word,
-- in every language. No line of it is cut in two, and touch and keys lead through it and out of it.
return function(t)
    local ffi = require("ffi")
    local SDL = require("ffi/SDL3")
    pcall(ffi.cdef, "bool SDL_SetWindowSize(struct SDL_Window *window, int w, int h);")
    local Device = require("device")
    local Screen = Device.screen
    if t.variant == "ar" then
        require("ui/bidi").setup("ar")
    end
    -- KOReader keeps the modules of all plugins in one list, and another plugin has some with the names of ours.
    package.loaded["l10n"], package.loaded["updater"] = {}, {}

    local file = io.open(t:plugin().path .. "/about_text.txt", "rb")
    local farewell = file:read("*a")
    file:close()
    if t.variant == "files" then
        t:close_book()
    end

    local function open()
        t:close_windows()
        t:tap_row(t:open_menu(t.variant == "es" and "Diccionario Flotante" or "Floating Dictionary"),
            t.variant == "es" and "Acerca de" or "About")
        t:wait(0.5)
        return t:top()
    end
    local function isOpen()
        return t:find_text("DisastrousPatience83") ~= nil
    end

    -- what it says
    local page = open()
    local text = {}
    for _, entry in ipairs(t:texts(true)) do
        text[#text + 1] = entry.text
    end
    text = table.concat(text, "\n")
    t:check(text:find(t.variant == "es" and "En memoria de DisastrousPatience83" or "In memory of DisastrousPatience83", 1, true),
        "it names the reader who created the plugin")
    t:check(text:find(t.variant == "es" and "Versión %d+%.%d+%.%d+" or "Version %d+%.%d+%.%d+"), "and the version")
    t:check(text:find("GNU Affero General Public License", 1, true), "and the licence")
    t:check(text:find("https://github.com/iamfoz/floating-dictionary.koplugin", 1, true), "and where the updates come from")
    local n = 0
    for paragraph in farewell:gmatch("[^\r\n]+") do
        n = n + 1
        t:check(text:find(paragraph, 1, true), "word for word: " .. paragraph:sub(1, 40))
    end
    t:eq(n, 5, "the paragraphs of the farewell")

    -- every line of it can be read
    local area = page.scroll_area
    local shown = 0 -- as far as the pages have shown it
    for view = 1, 9 do
        t:shot("view" .. view)
        local top = area:getScrolledOffset().y
        local bottom = top + (area._crop_h_limited or area._crop_h)
        local starts, ends = false, bottom >= area[1]:getSize().h
        for _, row in ipairs(area.step_scroll_grid) do
            starts = starts or row.top == top
            ends = ends or row.top == bottom or row.bottom + 1 == bottom
        end
        t:check(starts and ends and top <= shown, "view " .. view .. " has whole lines, and leaves none out")
        shown = bottom
        if shown >= area[1]:getSize().h then
            break
        end
        t:key("RPgFwd")
        t:wait(0.3)
    end
    t:check(shown >= area[1]:getSize().h, "the page keys lead to the end")
    for _ = 1, 9 do
        t:key("RPgBack")
    end
    t:eq(area:getScrolledOffset().y, 0, "and back to the beginning")

    -- touch
    local frame = page.frame.dimen
    t:check(frame.x > 0 and frame.y > 0 and frame.x + frame.w < Screen:getWidth() and frame.y + frame.h < Screen:getHeight(),
        "there is free space around it")
    t:swipe(frame.x + frame.w / 2, frame.y + frame.h * 0.7, frame.x + frame.w / 2, frame.y + frame.h * 0.2)
    t:wait(0.3)
    t:check(area:getScrolledOffset().y > 0, "a swipe scrolls it")
    t:tap(frame.x + frame.w / 2, frame.y + frame.h / 2)
    t:wait(0.3)
    t:check(isOpen(), "a tap on the text does nothing")
    t:tap(Screen:getWidth() / 2, Screen:getHeight() - 2)
    t:wait(0.3)
    t:check(not isOpen(), "a tap beside it closes it")
    open()
    t:tap_text(t.variant == "es" and "^Cerrar$" or "^Close$")
    t:wait(0.3)
    t:check(not isOpen(), "the button closes it")
    open()
    t:key("Back")
    t:check(not isOpen(), "the back key closes it")

    -- only four direction keys and one to press
    Device.hasDPad = function() return true end
    area = open().scroll_area
    t:key("Down")
    t:check(area:getScrolledOffset().y > 0, "the key down scrolls it")
    t:key("Up")
    t:eq(area:getScrolledOffset().y, 0, "the key up leads back")
    t:key("Press")
    t:check(not isOpen(), "the middle key closes it")

    -- turned
    open()
    local W, H = Screen:getWidth(), Screen:getHeight()
    SDL.SDL.SDL_SetWindowSize(SDL.screen, H, W)
    t:wait_for(function() return Screen:getWidth() == H end, 5)
    t:wait(1)
    t:shot("turned")
    frame = t:top().frame and t:top().frame.dimen
    t:check(frame and frame.x > 0 and frame.y > 0 and frame.x + frame.w < H and frame.y + frame.h < W,
        "turned, it fits the screen again")
    t:tap_text(t.variant == "es" and "^Cerrar$" or "^Close$")
    t:wait(0.3)
    t:check(not isOpen(), "and the button closes it")
end
