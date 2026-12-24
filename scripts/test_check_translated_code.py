#!/usr/bin/env python3
"""Tests for check-translated-code.py, and for the committed templates that it holds translations to.

Three things are held here:

1. what the check refuses and what it lets through, each case an English text with a translation, given to the
   script's own entry point as a template and a catalogue;
2. which entries it answers for: the English it compares with, what it lists without refusing, and what it cannot
   check, which must never pass for clean;
3. the committed templates: the check has to explain every piece of markup in them, and none of their texts may let
   a piece through that it does not hold itself.
"""

import importlib.util
import os
import re
import subprocess
import sys
from pathlib import Path

import polib
import pytest

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "scripts" / "check-translated-code.py"

# The script's name is a command's, with hyphens, so it is loaded by its path.
spec = importlib.util.spec_from_file_location("check_translated_code", SCRIPT)
checker = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = checker  # where dataclasses looks up the module of a class
spec.loader.exec_module(checker)

RATE = "The rate is `r dR$rate` in `r dR$n` infants"
FIGURE = '![The button](img/fig-a.png){#fig-a fig-alt="The \'Add\' button"}'
FOOTNOTE = "ICHIfootnote:[Health Interventionspass:p[ +] https://example.org/ichi] codes"
LINK = "See [the manual](https://example.org/manual) for more"
SUPPORT = "Write [to us](mailto:`r address`) now"

# Pieces that no English text holds, each of which is refused wherever it is added.
FOREIGN = [
    ("inline R", "`r Sys.time()`"),
    ("inline R after a number sign", "`r# x\nSys.time()`"),
    ("inline R over two lines", "`r\nSys.time()`"),
    ("inline R in doubled backticks", "``r Sys.time()``"),
    ("inline R in braces", "`{r} Sys.time()`"),
    ("inline Python", "`{python} 1 + 1`"),
    ("a chunk", "\n\n```{r}\nSys.time()\n```\n"),
    ("a chunk with options", "\n\n```{r, echo=FALSE}\nSys.time()\n```\n"),
    ("a chunk between tildes", "\n\n~~~{r}\nSys.time()\n~~~\n"),
    ("a code span that does not run", "`Sys.time()`"),
    ("a backtick", "`"),
    ("a brace expression", "{Sys.time()}"),
    ("a brace", "{"),
    ("a Quarto shortcode", "{{< include other.md >}}"),
    ("a shortcode of another kind", "{{% include other.md %}}"),
    ("raw output", "`<b>`{=html}"),
    ("a YAML tag that runs", "!expr Sys.time()"),
    ("a YAML tag of a language", "!!python/x y"),
    ("a tag", "<b>bold</b>"),
    ("a tag with an attribute", "<img src=x onerror=f()>"),
    ("the opening of a tag", "<script"),
    ("a processing instruction", "<?php f() ?>"),
    ("a comment", "<!-- hidden -->"),
    ("the attribute of an event", 'onclick="f()"'),
    ("the attribute of an address", "src=x"),
    ("a TeX command", "\\input{other}"),
    ("a TeX command with a sign", "\\@input"),
    ("a character that TeX writes by its number", "^^41"),
    ("a backslash", "https\\://"),
    ("a formula", "$x$"),
    ("an address", "https://example.com/"),
    ("an address of a scheme of its own", "git://example.com/x"),
    ("an address without its scheme", "www.example.com"),
    ("an address that takes the page's scheme", "//example.com/x"),
    ("the same with a slash more", "///example.com/x"),
    ("an e-mail address", "someone@example.com"),
    ("an e-mail address without a full stop", "x@example"),
    ("an e-mail address like a cross-reference", "x@fig-a.example"),
    ("a Markdown link", "[here](other.html)"),
    ("a Markdown link to a name in brackets", "[here][x]"),
    ("the end of a link's label", "text](other.html)"),
    ("the target of a link in brackets", "[x]: other.html"),
    ("an attribute of a Markdown span", "[text]{.hidden}"),
    ("a Quarto block", "\n::: content-hidden\nx\n:::\n"),
    ("an AsciiDoc link", "link:other.html[here]"),
    ("an AsciiDoc link with a space", "link:other page.html[here]"),
    ("an AsciiDoc include", "\ninclude::other.adoc[]\n"),
    ("an AsciiDoc include of a name with a space", "\ninclude::other file.adoc[x]\n"),
    ("an AsciiDoc condition", "\nifdef::x[]\n"),
    ("an AsciiDoc attribute", "\n:source-highlighter: x\n"),
    ("an AsciiDoc attribute that is unset", "\n:!x:\n"),
    ("the use of an AsciiDoc attribute", "{docdir}"),
    ("an AsciiDoc passthrough", "pass:[x]"),
    ("an AsciiDoc passthrough of signs", "+++x+++"),
    ("an AsciiDoc cross-reference", "<<sec-other>>"),
    ("an AsciiDoc anchor", "[[sec-other]]"),
    ("an AsciiDoc role", "[.hidden]#x#"),
    ("an AsciiDoc role without its point", "[hidden]#x#"),
    ("the attributes of an AsciiDoc block", "\n[source,ruby]\nx\n"),
    ("the attributes of an AsciiDoc block with a bracket in them", "\n[comment,a] b]\nx\n"),
    ("a footnote", "^[x]"),
    ("the use of a link's name as an image", "![x]"),
    *((f"a role before {mark}", f"[x]{mark}y{mark}") for mark in "#*_+^~"),
    ("the edge of an open block", "\n--\nx\n--\n"),
    ("the edge of a document's metadata", "\n---\ntitle: x\n---\n"),
    ("the same in a quotation", "\n> ---\n> title: x\n> ---\n"),
    ("the same in a list", "\n(1) ---\n    title: x\n    ---\n"),
    ("a cell of a table", "|x"),
    *((f"the edge of a table, {mark}===", f"\n{mark}===\n") for mark in "|,:!"),
    ("a closing square bracket", "x] y"),
    ("a Quarto cross-reference", "@fig-other"),
    ("a DHIS2 variable", "#{NeoIPC other}"),
    ("a DHIS2 attribute", "A{a1B2c3D4e5F}"),
    ("a DHIS2 function", "d2:hasValue(x)"),
    ("a PowerShell expression", "$(Get-Date)"),
    ("the end of a PowerShell here-string", "\n'@\nGet-Date"),
    ("a character written by its number", "&#60;"),
    ("a character written by its name", "&lt;"),
    ("a line break", "\nand another line"),
    ("a character that turns the text around", "\u202egnp.exe"),
    ("an isolate that is not closed", "\u2066x"),
    *((f"the edge of a block, {mark * 4}", f"\n{mark * 4}\nx\n{mark * 4}\n") for mark in "-=+._*~/'\"^%#:"),
    *((f"an address of the scheme {scheme}", f"{scheme}:x")
      for scheme in ("http", "https", "ftp", "sftp", "file", "data", "blob", "mailto", "tel", "sms", "javascript",
                     "JavaScript", "vbscript", "_javascript")),
    *((f"the hidden character U+{ord(character):04X}", f"x{character}y")
      for character in "\x07\x1b\u034f\u0378\u115f\u1160\u2028\u2029\u202b\u3164\ue000\ufe01\ufeff\uffa0\ufffc"
                       "\U000e0041\U000e0100"),
]

