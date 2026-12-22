--@book rig.pdf
--@settings { highlight_write_into_pdf = true }
-- Highlights in our styles are written into a PDF file like those in KOReader's closest style: a line stays a line.
return function(t)
    local ui = t:ui()
    local UNDERLINE, FILL = 9, 8 -- the numbers that MuPDF has for them
    local cases = {
        { word = "mill", style = "underscore", type = UNDERLINE },
        { word = "river", style = "wavy_underline", type = UNDERLINE },
        { word = "bridge", style = "grid", type = FILL },
    }
    for _, case in ipairs(cases) do
        case.box = t:word_box(case.word)
    end
    for _, case in ipairs(cases) do
        ui.view.highlight.saved_drawer = case.style
        ui.view.highlight.saved_color = "yellow"
        t:hold(case.box)
        t:tap_action("highlight")
        t:wait(0.3)
        t:close_windows()
    end
    t:repaint()
    t:shot("highlighted")

    local annotations = ui.document:getEmbeddedAnnotations()[1]
    t:eq(#annotations, #cases, "all highlights are in the file")
    for _, case in ipairs(cases) do
        local found
        for _, annotation in ipairs(annotations) do
            local box = ui.view:pageToScreenTransform(1, require("ui/geometry"):new(annotation.boxes[1]))
            if math.abs(box.x - case.box.x) < 6 and math.abs(box.y - case.box.y) < 10 then
                found = annotation.type
            end
        end
        t:eq(found, case.type, case.style .. " in the file")
    end
    for _, item in ipairs(ui.annotation.annotations) do
        t:check(item.text:find("mill") or item.drawer == "wavy_underline" or item.drawer == "grid", item.text .. " keeps its style: " .. item.drawer)
    end
end
