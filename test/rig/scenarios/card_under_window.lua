--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "translate", "wikipedia" } }
-- An action of the small menu leaves the card open. While another window covers it, touches and keys are for that window only.
return function(t)
    local UIManager = require("ui/uimanager")
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    require("ui/translator").loadPage = function() return { { { "a translation", "river" } }, nil, "en" } end
    require("ui/wikipedia").searchAndGetIntros = function(_, text)
        return { { title = "An article", extract = "About " .. text .. ".", length = 2000, index = 0 } }
    end
    local function open()
        t:hold(t:word_box("river"))
        t:wait(0.6)
        t:check(t:small_menu() ~= nil, "the small menu stands beside the card")
    end

    open()
    t:key("RPgFwd")
    t:eq(t:card_counter(), "2/3", "page forward: the next entry, small menu or not")
    t:check(t:small_menu() ~= nil, "the menu stays")
    t:eq(t:n_duplicate_windows(), 0, "no window is there twice")
    t:key("RPgBack")
    t:eq(t:card_counter(), "1/3", "page back: the previous one")
    t:tap(1000, 1400)
    t:wait(0.4)
    t:check(not t:small_menu() and not t:card(), "one tap beside the two closes both")
    t:eq(t:n_windows(), 1, "nothing is left behind")
    t:check(not t:is_marked(t:word_box("river")), "the word is no longer marked")

    for _, name in ipairs({ "Translate", "Wiki" }) do
        open()
        local arrow = t:walk(t:card(), function(w) return w.onTapSelectButton and w.text == "N" end).dimen:copy()
        t:tap(t:walk(t:small_menu(), function(w) return w.callback and w.text == name end).dimen)
        t:wait_for(function() return t:n_windows() > 2 and t:top() ~= t:card() end)
        t:wait(0.5)
        t:shot(name)
        local window, card = t:top(), t:card()
        t:check(card ~= nil, name .. ": the card is still open under the window")
        t:key("RPgFwd")
        t:key("RPgFwd")
        t:check(t:top() == window, name .. ": the page buttons leave the window on top")
        t:check(t:card() == card, name .. ": and the card where it was")
        t:tap(arrow)
        t:wait(0.3)
        t:check(t:card() == card, name .. ": a tap on the window does not reach a button of the card under it")
        while t:n_windows() > 1 and t:top() ~= t:card() do
            UIManager:close(t:top())
            t:wait(0.2)
        end
        t:key("RPgFwd")
        t:eq(t:card_counter(), "2/3", name .. ": they turn the card again once the window is closed")
        t:close_card()
    end
end
