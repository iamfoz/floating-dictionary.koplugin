--@variants reader files ar
-- The About panel shows the version and the author's farewell, word for word. It also opens when another plugin has
-- modules with the names of ours, and in an interface that runs from right to left, the logo is still an "F".
return function(t)
    if t.variant == "ar" then
        require("ui/bidi").setup("ar")
    end
    -- KOReader keeps the modules of all plugins in one list.
    package.loaded["l10n"], package.loaded["updater"] = {}, {}
    local file = io.open(t:plugin().path .. "/about_text.txt", "rb")
    local farewell = file:read("*a")
    file:close()
    if t.variant == "files" then
        t:close_book()
    end

    t:tap_row(t:open_menu("Floating Dictionary"), "About")
    t:wait(0.5)
    t:shot("panel")
    local text = {}
    for _, entry in ipairs(t:texts(true)) do
        text[#text + 1] = entry.text
    end
    text = table.concat(text, "\n")
    t:check(text:find("Version %d+%.%d+%.%d+"), "the version is there")
    t:check(text:find("https://github.com/iamfoz/floating-dictionary.koplugin", 1, true), "and where the updates come from")
    local count = 0
    for paragraph in farewell:gmatch("[^\r\n]+") do
        count = count + 1
        t:check(text:find(paragraph, 1, true), "word for word: " .. paragraph:sub(1, 40))
    end
    t:eq(count, 5, "the paragraphs of the farewell")

    -- the logo is made of lines of text, one below the other
    local logo = t:walk(t:top(), function(w)
        return w[1] and rawget(w[1], "text") == "┏━━━━━━━━━"
    end)
    t:eq(#logo, 7, "the lines of the logo")
    local places = {}
    for i, line in ipairs(logo) do
        local paintTo = line.paintTo
        line.paintTo = function(self, bb, x, y)
            places[i] = { x = x, y = y, w = self:getSize().w, h = self:getSize().h }
            return paintTo(self, bb, x, y)
        end
    end
    require("ui/uimanager"):setDirty(t:top(), "ui")
    t:wait(0.3)
    local bb = require("device").screen.bb
    local function getFirstStroke(place)
        for x = place.x, place.x + place.w - 1 do
            for y = place.y, place.y + place.h - 1 do
                if bb:getPixel(x, y):getColor8().a < 0x80 then
                    return x
                end
            end
        end
    end
    local first = getFirstStroke(places[1])
    for i = 2, 7 do
        local stroke = getFirstStroke(places[i])
        t:check(math.abs(stroke - first) <= 1, "line " .. i .. " of the logo begins below the first one: " .. stroke .. ", " .. first)
    end

    t:tap_text("^Close$")
    t:wait(0.3)
    t:check(not t:find_text("no longer in this"), "Close closes it")
end