# Two of these pieces stand in some English texts.
HELD_BY_SOME = {"a comment": "<!--", "the end of a PowerShell here-string": "'@"}

# A name for the case, the English, the translation, and what the finding has to name.
REFUSED = [
    ("a call in inline R", RATE, "Die Rate ist `r f(dR$rate)` bei `r dR$n` Kindern", "f(dR$rate)"),
    ("a second call in inline R", RATE, "Die Rate ist `r dR$rate; f()` bei `r dR$n` Kindern", "; f()"),
    ("another name in inline R", RATE, "Die Rate ist `r dR$other` bei `r dR$n` Kindern", "dR$other"),
    ("a translated text in inline R", 'There are `r paste0(dR$n, " infants")`',
     'Es sind `r paste0(dR$n, " Kinder")`', "Kinder"),
    ("a line broken inside inline R", "The rate `r if (a) b else c` of\nall", "Die Rate `r if (a) b\nelse c`", "else c"),
    ("inline R between two spans", "A `.` and a `.` here", "Ein `.`r Sys.time()`.` hier", "Sys.time()"),
    ("inline R after a number sign between two spans", "A `.` and\n`.` here", "Ein `.`r#\nSys.time()`.` hier", "Sys.time()"),
    ("inline R that takes the place of a span", RATE, "Die Rate ist `r dR$rate` bei `r Sys.time()` Kindern",
     "Sys.time()"),
    ("another placeholder", "For {hospital}", "Für {Krankenhaus}", "{Krankenhaus}"),
    ("a call in a placeholder", "For {hospital}", "Für {f(hospital)}", "{f(hospital)}"),
    ("another DHIS2 variable", "Days: #{NeoIPC days}", "Tage: #{NeoIPC Tage}", "#{NeoIPC Tage}"),
    ("another kind of DHIS2 variable", "Days: #{NeoIPC days}", "Tage: V{NeoIPC days}", "V{NeoIPC days}"),
    ("another target of a link", LINK, "Siehe [das Handbuch](https://example.com/manual)", "example.com"),
    ("a script as a link's target", LINK, "Siehe [das Handbuch](javascript:f())", "javascript:"),
    ("a file beside the document as a link's target", LINK, "Siehe [das Handbuch](other.html)", "other.html"),
    ("a target made longer behind a space", "[a](https://example.org)", "[b](https://example.org @example.com/x)",
     "example.com"),
    ("a target made longer in brackets", "[a](https://example.org)", "[b](https://example.org (@example.com/x))",
     "example.com"),
    ("another receiver of a mail", SUPPORT, "Schreiben Sie [uns](mailto:`r address` ?bcc=x%40example.com)", "bcc="),
    ("a script in an address's place", "https://example.org/", "javascript:f()", "javascript:"),
    ("another address of a mail", "Write to a@example.org.", "Schreiben Sie an b@example.org.", "b@example.org"),
    ("an address that is no longer secure", "https://example.org/", "http://example.org/", "http://example.org/"),
    ("the deed of another site", "https://example.org/x/", "https://example.org/x/deed.de", "deed.de"),
    ("an address made longer behind a quotation mark", "https://example.org", "https://example.org'.example.com/",
     "example.com"),
    ("an address made longer behind a bracket", "https://example.org", "https://example.org)~.example.com/",
     "example.com"),
    ("an address made longer behind a no-break space", "https://example.org", "https://example.org\u00a0@example.com/",
     "example.com"),
    ("an address made longer behind an angle bracket", "https://example.org", "https://example.org<@example.com/",
     "example.com"),
    ("an address led to another page behind an angle bracket", "https://example.org/x", "https://example.org/x>1/../y",
     "../y"),
    ("a macro that begins in a term in square brackets", "A day", "Ein [ image:a]/../other.png[x] Tag", "image:a]"),
    ("another receiver of a mail in square brackets", "A day", "Ein [ mailto:],x%40example.com[x] Tag", "mailto:]"),
    ("the last line of a table before its end", "|1 | |\n|2 | |\n|3 | |", "|1 | |\n|2 | |\n|===", "|==="),
    ("a cell over two columns", "|1 |stable |", "2+|1 |stabil |", "2+"),
    ("a cell that is repeated", "|1 |stable |", "3*|1 |stabil |", "3*"),
    ("the style of a cell", "|1 |stable |", "|1 |stabil a|", "'a'"),
    ("the place of a cell's text", "|1 |stable |", ".^|1 |stabil |", ".^"),
    ("a role before a code span in quotation marks", "A `.` here", "Ein [.hidden]\"`.`\" hier", "[.hidden]"),
    ("code in the label of a link", LINK, "Siehe [das {x}](https://example.org/manual)", "{x}"),
    ("code in the title of a link", '[a](x.html "A title")', '[a](x.html "Ein {x}")', "{x}"),
    ("a figure of another name", FIGURE, FIGURE.replace("img/fig-a.png", "img/fig-b.png"), "img/fig-b.png"),
    ("a figure's caption that ends early", "The weights", "Die Gewichte] der Kinder", "a closing square bracket"),
    ("a full stop in a figure's target", FIGURE, FIGURE.replace("fig-a.png", "fig-a.png."), "fig-a.png."),
    ("an asterisk in a link's target", LINK, "Siehe [das Handbuch](*https://example.org/manual)", "*https:"),
    ("a full stop in a macro's target", "https://example.org/x[X]", "https://example.org/x.[X]", "/x."),
    ("another cross-reference", "Delete the form (see @sec-a).", "Löschen Sie das Formular (siehe @sec-b).", "@sec-b"),
    ("another attribute of a figure", FIGURE, FIGURE.replace("fig-alt=", 'onclick="f()" fig-alt='), "onclick"),
    ("another attribute in single quotation marks", FIGURE, FIGURE.replace("fig-alt=", "style='x' fig-alt="), "style="),
    ("another value of an attribute", '![a](x.png){width="50%" fig-alt="A"}', '![b](x.png){width="90%" fig-alt="B"}',
     'width="90%"'),
    ("an attribute after a description that ends early", FIGURE,
     FIGURE.replace("The 'Add' button", 'Knopf" onclick="f()'), "onclick"),
    ("an attribute right after a description", FIGURE, FIGURE.replace('button"', 'Knopf"onclick="f()"'), "onclick"),
    ("code in a figure's description", FIGURE, FIGURE.replace("The 'Add' button", "<script>f()</script>"), "<script>"),
    ("a backslash in a figure's description", FIGURE, FIGURE.replace("The 'Add' button", "Der\\' Knopf"), "a backslash"),
    ("the name of a macro translated", FOOTNOTE, FOOTNOTE.replace("footnote", "Fußnote"), "Fußnote:["),
    ("another target of a macro", "xref:sec-a[above]", "xref:sec-b[oben]", "xref:sec-b["),
    ("another target of a macro, with a space behind it", "xref:sec-a[above]", "xref:sec-b [oben] steht",
     "xref:sec-b ["),
    ("a macro that ends with another's bracket", "https://example.org[A]", "image:a]b.png[x](https://example.org)]",
     "image:a]b.png["),
    ("a directive that ends with a role's bracket", "|A [.green]#x#\n|B", "|A\ninclude::x /../other.txt[.green]",
     "include::"),
    ("a block macro in a cell", "a|A [.green]#x#", "a|image::x /../other.png[.green]", "image::"),
    ("an attribute in a macro's label", "https://example.org/[DHIS2]", "https://example.org/[DHIS2,link=x]", "link="),
    ("another reference", "See <<sec-a,above>>", "Siehe <<sec-b,oben>>", "<<sec-b>>"),
    ("a reference whose name is translated", "See <<sec-a>>", "Siehe <<Abschnitt a>>", "<Abschnitt a>"),
    ("code in the label of a reference", "See <<sec-a,above>>", "Siehe <<sec-a,{x}>>", "{x}"),
    ("code in the label of an anchor", "[[sec-a,Above]]Title", "[[sec-a,{x}]]Titel", "{x}"),
    ("the attributes of a block in a cell", "a|A [.green]#x#\nb", "a|[comment]\nb", "[comment]"),
    ("a role before a code span", "A `.` here", "Ein [x]`.` hier", "an opening square bracket"),
    ("code in a term in square brackets", "early-onset infections", "[früh {x}] Infektionen", "{x}"),
    ("another tag in a tag's place", "A <b>word</b>", "Ein <i>Wort</b>", "<i>"),
    ("code in the text of a comment", "<!-- a note -->", "<!-- eine <script> Notiz -->", "<script>"),
    ("a comment that hides the text", "A <!-- --> note", "Eine <!-- Notiz", "the opening of a tag"),
    ("code in a formula", 'stem:["Rate" = 1]', 'stem:["Rate" = \\href{x}{1}]', "\\\\href"),
    ("a character of TeX in a formula", "The $x$ rate", "Die $x^^41$ Rate", "a doubled caret"),
    ("another command in a command's place", "\\newpage", "\\input", "\\\\input"),
    ("one cell more", "|Day |Comment", "|Tag |Kommentar |x", "a vertical bar, 1 more"),
    ("a line more", "One. Two.", "Eins.\n\nZwei.", "a line break, 2 more"),
    ("a formula of a spreadsheet", "Total", "=SUM(A1)", "'='"),
    ("a formula that begins with a plus sign", "Total", "+(SUM(A1))", "+(SUM("),
    ("a formula that begins with a number", "Total", "-1+SUM(A1)", "-1+SUM("),
    ("a formula that begins with an at sign", "Total", "@SUM(A1)", "@SUM("),
]

