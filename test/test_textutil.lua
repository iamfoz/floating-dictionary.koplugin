local TextUtil = require("textutil")

T.add("textutil: chars never splits a letter", function()
    T.eq(#TextUtil.chars("niño"), 4)
    T.eq(TextUtil.chars("éa")[1], "é")
    T.eq(table.concat(TextUtil.chars("a\255b\193c")), "abc", "bytes that are not UTF-8 are left out")
    T.eq(table.concat(TextUtil.chars("зде\209…")), "зде…", "so is a letter without its end")
    T.eq(table.concat(TextUtil.chars("a\224\128\128b\237\160\128c\244\144\128\128d\195\169\169")), "abcdé", "and what no letter has")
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

T.add("textutil: a word is found in its sentence", function()
    local function split(sentence, word)
        return table.concat({ TextUtil.splitAt(sentence, word) }, "|")
    end
    T.eq(split("The river ran.", "river"), "The |river| ran.", "in the middle")
    T.eq(split("River ran.", "river"), "|River| ran.", "at the beginning, whatever its case")
    T.eq(split("The sunset is set.", "set"), "The sunset is |set|.", "a whole word goes before a part of one")
    T.eq(split("The sunset.", "set"), "The sun|set|.", "but a part is better than nothing")
    T.eq(split("(the rivers)", "the rivers"), "(|the rivers|)", "several words between brackets")
    T.eq(split("El éxito fue grande.", "éxito"), "El |éxito| fue grande.", "with accents")
    T.eq(split("これは日本です。", "日本"), "これは|日本|です。", "without spaces")
    T.eq(split("100% sure", "100%"), "|100%| sure", "signs that mean something in a pattern")
    T.eq(TextUtil.splitAt("The river ran.", "stream"), nil, "a word that is not there")
    T.eq(TextUtil.splitAt("The river ran.", ""), nil, "no word")
    T.eq(TextUtil.splitAt("a", "a longer word"), nil, "a word longer than the sentence")
end)

T.add("textutil: a word is marked in all its places", function()
    local function mark(sentence, word)
        return TextUtil.mark(sentence, word, function(text) return "[" .. text .. "]" end)
    end
    T.eq(mark("The river joins the River, not the rivers.", "river"), "The [river] joins the [River], not the rivers.")
    T.eq(mark("Two rivers and more rivers.", "river"), "Two [river]s and more rivers.", "a part of a word only once")
    T.eq(mark("The river ran.", "stream"), "The river ran.", "a word that is not there")
    T.eq(mark("The river ran.", ""), "The river ran.", "no word")
    T.eq(mark("I don’t, and you don't.", "don't"), "I don’t, and you [don't].", "as it was saved")
    T.eq(mark("I don’t, and you don’t.", "don't"), "I [don’t], and you [don’t].", "or as it is printed")
end)

T.add("textutil: the order of words with accents", function()
    local words = { "zebra", "éxito", "fox", "dog", "niño", "œuvre", "nube", "река", "łódź", "exit", "lord" }
    table.sort(words, function(a, b) return TextUtil.sortKey(a) < TextUtil.sortKey(b) end)
    T.eq(table.concat(words, " "), "dog exit éxito fox łódź lord niño nube œuvre zebra река", "alphabetical")

    for _, sorted in ipairs({
        "αλάτι άνθρωπος βιβλίο όχι ψωμί ώρα",
        "ёлка ель жук искать йод яблоко",
        "гора ґанок день ехо єдиний зима ива інший їжак йод калина яблуко",
        "ấm anh ba đi em",
        "дом ђак ива јабука лист људи нога њива",
    }) do
        local shuffled = {}
        for word in sorted:gmatch("%S+") do
            table.insert(shuffled, 1, word)
        end
        table.sort(shuffled, function(a, b) return TextUtil.sortKey(a) < TextUtil.sortKey(b) end)
        T.eq(table.concat(shuffled, " "), sorted, "the order of the alphabet")
    end
end)

T.add("textutil: a word saved with a straight apostrophe", function()
    T.eq(table.concat({ TextUtil.splitAt("I don’t know.", "don't") }, "|"), "I |don’t| know.")
    T.eq(TextUtil.splitAt("I do not know.", "don't"), nil)
end)

T.add("textutil: a word that stands by itself in a headword", function()
    for _, pair in ipairs({ { "river", "river" }, { "Bank (2)", "bank" }, { "bank²", "bank" }, { "river bank", "river" },
        { "don’t", "don't" }, { "el río, los ríos", "río" }, { "(to) go", "go" } }) do
        assert(TextUtil.hasWord(pair[1], pair[2]), pair[1] .. " / " .. pair[2])
    end
    for _, pair in ipairs({ { "banker", "bank" }, { "river", "rivers" }, { "niño", "niñ" }, { "river", "" }, { "", "river" } }) do
        assert(not TextUtil.hasWord(pair[1], pair[2]), pair[1] .. " / " .. pair[2])
    end
end)

T.add("textutil: the marks around a word go, those inside it stay", function()
    for text, expected in pairs({
        ["mill,"] = "mill", ["“river”"] = "river", [" (the river) "] = "the river", ["¿río?"] = "río", ["— light…"] = "light",
        ["couldn’t"] = "couldn’t", ["well-known"] = "well-known", ["the river—which was high—"] = "the river—which was high",
        ["「川」"] = "川", ["…"] = "", [""] = "",
    }) do
        T.eq(TextUtil.trimPunctuation(text), expected, text)
    end
end)

T.add("textutil: words are counted without their marks", function()
    for text, count in pairs({
        [""] = 0, [" … "] = 0, ["—"] = 0,
        ["river"] = 1, ["river."] = 1, ["“river”"] = 1, ["¿río?"] = 1, ["— river"] = 1, ["river —"] = 1, ["well-known"] = 1, ["don’t"] = 1,
        ["the river"] = 2, ["the\194\160river"] = 2, ["the\nriver"] = 2, ["Mr. Smith"] = 2, ["niño, sí"] = 2, ["river—the"] = 2,
        ["川は大きな自然の流れです。"] = 1, ["日本語の辞書です。川は"] = 2, ["「はい」と言った"] = 2,
    }) do
        T.eq(TextUtil.countWords(text), count, text)
    end
end)
