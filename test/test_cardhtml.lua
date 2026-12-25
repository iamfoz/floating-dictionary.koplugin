-- The page that the card shows, see cardhtml.lua.
local CardHtml = require("cardhtml")

T.add("cardhtml: signs that mean something in HTML are written out", function()
    T.eq(CardHtml.escape([[a < b & "c" > d]]), "a &lt; b &amp; &quot;c&quot; &gt; d")
    T.eq(CardHtml.escape(nil), "")
end)

T.add("cardhtml: plain text keeps its line breaks and indents", function()
    T.eq(CardHtml.fromText("one\r\n  two\n\n\tthree\n\n"),
        '<div class="floatingdictionary-text">one\n  two\n\n    three</div>')
    T.eq(CardHtml.fromText("a <b> & c"), '<div class="floatingdictionary-text">a &lt;b&gt; &amp; c</div>')
end)

T.add("cardhtml: each line of a text with Hebrew or Arabic has its own direction", function()
    local line = '<div class="floatingdictionary-text" dir="auto">%s</div>'
    T.eq(CardHtml.fromText("נהר (river)\n\n  نهر"), line:format("נהר (river)") .. line:format("&#160;") .. line:format("  نهر"))
    T.eq(CardHtml.fromSentence("הנהר זרם", "זרם"), line:format("הנהר <b>זרם</b>"))
    for _, text in ipairs({ "río", "река", "ποταμός", "แม่น้ำ", "川" }) do
        T.eq(CardHtml.fromText(text), '<div class="floatingdictionary-text">' .. text .. "</div>", "all others stay in one piece")
    end
end)

T.add("cardhtml: HTML is told from plain text", function()
    for text, expected in pairs({
        ["<p>one</p>"] = true, ["one<br/>two"] = true, ["one</i>"] = true,
        ["a < b and c > d"] = false, ["one &amp; two"] = false, [""] = false, ["x <= y, <3"] = false,
    }) do
        T.eq(CardHtml.isHtml(text), expected, text)
    end
end)

T.add("cardhtml: a pronunciation comes away cleanly or not at all", function()
    local function take(html)
        local pron, rest = CardHtml.takePronunciation(html)
        return tostring(pron) .. "|" .. rest
    end
    T.eq(take('<b>river</b> <span class="pron">/x/</span> <p>water</p>'), "/x/|<b>river</b>  <p>water</p>")
    T.eq(take('<span class="hw">a</span><span class="big pron x"> /x/ </span>b'), '/x/|<span class="hw">a</span>b')
    for _, html in ipairs({
        '<b>river</b> [<span class="pron">x</span>] water', -- in brackets
        '<b>river</b> (<span class="pron">x</span>, noun) water', -- first in brackets
        '<b>river</b> <span class="pron">/<i>x</i>/</span> water', -- with something inside
        '<span class="pron">x</span> or <span class="pron">y</span> water', -- one of two
        '<span class="pron"> </span> water', -- empty
        '<span class="pronoun">I</span> water', -- something else
        ("word "):rep(100) .. '<span class="pron">x</span>', -- far down in the entry
        "water", "",
    }) do
        T.eq(take(html), "nil|" .. html, html)
    end
end)

T.add("cardhtml: the style sheet of a dictionary comes last, and ours stands in when there is none", function()
    local sheet = ".hw { color: red }"
    local own = CardHtml.getCss({ face = "F", html = '<span class="hw">a</span>', css = sheet })
    T.eq(own:sub(-#sheet), sheet, "the dictionary's own sheet is last")
    T.eq(own:find("p, dl", 1, true), nil, "and the paragraphs are left to it")
    local plain = CardHtml.getCss({ face = "F", html = '<p>a</p>' })
    T.eq(plain:find(".phg", 1, true), nil, "no rules for class names that are not there")
    local known = CardHtml.getCss({ face = "F", html = '<span class="hw">a</span>' })
    T.eq(known:find(".phg", 1, true) ~= nil, true, "rules for the known class names")
end)

T.add("cardhtml: justified lines and the Kindle look", function()
    local function has(fields, text)
        fields.face, fields.html = "F", ""
        return CardHtml.getCss(fields):find(text, 1, true) ~= nil
    end
    T.eq(has({ justify = true }, "text-align: justify"), true)
    T.eq(has({}, "text-align: justify"), false)
    T.eq(has({ style_id = "kindle" }, "font-style: italic"), true)
    T.eq(has({ style_id = "kobo" }, "font-style: italic"), false)
end)

T.add("cardhtml: a sentence with its word in bold", function()
    T.eq(CardHtml.fromSentence("Rivers & <seas>.", "rivers"),
        '<div class="floatingdictionary-text"><b>Rivers</b> &amp; &lt;seas&gt;.</div>', "the word as it is printed")
    T.eq(CardHtml.fromSentence("The amp & the <amp>.", "amp"),
        '<div class="floatingdictionary-text">The <b>amp</b> &amp; the &lt;<b>amp</b>&gt;.</div>', "in all its places")
    T.eq(CardHtml.fromSentence("Nothing here.", "river"),
        '<div class="floatingdictionary-text">Nothing here.</div>', "a sentence without it")
end)

T.add("cardhtml: recordings that nothing can play are left out", function()
    for text, expected in pairs({
        ["<rref>river.wav</rref><b>river</b>"] = "<b>river</b>",
        ["[s]river.WAV[/s] a stream"] = " a stream",
        ['<a href="sound://river.mp3"><img src="spk.png"/></a> a stream'] = " a stream",
        ["<a class='s' href='river.ogg'>river.ogg</a>x"] = "x",
        ['<a href="sound://river.mp3">/ˈrɪvə/</a>'] = "/ˈrɪvə/",
        ['<a name="x"/><a href="sound://y">y.wav</a>z'] = '<a name="x"/>z',
        ["<rref>pic.jpg</rref>"] = "<rref>pic.jpg</rref>",
        ['<a href="bword://river">river</a>'] = '<a href="bword://river">river</a>',
        ["The ending .wav, [s] and [s]trong[/s]"] = "The ending .wav, [s] and [s]trong[/s]",
    }) do
        T.eq(CardHtml.withoutSounds(text), expected, text)
    end
    T.eq(CardHtml.withoutSounds(nil), "")
end)