# A name for the case, the English, and a translation that it allows.
ACCEPTED = [
    ("the code of the English", RATE, "Bei `r dR$n` Kindern ist die Rate `r dR$rate`"),
    ("spans that touch each other", "In `r a``r b`.`r c`", "`r b``r a` in`r c`."),
    ("the end of a word after a span", RATE, "`r dR$n`-mal eine Rate von `r dR$rate`"),
    ("a span left out", RATE, "Die Rate ist `r dR$rate`"),
    ("a placeholder used twice", "For {hospital}", "Für {hospital} und {hospital}"),
    ("the end of a word after a placeholder", "In {hospital}", "{hospital}'da"),
    ("a letter without case before a DHIS2 variable", "In V{program_name}", "在V{program_name}中"),
    ("a label translated", LINK, "Mehr steht [im Handbuch](https://example.org/manual)."),
    ("the title of a link", '[a](x.html "A title")', '[b](x.html "Ein Titel")'),
    ("a figure translated", FIGURE, '![Der Knopf](img/fig-a.png){#fig-a fig-alt="Der Knopf \\"Neu\\""}'),
    ("a caption translated", '![a](x.png){fig-cap="Weights"}', '![a](x.png){fig-cap="Gewichte"}'),
    ("a footnote translated", FOOTNOTE, "Kodes der ICHIfootnote:[Interventionenpass:p[ +] https://example.org/ichi]"),
    ("a footnote after another word", FOOTNOTE, "ICHI-Kodesfootnote:[Interventionenpass:p[ +] https://example.org/ichi]"),
    ("the label of a macro", "xref:sec-a[above]:", "xref:sec-a[oben]:"),
    ("the label of a reference", "See <<sec-a,above>>", "Siehe <<sec-a,oben>>"),
    ("the terms of a formula", 'stem:["Days" / "Patients" xx 100]', 'stem:["Tage" / "Patienten" xx 100]'),
    ("the text of a comment", "<!-- a note -->", "<!-- eine Notiz -->"),
    ("the text of a role", "[.green]#Yes#", "[.green]#Ja#"),
    ("a line broken elsewhere in a comment's tag", "A <b\nid=x>word</b> here", "Ein <b id=x>Wort</b>\nhier"),
    ("a full stop after an address", "See https://example.org/x.", "Siehe https://example.org/x"),
    ("an address in brackets", "See https://example.org/x.", "(siehe https://example.org/x)."),
    ("an address in quotation marks", "See https://example.org/x.", "siehe «https://example.org/x»"),
    ("an address before a no-break space", "See https://example.org/x:", "Voir https://example.org/x\u00a0: ici"),
    ("an address before the marks of other scripts", "https://example.org/x, https://example.org/y, https://example.org/z.",
     "https://example.org/x، https://example.org/y\u200e, https://example.org/z।"),
    ("an address in bold type", "Write to a@example.org", "**a@example.org** oder 'a@example.org'"),
    ("the deed of a licence in the language", "[CC](https://creativecommons.org/licenses/by/4.0/)",
     "[CC](https://creativecommons.org/licenses/by/4.0/deed.de)"),
    ("the secure address", "http://example.org/x[X]", "https://example.org/x[X]"),
    ("a term in square brackets", "early-onset infections", "früh auftretende [early-onset] Infektionen"),
    ("a term in square brackets before a comma", "a word", "ein Wort [word], hier"),
    ("a term in square brackets in parentheses", "a word", "ein Wort ([word]) und [word]-Teile"),
    ("a term in square brackets with other marks", "a word", "«mot [word]», शब्द [word]। \u200e[word]\u200e"),
    ("a term in square brackets between letters", "patients", "patient[e]s, 感染[word]的"),
    ("a line break at the end", "A text.\n", "Ein Text.\n\n"),
    ("an omission in square brackets", "a word", "ein […] Wort [...] hier"),
    ("a unit in square brackets", "Patients exposed (%)", "Exponierte Patienten [%]"),
    ("an interval in square brackets", "quartiles", "Yüzdeler [%25, %75] aralığını gösterir"),
    ("a cell that ends with a full stop", "|Value |B", "|Wert. |B"),
    ("an address in angle brackets before a slash", "See <https://example.org/x>", "<https://example.org/x>/Handbuch"),
    ("a macro after a word of a script without spaces", "See xref:sec-a[BSI]", "有关BSI的信息请参阅xref:sec-a[血流感染]。"),
    ("smaller than", "below 1500 g", "< 1500 g und <32 Wochen"),
    ("a colon, a semicolon, and an exclamation mark", "Note this", "Achtung: das; und das!"),
    ("a telephone number after its name", "Call us", "Tel: 030 1234, Data: x"),
    ("forms for every gender", "patients", "Patient:innen, Patient*innen, Patient/-innen"),
    ("a percentage", "7 percent", "7 % und 8%"),
    ("an equation in prose", "n is 5", "n = 5"),
    ("ions", "magnesium and calcium", "Mg++ und Ca++"),
    ("a line that begins with a dash", "None", "- Kind(er)"),
    ("a number with its sign", "Call us", "+49 30 1234"),
    ("a cross-reference moved to the front", "As shown in @tbl-a", "@tbl-a zeigt Patient(inn)en"),
    ("a cross-reference after a hyphen, a slash, and bold type", "See @fig-a and @fig-b", "ב-@fig-a/@fig-b, **@fig-a**"),
    ("emphasis", "a word", "ein **Wort**, _ein_ Wort, H~2~O und m^2^"),
    ("a soft hyphen", "gestational age", "Gestations\u00adalter"),
    ("the joiners of Devanagari and Persian", "word", "क्\u200dष می\u200cخواهم"),
    ("the break of a script without spaces", "word", "ភាសា\u200bខ្មែរ"),
    ("the marks beside Hebrew", "CRP value", "\u200fערך CRP\u200e"),
    ("closed isolates around a placeholder", "Of {n}", "מתוך \u2068{n}\u2069 \u2067\u2068x\u2069\u2069"),
    ("a hidden character of the English", "a\ufeffb", "ein\ufeffb"),
    ("the apostrophe and the quotation marks of Ukrainian", "'health'", "«здоровʼя»"),
]


