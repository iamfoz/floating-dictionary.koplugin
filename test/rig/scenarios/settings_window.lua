-- The window in which buttons and dictionaries are put in order is KOReader's own. It works with keys alone, in an interface that
-- runs from right to left, and with its own menu for sorting.
--@variants keys few_keys mirrored a_to_z
return function(t)
    if t.variant == "mirrored" then
        require("ui/bidi").setup("ar")
    end
    local menu = t:open_menu("Floating Dictionary", "Context menu")
    local function open()
        t:tap_row(menu, "Buttons shown in preview")
        t:wait(0.3)
    end
    if t.variant:find("keys") then
        local Device = require("device")
        local has_few_keys = t.variant == "few_keys" -- as on a PocketBook 614: arrows, OK and Menu
        require("ui/widget/focusmanager").FOCUS_ONLY_ON_NT = 0
        Device.isTouchDevice = function() return false end
        Device.hasDPad = function() return true end
        Device.hasKeys = function() return true end
        Device.hasKeyboard = function() return not has_few_keys end
        Device.hasScreenKB = function() return false end
        Device.hasFewKeys = function() return has_few_keys end
        open()
        local window = t:top()
        if has_few_keys then
            t:check(window.toast, "a message says which key ticks")
            local stack = require("ui/uimanager")._window_stack
            window = stack[#stack - 1].widget
            window.key_events.FocusLeft = nil -- which a real one does not have
            t:shot("hint")
            t:wait(2.5)
        end
        t:key("Down")
        t:key("Down") -- to "Fulltext search"
        if has_few_keys then
            t:key("Left")
        else
            t:key("Press", "Shift")
        end
        t:eq(t:sort_state(), "+Previous result, +Highlight, -Fulltext search, +Wikipedia, +Save for review, +Translate, +Next result",
            "a button is switched off")
        t:key("Down") -- KOReader starts at the top again
        t:key("Down")
        if has_few_keys then
            t:key("Press") -- takes hold of it
            window:moveItem(1) -- as the arrow at the bottom does
            t:key("Press")
        else
            t:key("Down", "Shift")
        end
        t:eq(t:sort_state(), "+Previous result, +Highlight, +Wikipedia, -Fulltext search, +Save for review, +Translate, +Next result",
            "and moved")
        t:shot("keys")
        local function go(key, is_there)
            for _ = 1, 12 do
                if is_there(window:getFocusItem()) then
                    return
                end
                t:key(key)
            end
        end
        for _ = 1, 2 do -- the button stays where it is, and the window closes
            go("Down", function(item) return item.icon end) -- the buttons at the bottom
            go("Right", function(item) return item == window.footer_ok end)
            t:key("Press")
        end
        t:check(t:top() ~= window, "✓ closes the window")
    elseif t.variant == "mirrored" then
        open()
        t:sort_tick("Wikipedia")
        t:sort_move("Translate", -4)
        t:shot("mirrored")
        t:eq(t:sort_state(), "+Previous result, +Translate, +Highlight, +Fulltext search, -Wikipedia, +Save for review, +Next result",
            "a tap ticks, and arrows move")
        t:sort_close(true)
    else
        open()
        t:sort_tick("Highlight")
        t:tap(t:top().title_bar.left_button.dimen)
        t:wait(0.3)
        t:tap_text("^Sort Z to A$")
        t:wait(0.3)
        t:eq(t:sort_state(), "+Wikipedia, +Translate, +Save for review, +Previous result, +Next result, -Highlight, +Fulltext search",
            "from Z to A, each with its tick")
        t:shot("sorted")
        t:sort_close(true)
    end

    t:close_windows()
    t:hold(t:word_box("river"))
    t:wait(0.5)
    local ids = {}
    for _, row in ipairs(t:card().button_rows) do
        for _, button in ipairs(row.buttons) do
            ids[#ids + 1] = button.id
        end
    end
    t:eq(table.concat(ids, " "), ({
        keys = "nav_prev highlight wikipedia vocabulary translate nav_next",
        few_keys = "nav_prev highlight wikipedia vocabulary translate nav_next",
        mirrored = "nav_prev translate highlight search_book vocabulary nav_next",
        a_to_z = "wikipedia translate vocabulary nav_prev nav_next search_book",
    })[t.variant], "the buttons on the card")
end
