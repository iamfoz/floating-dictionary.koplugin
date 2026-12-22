-- KOReader's Markdown export works with highlights in our styles, and has a row for each of them.
return function(t)
    local ui = t:ui()
    local ReaderHighlight = require("apps/reader/modules/readerhighlight")
    for _, word in ipairs{ "river", "apple" } do
        local box = t:word_box(word)
        t:highlight(box, box, { drawer = word == "river" and "wavy_underline" or "grid", color = "yellow" })
    end

    local markdown = ui.exporter.targets.markdown
    local marks = markdown.settings.formatting_options
    for _, style in ipairs(ReaderHighlight.getHighlightStyles()) do
        t:check(marks[style[2]], style[2] .. " has a mark")
    end
    local menu = t:open_menu("Export highlights", "Choose formats and services", "Markdown")
    for _, text in ipairs(t:row_texts(menu)) do
        t:check(not text:find("%%") and not text:find("nil"), "readable: " .. text)
    end
    t:shot("options")
    t:close_windows()

    local books = {}
    for _, book in pairs(ui.exporter.parser:parseCurrentDoc(ui.view)) do
        books[#books + 1] = book
    end
    markdown.filepath = os.getenv("KO_HOME") .. "/notes"
    t:check(markdown:export(books), "the export succeeds")
    local file = io.open(markdown:getFilePath())
    local text = file:read("*a")
    file:close()
    t:check(text:find("++river++", 1, true), "an underlined highlight is underlined")
    t:check(text:find("*apple*", 1, true), "a filled one is in italics, like KOReader's own")
end