@pytest.fixture(autouse=True)
def no_repository_from_outside(monkeypatch):
    """Git tells its hooks their repository in variables, which would lead a test's commit into that one."""
    for name in [name for name in os.environ if name.startswith("GIT_")]:
        monkeypatch.delenv(name)


def write(path, entries):
    """A catalogue of (text, translation) pairs, or of entries."""
    catalogue = polib.POFile(encoding="utf-8")
    catalogue.metadata = {"Content-Type": "text/plain; charset=UTF-8", "Content-Transfer-Encoding": "8bit"}
    for entry in entries:
        catalogue.append(entry if isinstance(entry, polib.POEntry)
                         else polib.POEntry(msgid=entry[0], msgstr=entry[1]))
    path.parent.mkdir(parents=True, exist_ok=True)
    catalogue.save(str(path), newline="\n")
    return path


@pytest.fixture
def check(capsys):
    """Run the script's entry point; return its exit code and what it wrote."""
    def run(*arguments):
        try:
            code = checker.main([str(argument) for argument in arguments])
        except SystemExit as stop:  # how argparse leaves with an error
            code = stop.code
        written = capsys.readouterr()
        return code, written.out + written.err
    return run


@pytest.fixture
def held(check, tmp_path):
    """Hold one translation to its English."""
    def run(english, translation):
        write(tmp_path / "draft.pot", [(english, "")])
        return check(write(tmp_path / "draft.de.po", [(english, translation)]))
    return run


