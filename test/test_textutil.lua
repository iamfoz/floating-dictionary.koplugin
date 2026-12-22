local TextUtil = require("textutil")

T.add("textutil: chars never splits a letter", function()
    T.eq(#TextUtil.chars("niño"), 4)
    T.eq(TextUtil.chars("éa")[1], "é")
    T.eq(table.concat(TextUtil.chars("a\255b\193c")), "abc", "bytes that are not UTF-8 are left out")
end)

T.add("textutil: initial", function()
    T.eq(TextUtil.initial("highlight"), "H")
    T.eq(TextUtil.initial("中文"), "中")
    T.eq(TextUtil.initial(""), "?")
    T.eq(TextUtil.initial(nil), "?")
end)

T.add("textutil: forms of one word begin the same", function()
    for _, pair in ipairs({ { "sensata", "sensato" }, { "sensata", "sensatez" }, { "niñas", "niña" }, { "Casas", "casa" }, { "light", "light" } }) do
        assert(TextUtil.sameBeginning(pair[1], pair[2]), pair[1] .. " / " .. pair[2])
        assert(TextUtil.sameBeginning(pair[2], pair[1]), pair[2] .. " / " .. pair[1])
    end
    for _, pair in ipairs({ { "ripe", "river" }, { "horse", "house" }, { "cat", "catalogue" }, { "ñ", "n" }, { "", "" }, { "a", "" } }) do
        assert(not TextUtil.sameBeginning(pair[1], pair[2]), pair[1] .. " / " .. pair[2])
    end
end)

-- before, word, after, sentence
local SENTENCES = {
    { "The dog slept. The ", "river", " ran past the tree. It was cold.", "The river ran past the tree." },
    { "", "River", " water is cold.", "River water is cold." },
    { "set the table by the ", "light", ".\" It was late.", "set the table by the light.\"", cut = true },
    -- where a sentence starts and ends
    { "It was late! ", "She", " left. He stayed.", "She left." },
    { "Who? ", "Nobody", "… Then it rained.", "Nobody…" },
    { "He left. “The ", "light", " is on,” she said. “Good.”", "“The light is on,” she said." },
    { "“Why?” she ", "asked", ". “Because.”", "“Why?” she asked." },
    { "Era tarde. ¿Qué ", "palabra", " es esa? No sé.", "¿Qué palabra es esa?" },
    { "Es war spät. (Die ", "Tür", " war zu.) Er ging.", "(Die Tür war zu.)" },
    { "Chapter One\nThe ", "river", " ran.\nIt was", "The river ran." },
    { "我来了。他", "看", "书。我走了。", "他看书。" },
    -- a full stop that ends no sentence
    { "We met Dr. ", "Watson", " at 3.14 p.m. or so. He left.", "We met Dr. Watson at 3.14 p.m. or so." },
    { "I like J. R. R. ", "Tolkien", " a lot. You too?", "I like J. R. R. Tolkien a lot." },
    { "So do I. The ", "river", " is wide.", "The river is wide." },
    { "The ", "U.S.A", " is large. So is China.", "The U.S.A is large." },
    -- the word carries its own punctuation, as in a PDF
    { "He took the ", "light.", " Then he left.", "He took the light." },
    -- cut text is marked as such, a heading is not
    { "and the ", "river", " ran on and on", "…and the river ran on and on…" },
    { "The Old ", "River", "\nIt ran.", "The Old River" },
    { "one  two\t", "three", " \n", "…one two three" },
}

for index, case in ipairs(SENTENCES) do
    T.add("textutil: sentence " .. index, function()
        local expected = case.cut and "…" .. case[4] or case[4]
        T.eq(TextUtil.sentence(case[1], case[2], case[3], 300), expected)
    end)
end

T.add("textutil: a long sentence keeps whole words around the word", function()
    local before, after = ("alpha "):rep(40), (" omega"):rep(40)
    local text = TextUtil.sentence(before, "WORD", after, 60)
    assert(text:find("^…alpha .*alpha WORD omega.* omega…$"), text)
    assert(#TextUtil.chars(text) <= 62, #TextUtil.chars(text))
    -- the side with room to spare gives it to the other
    text = TextUtil.sentence("Short ", "WORD", after, 60)
    assert(text:find("^Short WORD omega"), text)
    assert(#TextUtil.chars(text) > 50, text)
end)

T.add("textutil: a word longer than the limit is kept whole", function()
    T.eq(TextUtil.sentence("aa ", "abcdefghij", " bb", 5), "…abcdefghij…")
end)
