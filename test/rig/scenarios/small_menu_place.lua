--@size 1072x1448 600x800 1448x1072
--@variants near_word screen_edge mirrored koreader
--@book second.epub
-- The small menu stands beside the selected word, wherever that is on the page. It never hides the word, and it hides the
-- window with the definition only when there is no other room.
local Geom = require("ui/geometry")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")

return function(t)
    local W, H = Screen:getWidth(), Screen:getHeight()
    local margin = Screen:scaleBySize(10) -- that it keeps to the edges of the screen
    if t.variant == "screen_edge" then
        t:set("floatingdictionary_popup_position_mode", "screen_edge")
    elseif t.variant == "mirrored" then
        require("ui/bidi").setup("ar")
    elseif t.variant == "koreader" then
        t:set("floatingdictionary_enabled", false)
    end
    t:event("GotoPage", 3) -- text from top to bottom

    -- words from all over the page
    local words = {}
    for i, place in ipairs({ { 0.05, 0.1 }, { 0.2, 0.5 }, { 0.4, 0.9 }, { 0.5, 0.15 }, { 0.6, 0.5 }, { 0.75, 0.9 }, { 0.95, 0.15 }, { 0.95, 0.8 } }) do
        for y = H * place[1], H * (place[1] < 0.5 and 1 or 0), H * (place[1] < 0.5 and 0.01 or -0.01) do
            local hit = t:ui().document:getWordFromPosition({ x = W * place[2], y = y })
            if hit and hit.sbox and #hit.word > 2 and not hit.word:find("[%d%p]") then
                words[i] = { text = hit.word, box = Geom:new({ x = hit.sbox.x, y = hit.sbox.y, w = hit.sbox.w, h = hit.sbox.h }) }
                break
            end
        end
    end
    t:check(#words == 8 and words[8].box.y > H * 0.85 and words[1].box.y < H * 0.2, "words from all over the page")

    for i, word in ipairs(words) do
        t:hold(word.box)
        t:wait(0.3)
        local menu = t:small_menu()
        local name = i .. " " .. word.text .. " at " .. math.floor(word.box.x) .. "," .. math.floor(word.box.y)
        if not t:check(menu, name .. ": the small menu is open") then
            break
        end
        t:shot(i .. "_" .. word.text)
        local area = menu.card.dimen
        local window = t:card() and t:card().container.dimen or t:ui().dictionary.dict_window.dict_frame.dimen
        t:check(area.x >= 0 and area.y >= 0 and area.x + area.w <= W and area.y + area.h <= H, name .. ": all of it is on the screen")
        t:check(area:notIntersectWith(word.box), name .. ": it does not hide the word")
        -- the highest strip that the word and the window leave
        local top, bottom = math.min(window.y, word.box.y), math.max(window.y + window.h, word.box.y + word.box.h)
        local between = math.max(window.y - word.box.y - word.box.h, word.box.y - window.y - window.h)
        local room = math.max(top - margin, H - bottom - margin, between)
        t:check(room < area.h or area:notIntersectWith(window), name .. ": nor the window with the definition, as there is room")
        if room >= area.h then
            t:check(math.abs(area.x + area.w / 2 - word.box.x - word.box.w / 2) < math.max(area.w, word.box.w), name .. ": it is above or below the word")
        end
        if t:card() then
            local expected = t:card().area
            t:check(expected and expected.x == window.x and expected.y == window.y and expected.w == window.w and expected.h == window.h,
                name .. ": the card is where the menu took it to be")
        end
        t:close_windows()
        t:ui().highlight:clear()
    end

    -- The next entry may need a higher card, and the menu gets out of its way. If it need not, the screen does not flash there.
    if t:card() ~= nil or t.variant ~= "koreader" then
        t:event("GotoPage", 1)
        local river = t:word_box("river")
        t:hold(river)
        t:wait(0.3)
        local area, refreshed = t:small_menu().card.dimen:copy(), 0
        local refresh = UIManager._refresh
        UIManager._refresh = function(self, mode, region, ...)
            if mode and (not region or not region:notIntersectWith(area)) then
                refreshed = refreshed + 1
            end
            return refresh(self, mode, region, ...)
        end
        for _ = 1, 3 do
            t:card():onNextDictionary()
            t:wait(0.4)
        end
        UIManager._refresh = refresh
        t:check(t:small_menu().card.dimen:notIntersectWith(t:card().container.dimen), "after paging, the menu does not hide the card")
        if t:small_menu().card.dimen.y == area.y and area:notIntersectWith(t:card().container.dimen) then
            t:eq(refreshed, 0, "and the screen did not flash where it stands")
        end
        t:eq(t:n_windows(), 3, "there is still one of each")
    end
end