@pytest.mark.parametrize(("name", "piece"), FOREIGN, ids=[case[0] for case in FOREIGN])
def test_refuses_a_piece_that_the_english_does_not_hold(held, name, piece):
    """The English has as many lines as the piece, so that a line more is not what refuses it."""
    lines = 0 if name == "a line break" else piece.strip("\n").count("\n") + 1
    code, output = held("A text" + "\nx" * lines, f"Ein Text {piece}")
    assert code == 1, output


@pytest.mark.parametrize(("english", "translation", "named"), [case[1:] for case in REFUSED],
                         ids=[case[0] for case in REFUSED])
def test_refuses(held, english, translation, named):
    code, output = held(english, translation)
    assert code == 1, output
    assert named in output


@pytest.mark.parametrize(("english", "translation"), [case[1:] for case in ACCEPTED],
                         ids=[case[0] for case in ACCEPTED])
def test_accepts(held, english, translation):
    code, output = held(english, translation)
    assert code == 0, output


def test_a_finding_names_the_string_and_the_place(held):
    _, output = held("Rates of each infection", "Raten jeder einzelnen Infektion | hier")
    assert "draft.de.po, line 7, 'Rates of each infection'" in output
    assert "'einzelnen Infektion | hier'" in output


def test_a_finding_stays_on_one_line_and_writes_no_control_character(held):
    """A log of GitHub Actions obeys a line that begins with two colons, and a terminal obeys an escape character."""
    _, output = held("A text", "Ein `Text\n::error::x\x1b[31m`")
    assert not any(line.startswith("::") for line in output.splitlines())
    assert "\x1b" not in output


