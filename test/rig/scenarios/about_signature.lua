--@size 1072x1448 1264x1680 758x1024 600x800 1448x1072
--@variants normal big
--@settings { ["screen_dpi"] = os.getenv("FD_VARIANT") == "big" and 320 or os.getenv("EMULATE_READER_W") == "758" and 212 or nil }
-- The signature of the farewell on the About page never stands alone: at least two lines of the paragraph above it are in
-- the same view.
return function(t)
    t:tap_row(t:open_menu("Floating Dictionary"), "About")
    t:wait(0.5)
    local area, content = t:top().scroll_area, nil
    t:walk(area, function(widget)
        content = content or widget.align == "center" and #widget > 8 and widget
    end)
    local y, signature, line_height = 0, nil, nil
    for _, widget in ipairs(content) do
        if widget.text and widget.text:find("u/DisastrousPatience83", 1, true) then
            line_height = widget:getLineHeight()
            signature = y + widget:getSize().h - line_height
        end
        y = y + widget:getSize().h
    end
    local n = 0
    for view = 1, 15 do
        local top = area:getScrolledOffset().y
        local bottom = top + (area._crop_h_limited or area._crop_h)
        t:shot(view)
        if top <= signature and signature + line_height <= bottom then
            n = n + 1
            local lines = math.floor((signature - top) / line_height + 0.5)
            t:check(lines >= 3, "view " .. view .. ": " .. lines .. " lines above the signature") -- one of them is empty
        end
        area:onScrollPageDown()
        t:wait(0.1)
        if area:getScrolledOffset().y <= top then
            break
        end
    end
    t:check(n > 0, "the signature can be read")
end