def test_every_plural_form_is_held_to_both_english_forms(check, tmp_path):
    def plural(**forms):
        return polib.POEntry(msgid="One day in {unit}", msgid_plural="{n} days | x", **forms)

    write(tmp_path / "draft.pot", [plural(msgstr_plural={0: "", 1: ""})])
    good = write(tmp_path / "draft.de.po", [plural(msgstr_plural={0: "{n} Tag in {unit} | x", 1: "{n} Tage"})])
    assert check(good)[0] == 0
    bad = write(tmp_path / "draft.uk.po", [plural(msgstr_plural={0: "{n} день", 1: "{n} дні", 2: "{f(n)} днів"})])
    code, output = check(bad)
    assert code == 1 and "{f(n)}" in output


def test_the_english_is_the_templates_for_the_translations_context(check, tmp_path):
    """The programs that read a catalogue with contexts find a translation by its context, whatever English it names."""
    write(tmp_path / "draft.pot", [polib.POEntry(msgctxt="a/NAME", msgid="Days", msgstr="")])
    file = write(tmp_path / "draft.de.po",
                 [polib.POEntry(msgctxt="a/NAME", msgid="Days #{NeoIPC days}", msgstr="Tage #{NeoIPC days}")])
    code, output = check(file)
    assert code == 1 and "#{NeoIPC days}" in output


def test_a_context_that_the_template_does_not_know_hides_nothing(check, tmp_path):
    """The antibiotics' reader finds a translation by its text and passes over any context."""
    write(tmp_path / "draft.pot", [("Amikacin", "")])
    file = write(tmp_path / "draft.de.po",
                 [polib.POEntry(msgctxt="x", msgid="Amikacin", msgstr="Amikacin {x}")])
    assert check(file)[0] == 1


@pytest.mark.parametrize(("translation", "code"), [("Ein `r x` Text", 0), ("Ein `r y` Text", 1)],
                         ids=["the code of its English", "other code"])
def test_a_translation_whose_english_is_gone_is_held_to_the_english_beside_it(check, tmp_path, translation, code):
    write(tmp_path / "draft.pot", [("A text", "")])
    assert check(write(tmp_path / "draft.de.po", [("An earlier `r x` text", translation)]))[0] == code


def test_a_translation_that_needs_editing_is_listed_and_not_refused(check, tmp_path):
    write(tmp_path / "draft.pot", [("A text", "")])
    file = write(tmp_path / "draft.de.po", [polib.POEntry(msgid="A text", msgstr="Ein `r x`", flags=["fuzzy"])])
    code, output = check(file)
    assert code == 0
    assert "listed, since it needs editing: draft.de.po" in output and "`r x`" in output


def test_an_obsolete_entry_is_passed_over(check, tmp_path):
    write(tmp_path / "draft.pot", [("A text", "")])
    file = write(tmp_path / "draft.de.po", [polib.POEntry(msgid="A text", msgstr="Ein `r x`", obsolete=True)])
    code, output = check(file)
    assert code == 0 and "`r x`" not in output


def git(repository, *arguments):
    subprocess.run(["git", "-C", str(repository), "-c", "user.name=test", "-c", "user.email=test@example.org",
                    "-c", "commit.gpgsign=false", "-c", "core.hooksPath=", *arguments], check=True, capture_output=True)


@pytest.fixture
def committed(tmp_path):
    """Commit a German catalogue beside a template of two texts; return its path."""
    def run(*entries):
        write(tmp_path / "draft.pot", [("A text", ""), ("Another", "")])
        file = write(tmp_path / "draft.de.po", entries)
        git(tmp_path, "init", "--quiet")
        git(tmp_path, "add", ".")
        git(tmp_path, "commit", "--quiet", "--message", "First")
        return file
    return run


def test_what_the_base_already_holds_is_listed_and_not_refused(check, committed):
    file = committed(("A text", "Ein `r x`"))
    code, output = check("--base", "HEAD", file)
    assert code == 0 and "listed, since HEAD holds it already" in output
    assert check(file)[0] == 1


@pytest.mark.parametrize("entries", [
    [("A text", "Ein `r x`"), ("Another", "Noch ein `r x`")],
    [("A text", "Ein `r x`"), ("Another", "Ein `r x`")],
    [("A text", "Ein anderer `r x`")],
], ids=["another entry", "the same text in another entry", "another text"])
def test_what_is_new_since_the_base_is_refused(check, committed, entries):
    file = committed(("A text", "Ein `r x`"))
    write(file, entries)
    assert check("--base", "HEAD", file)[0] == 1


@pytest.mark.parametrize("before", [{"flags": ["fuzzy"]}, {"obsolete": True}], ids=["needed editing", "was obsolete"])
def test_what_nobody_could_read_at_the_base_is_new(check, committed, before):
    file = committed(polib.POEntry(msgid="A text", msgstr="Ein `r x`", **before))
    write(file, [("A text", "Ein `r x`")])
    assert check("--base", "HEAD", file)[0] == 1


def test_a_catalogue_that_the_base_does_not_hold_is_new(check, committed):
    file = write(committed(("A text", "Ein `r x`")).with_name("draft.uk.po"), [("A text", "Текст `r x`")])
    code, output = check("--base", "HEAD", file)
    assert code == 1 and "REFUSED: draft.uk.po" in output


@pytest.mark.parametrize("character", ["\u2028", "\u0085", "\u000c"], ids=lambda character: f"U+{ord(character):04X}")
def test_a_base_is_read_as_a_file_is(check, committed, character):
    """polib breaks the lines of a text, though not of a file, at these characters."""
    file = committed(("A text", "Ein Text"))
    good = file.read_bytes()
    file.write_bytes(good.replace("Ein Text".encode(), f"Ein{character}Text".encode()))
    git(file.parent, "commit", "--quiet", "--all", "--message", "Second")
    file.write_bytes(good)
    assert check("--base", "HEAD", file)[0] == 0


def test_a_base_that_cannot_be_read_is_an_error_rather_than_a_finding(check, committed):
    file = committed(("A text", "Ein Text"))
    good = file.read_bytes()
    file.write_bytes(good + b"# \xff\n")
    git(file.parent, "commit", "--quiet", "--all", "--message", "Second")
    file.write_bytes(good)
    code, output = check("--base", "HEAD", file)
    assert code == 2 and "as HEAD holds it" in output


def test_a_base_that_does_not_exist_is_an_error_rather_than_a_pass(check, committed):
    code, output = check("--base", "nowhere", committed(("A text", "Ein Text")))
    assert code == 2 and "no commit nowhere" in output


def test_a_repository_named_from_outside_is_not_the_base(check, committed, tmp_path_factory, monkeypatch):
    file = committed(("A text", "Ein `r x`"))
    other = tmp_path_factory.mktemp("other")
    git(other, "init", "--quiet")
    monkeypatch.setenv("GIT_DIR", str(other / ".git"))
    assert check("--base", "HEAD", file)[0] == 0


def test_without_a_path_both_directories_of_catalogues_are_checked(check, tmp_path, monkeypatch):
    monkeypatch.setattr(checker, "REPO", tmp_path)
    for name in ("po/reports", "scripts/po/scripts"):
        write(tmp_path / f"{name}.pot", [("A text", "")])
    write(tmp_path / "po/reports.de.po", [("A text", "Ein {x}")])
    write(tmp_path / "scripts/po/de.po", [("A text", "Ein {y}")])
    code, output = check()
    assert code == 1 and "REFUSED: reports.de.po" in output and "REFUSED: de.po" in output


def test_a_catalogue_from_elsewhere_is_held_to_the_repositorys_template(check, tmp_path, monkeypatch):
    monkeypatch.setattr(checker, "REPO", tmp_path / "repository")
    write(tmp_path / "repository/po/reports.pot", [("A {x} text", "")])
    file = write(tmp_path / "downloads/reports.de.po", [("A {x} text", "Ein {x} Text")])
    assert check(file)[0] == 0
    write(tmp_path / "downloads/reports.pot", [("A text", ""), ("A {x} text", "")])
    write(tmp_path / "repository/po/reports.pot", [])
    assert check(file)[0] == 0, "the template beside a catalogue comes first"


def test_a_catalogue_without_a_template_is_an_error_rather_than_a_pass(check, tmp_path):
    file = write(tmp_path / "de.po", [("A text", "Ein Text")])
    assert check(file)[0] == 2
    write(tmp_path / "strings.pot", [("A text", "")])
    assert check(file)[0] == 0, "the only template beside it"
    write(tmp_path / "others.pot", [("A text", "")])
    code, output = check(file)
    assert code == 2 and "--template" in output


def test_a_template_can_be_named(check, tmp_path):
    template = write(tmp_path / "templates" / "other.pot", [("A text", "")])
    file = write(tmp_path / "draft.de.po", [("A text", "Ein `r x`")])
    assert check(file, "--template", template)[0] == 1


@pytest.mark.parametrize("content", ["", 'msgid ""\nmsgstr ""\n'], ids=["empty", "only its header"])
def test_a_template_without_english_is_an_error_rather_than_a_pass(check, tmp_path, content):
    (tmp_path / "draft.pot").write_text(content, encoding="utf-8", newline="\n")
    code, _ = check(write(tmp_path / "draft.de.po", [("A text", "Ein Text")]))
    assert code == 2


def test_a_missing_path_is_an_error_rather_than_a_pass(check, tmp_path):
    write(tmp_path / "nowhere.pot", [("A text", "")])
    code, output = check(tmp_path / "nowhere.de.po")
    assert code == 2 and "No such file" in output


def test_a_directory_without_catalogues_is_an_error_rather_than_a_pass(check, tmp_path):
    assert check(tmp_path)[0] == 2


@pytest.mark.parametrize("content", [
    b"no gettext at all",
    'msgid "ä"\nmsgstr "ä"\n'.encode("latin-1"),
    b'#, fuzzy\n\nmsgid "A text"\nmsgstr "Ein `r x`"\n',
], ids=["not gettext", "another encoding", "a flag apart from its entry"])
def test_a_file_that_not_every_program_reads_alike_is_an_error_rather_than_a_pass(check, tmp_path, content):
    write(tmp_path / "draft.pot", [("A text", "")])
    (tmp_path / "draft.de.po").write_bytes(content)
    assert check(tmp_path / "draft.de.po")[0] == 2


def test_the_command_itself_fails_and_reports_in_utf_8(tmp_path):
    write(tmp_path / "draft.pot", [("For {hospital}", "")])
    file = write(tmp_path / "draft.uk.po", [("For {hospital}", "Для {лікарні}")])
    result = subprocess.run([sys.executable, str(SCRIPT), str(file)], capture_output=True,
                            env={**os.environ, "PYTHONUTF8": "0", "PYTHONIOENCODING": "ascii"})
    assert result.returncode == 1
    assert "{лікарні}" in result.stdout.decode("utf-8")


def templates():
    return sorted((REPO / "po").glob("*.pot")) + sorted((REPO / "scripts" / "po").glob("*.pot"))


def marks_of(reading):
    return {mark: len(places) for mark, places in reading.marks.items() if places and mark != "a line break"}


@pytest.mark.parametrize("template", templates(), ids=lambda path: path.stem)
def test_every_piece_of_markup_in_a_template_is_explained(template):
    """What the check cannot explain it only counts, and a count lets one brace or tag stand in for another.

    Only the bars between a table's cells and the two dollar signs around an escaped character are counted.
    """
    unexplained = [(entry.msgid, mark) for entry in polib.pofile(str(template), encoding="utf-8")
                   for mark in marks_of(checker.english_of(entry)) if mark not in ("a vertical bar", "a dollar sign")]
    assert not unexplained


@pytest.mark.parametrize("template", templates(), ids=lambda path: path.stem)
def test_no_english_lets_a_foreign_piece_through(template):
    """Every kind of text with markup is tried with every foreign piece; texts are of a kind if only words differ."""
    kinds = {}
    for entry in polib.pofile(str(template), encoding="utf-8"):
        english = checker.english_of(entry)
        if any(english.pieces.values()) or marks_of(english):
            pieces = {re.sub(r"\w+", "w", piece) for pieces in english.pieces.values() for piece in pieces}
            kinds[repr((sorted(pieces), sorted(marks_of(english).items())))] = entry.msgid, english
    passed = [(name, text) for text, english in kinds.values() for name, piece in FOREIGN
              if (name not in HELD_BY_SOME or HELD_BY_SOME[name] not in text)
              and not list(checker.findings(english, checker.read(f"{text} {piece}")))]
    assert not passed
