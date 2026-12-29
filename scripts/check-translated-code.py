#!/usr/bin/env python3
"""Refuse a translation that holds code, markup, or an address that its English does not hold.

A translation becomes part of a report, a protocol, or a DHIS2 metadata package, and what it holds is read there as
the English is: Markdown with inline R, AsciiDoc, TeX, HTML, or a DHIS2 expression. A translator needs none of these
beyond what the English already uses, so a translation may

1. hold a piece of code, markup, or an address only if its English holds the same one, as often as its sentence needs;
2. hold no more line breaks than its English, and, outside the pieces of rule 1, no more of the characters that begin
   or end code or markup, such as a brace or a vertical bar;
3. hold no character that a reader cannot see, unless its English does or a script is written with it, as with the
   soft hyphen, the joiners, and the marks and closed isolates of text that runs from right to left.

The words that stand inside markup are free, as everywhere else: the label of a link or of a footnote, the text of a
comment, the terms of a formula, and the description of a figure. So is emphasis. What an inline R span holds is not
free, its texts included, since a word changed there can change a figure; a text to be translated belongs in the
string resources. An address may use https where the English uses http, and may lead to a Creative Commons licence in
the translation's language (…/4.0/deed.de). One that stands bare in the text may gain or lose the punctuation around it.

The English is the template's: the one with the translation's context, or, in a catalogue without contexts, the one
with its text, as the programs that read the catalogues find it. A translation whose English the template does not
hold is compared with the English that its catalogue gives. Some findings are listed and refuse nothing:

4. in a translation that needs editing, since nothing published holds it until somebody marks it as translated;
5. with --base, in a translation that the named commit already holds, so that a pull request answers for what it
   brings and not for what stands there already, most of which only Weblate can correct.

    python scripts/check-translated-code.py                     the catalogues in po/ and in scripts/po/
    python scripts/check-translated-code.py --base origin/main  the same, refusing only what is new since that commit
    python scripts/check-translated-code.py downloads           every catalogue in a directory
    python scripts/check-translated-code.py draft.po --template po/metadata.pot

Without --template, a catalogue named <component>.<language>.po is held to <component>.pot beside it or in po/, and
any other to the only template beside it.
Exits with 0 when nothing is refused, 1 when something is, and 2 when it could not check.
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import tempfile
import unicodedata
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path

import polib

REPO = Path(__file__).resolve().parent.parent

# Stands where a piece was taken out, so that the characters around it do not become neighbours.
GAP = "\ufffc"

# What two backticks enclose is run, and so is recorded, even where a reader would take the first of them for the end
# of another span: knitr runs whatever follows a backtick, an r, and a space or #, and Quarto what follows {r} there.
RUNS = re.compile(r"r[\s#]|\{(?:r|python|julia|ojs)\}")

# Python's re has no recursion, so a brace group is read to one level of nesting, which is as deep as a Quarto
# shortcode or an escaped placeholder goes. A deeper one stays in the text, where its braces are counted.
BRACES = r'(?:"(?:\\.|[^"\\])*"|[^{}"]|\{[^{}]*\})*'

# A bare address ends before a space, a square bracket, and the bar of a table. It goes on behind another bracket, a
# quotation mark, or one of Unicode's spaces if a word follows without an ordinary space, since the readers and the
# browsers take what follows for a part of it.
SPACES = r"\u00a0\u1680\u2000-\u200a\u202f\u205f\u3000"
IN_ADDRESS = (rf"(?:[^\s\[\]<>{{}}\"'`()|{GAP}]|[{{}}\"'(){GAP}{SPACES}](?=[^ \t\n\[\]<>|]*[\w@%])"
              r"|(?:<(?![A-Za-z/])|>)(?=[^\s\[\]|]*[\w/]))")

# The schemes that make an address without slashes behind them, where a text stands in the place of one.
SCHEMES = r"https?|s?ftps?|file|data|blob|mailto|tel|sms|javascript|vbscript"

# The pieces of markup, code, and addresses, found by their shape, since no parser reads a string on its own whose
# document may be of any of these languages. At each place, the first that fits is taken.
PIECES = re.compile(
    rf"""
      <!--(?P<comment>.*?)-->
    | (?P<page_break>(?m:^<<<$))
    | <<(?P<reference>[^<>,\s]+)(?:,(?P<reference_label>[^<>]*))?>>
    | (?P<tag></?[A-Za-z][\w-]*(?=[\s/>])[^<>]*>|<[!?%][^<>]*>)
    | (?P<prefix>(?<![A-Za-z0-9_])[A-Z\#$])?\{{(?P<braces>{BRACES})\}}
    | !?\[(?P<link_label>(?:[^\[\]]|\[[^\[\]]*\])*)\]\((?P<link>[^()]*(?:\([^()]*\)[^()]*)*)\)
    | \[\[\[?(?P<anchor>[^\[\],]+)(?:,(?P<anchor_label>[^\[\]]*))?\]\]\]?
    | (?P<role>\[[.\#%][^\[\]]*\])(?=[\#*_+^~{GAP}]|["']{GAP})
    | (?<![\^!])\[(?![^\[\]]*(?:link|xref|image|icon|menu|mailto):\S)(?P<remark>[^\[\]]*)\](?![(\[{{:\#*_+^~{GAP}])
    | (?P<macro>[A-Za-z][\w-]*)(?P<colons>::?)(?P<target>[^\s\[\]]*)\[
    | (?P<spaced_macro>(?:link|xref|image|icon|menu|mailto):[^:\s\[][^\[]*\[)
    | \\(?P<command>[A-Za-z@]+)
    | (?<!\w)(?P<cross_reference>@(?:fig|tbl|sec|eq|lst)-[\w-]+)
    | <(?P<enclosed>https?://[^\s<>\[\]|]+)>
    | (?P<address>(?i:[a-z][a-z0-9+.-]*://|www\.|(?<![^\W_])(?:{SCHEMES}):(?=\S)){IN_ADDRESS}*)
    | (?P<mail>[\w.!\#%&'’*+/=?^~${GAP}-]+@(?!(?:fig|tbl|sec|eq|lst)-[\w-]+(?![\w-]|\.\w))\w[\w.-]*)
    | (?<![\w:/])(?P<host>//+[\w-]+(?:\.[\w-]+)+{IN_ADDRESS}*)
    """,
    re.VERBOSE | re.DOTALL,
)

# What may stand before the content of a block in Markdown: the marks of a quotation, a list, and a definition.
CONTAINER = r"(?:[ \t]*(?:>|[-*+:~]|\(?(?:\#|\w+|@[\w-]*)[.)]))*[ \t]*"

# What makes a whole line, or a word, markup or code. It is compared whole and left in the text.
LINES = re.compile(
    rf"""
      ^{CONTAINER}(?P<ruler>[-=._*~/'"%\#])(?P=ruler){{2,}}[ \t]*$     # the edge of a block, or of a document's metadata
    | ^{CONTAINER}--[ \t]*$                                         # the edge of an open block
    | ^{CONTAINER}:{{3,}}.*$                                          # the edge of a Quarto block, with its class
    | ^[|,:!]={{3,}}[ \t]*$                                           # the edge of an AsciiDoc table
    | (?<!\S)(?=[^\s|])(?:(?:\d+(?:\.\d*)?|\d*\.\d+)[*+])?(?:[<^>](?:\.[<^>]?)?|\.[<^>])?[a-z]?(?=\|)  # a cell's span or style
    | ^:!?\w[^:\n]*:(?=\s|$)                                        # an AsciiDoc attribute
    | (?:^|\|)[ \t]*\[[^\n]*\][ \t]*$                               # the attributes of an AsciiDoc block
    | (?:^|\|)[ \t]*[A-Za-z][\w-]*::\S[^\n]*\[                      # an AsciiDoc directive or block macro
    | ^[ \t]*['"‘’“”]@                                              # the end of a PowerShell here-string
    | &\#?\w+;                                                      # a character written by its number or its name
    """,
    re.VERBOSE | re.MULTILINE,
)
WORDS = re.compile(
    r"""
      (?<!\S)!{1,2}[A-Za-z]\w*                                      # a YAML tag, which can run what follows it
    | \bd2:\w+                                                      # a DHIS2 function
    | \b(?:link|href|src|target|action|on[a-z]+)\s*=                # an attribute that names a target or runs
    | \A\s*(?:=|@\w+\(|[-+](?=\S)[^\n]*\w\()                        # a spreadsheet's formula
    """,
    re.VERBOSE | re.IGNORECASE,
)

# The characters with which code or markup begins or ends, counted where no piece explains them.
MARKS = {
    "a brace": re.compile(r"[{}]"),
    "the opening of a tag": re.compile(r"<(?=[A-Za-z/!?%<])"),
    "a dollar sign": re.compile(r"\$"),
    "an opening square bracket": re.compile(r"\["),
    "a vertical bar": re.compile(r"\|"),
    "a backslash": re.compile(r"\\"),
    "a doubled caret": re.compile(r"\^\^"),
    "a tripled plus sign": re.compile(r"\+\+\+"),
}

# AsciiDoc finds these macros inside a word as well, as in "ICHIfootnote:[…]".
MACROS_IN_WORDS = ("footnoteref", "footnote", "pass", "stem", "xref", "link", "mailto", "image", "icon")

# The attributes of a Markdown element whose value is a text for the reader.
TEXT_ATTRIBUTES = {"fig-alt", "alt", "title", "fig-cap", "fig-scap", "tbl-cap", "lst-cap"}
ATTRIBUTE = re.compile(r"""\s*(?:([\w-]+)=("(?:\\.|[^"\\])*"|[^\s"']+)|([#.][\w:-]+))(?=\s|$)""", re.DOTALL)

# Format characters that languages are written with: the soft hyphen, the breaks and joins of scripts that set no
# spaces or join their letters, and the marks beside text that runs from right to left.
WRITTEN_FORMAT_CHARACTERS = set("\u00ad\u200b\u200c\u200d\u200e\u200f\u2060\u061c")

# What keeps an inserted number or name from disturbing the text around it, where the isolate is closed again.
CLOSED_ISOLATE = re.compile("[\u2066-\u2068]([^\u2066-\u2069\n]*)\u2069")

# Characters that print as nothing although Unicode counts them as letters, marks, or symbols.
FILLERS = re.compile("[\u034f\u115f\u1160\u3164\uffa0\ufe00-\ufe0f\U000e0100-\U000e01ef" + GAP + "]")


@dataclass
class Reading:
    """What one text holds: its pieces by kind, and, each with the text around it, its marks and hidden characters."""

    pieces: dict[str, set[str]] = field(default_factory=lambda: {"code": set(), "markup": set(), "address": set()})
    marks: dict[str, list[str]] = field(default_factory=dict)
    hidden: dict[str, str] = field(default_factory=dict)

    def add(self, kind: str, piece: str) -> None:
        # A catalogue breaks its lines elsewhere than its English, so a line break counts as a space, but not in a code
        # span, where R can read it as the end of an expression.
        spaces = r"[ \t]+" if piece.startswith("`") else r"[ \t\n]+"
        self.pieces[kind].add(re.sub(spaces, " ", piece).strip(" "))

    def __or__(self, other: Reading) -> Reading:
        """What either text holds, since a plural form may follow the singular's English or the plural's."""
        return Reading({kind: self.pieces[kind] | other.pieces[kind] for kind in self.pieces},
                       {mark: max(self.marks.get(mark, []), other.marks.get(mark, []), key=len)
                        for mark in self.marks | other.marks},
                       self.hidden | other.hidden)


def target_of(text: str) -> str:
    """The target of a link: the whole of what stands in its place, but for the language of a Creative Commons deed."""
    return re.sub(r"/deed(?:\.[A-Za-z_-]+)?$", "/", text) if "//creativecommons.org/" in text else text


def address_of(text: str) -> str:
    """The target of an address that stands bare in a text, without the punctuation around it."""
    return target_of(re.sub(rf"[^\w/=&#%+~{GAP}-]+$", "", text.lstrip("'’*")))


def unpaired(text: str) -> Iterator[int]:
    """The places of the closing square brackets that close nothing: around the text, they can close a label's."""
    depth = 0
    for match in re.finditer(r"[\[\]]", text):
        depth += 1 if match[0] == "[" else -1
        if depth < 0:
            depth = 0
            yield match.start()


def around(text: str, position: int) -> str:
    """The characters around a place in a text, by which a reader finds it."""
    return text[max(0, position - 20):position + 21].replace(GAP, "…")


def without_code(text: str, reading: Reading) -> str:
    """Take the code spans out of a text and record them, one without its end up to the end of the text."""
    segments = text.split("`")
    for position, segment in enumerate(segments[1:]):
        if position % 2 == 0 or RUNS.match(segment):
            reading.add("code", f"`{segment}`")
    return GAP.join(segments[::2])


def read(text: str) -> Reading:
    """Read one text, in whichever of the languages it is written."""
    reading = Reading()
    shown = text
    while (inner := CLOSED_ISOLATE.sub(r"\1", shown)) != shown:
        shown = inner
    for character in set(shown) - WRITTEN_FORMAT_CHARACTERS - {"\n", "\t"}:
        if unicodedata.category(character) in ("Cc", "Cf", "Cn", "Co", "Zl", "Zp") or FILLERS.match(character):
            name = f"U+{ord(character):04X} {unicodedata.name(character, '')}".strip()
            reading.hidden[name] = around(shown, shown.index(character))
    reading.marks["a line break"] = [""] * text.strip("\n").count("\n")

    text = without_code(text, reading)
    reading.marks["a closing square bracket without an opening one"] = [around(text, place) for place in unpaired(text)]
    for match in LINES.finditer(text):
        reading.add("markup", match[0])
    for match in WORDS.finditer(text):
        reading.add("code", match[0])

    waiting = [text]  # the text itself, then the words found inside its markup

    def taken(match: re.Match[str]) -> str:
        found = match.groupdict()
        if found["comment"] is not None:
            reading.add("markup", "<!-- -->")
            waiting.append(found["comment"])
        elif found["reference"]:
            reading.add("markup", f"<<{found['reference']}>>")
            waiting.append(found["reference_label"] or "")
        elif any(found[name] for name in ("tag", "page_break", "role", "spaced_macro", "cross_reference")):
            reading.add("markup", match[0])
        elif found["braces"] is not None:
            read_braces(found["prefix"] or "", found["braces"])
        elif found["link"] is not None:
            # Everything before a quoted title is the target, its spaces included.
            target, title = re.match(r"""(.*?)(?:\s+(".*"|'.*'))?$""", found["link"].strip(), re.DOTALL).groups("")
            reading.add("address", target_of(target))
            waiting.extend((found["link_label"], title))
        elif found["anchor"]:
            reading.add("markup", f"[[{found['anchor']}]]")
            waiting.append(found["anchor_label"] or "")
        elif found["remark"] is not None:
            waiting.append(found["remark"])
        elif found["macro"] and found["target"].startswith("//"):
            reading.add("address", target_of(f"{found['macro']}:{found['target']}"))
        elif found["enclosed"]:
            reading.add("address", target_of(found["enclosed"]))
        elif found["macro"]:
            name = next((known for known in MACROS_IN_WORDS if found["macro"].endswith(known)), found["macro"])
            reading.add("markup", f"{name}{found['colons']}{found['target']}[")
        elif found["command"]:
            reading.add("code", match[0])
        else:
            reading.add("address", address_of(match[0]))
        return GAP

    def read_braces(prefix: str, braces: str) -> None:
        attributes = list(ATTRIBUTE.finditer(braces))
        if not any(match[1] in TEXT_ATTRIBUTES for match in attributes) or ATTRIBUTE.sub("", braces).strip():
            reading.add("code", f"{prefix}{{{braces}}}")
            return
        for match in attributes:
            if match[1] in TEXT_ATTRIBUTES:
                reading.add("markup", f"{{{match[1]}=…}}")
                waiting.append(re.sub(r'^"|"$', "", match[2]).replace('\\"', '"'))
            else:
                reading.add("markup", f"{{{match[0].strip()}}}")

    while waiting:
        rest = PIECES.sub(taken, waiting.pop())
        for name, pattern in MARKS.items():
            reading.marks.setdefault(name, []).extend(around(rest, match.start()) for match in pattern.finditer(rest))
    return reading


def findings(english: Reading, translation: Reading) -> Iterator[str]:
    """Say what a translation holds that its English does not.

    Its texts are given by their representation, which keeps each on one line, where a log reads no command of its own
    in it, and spells out what a terminal would obey.
    """
    secure = {address.replace("http://", "https://", 1) for address in english.pieces["address"]}
    for kind, pieces in translation.pieces.items():
        for piece in sorted(pieces - english.pieces[kind] - (secure if kind == "address" else set())):
            yield f"{kind} that its English does not hold: {piece!r}"
    for mark, places in translation.marks.items():
        if (surplus := len(places) - len(english.marks.get(mark, []))) > 0:
            yield f"{mark}, {surplus} more than its English holds" + (f", as in {places[0]!r}" if places[0] else "")
    for character in sorted(translation.hidden.keys() - english.hidden.keys()):
        yield f"a character that a reader cannot see: {character}, in {translation.hidden[character]!r}"


def key_of(entry: polib.POEntry) -> str:
    """What a program finds an entry by. A catalogue gives a context to each of its entries or to none."""
    return entry.msgctxt or entry.msgid


def texts_of(entry: polib.POEntry) -> list[str]:
    """Every text of an entry's translation: the one it has, or each of its plural forms."""
    return [text for text in (entry.msgstr, *entry.msgstr_plural.values()) if text]


def english_of(entry: polib.POEntry) -> Reading:
    """What the English of an entry holds, its plural's included."""
    return read(entry.msgid) | read(entry.msgid_plural)


def template_of(file: Path) -> Path | None:
    """The template of a catalogue: its component's, beside it or in po/, or else the only one beside it."""
    component = file.name.split(".")[0] + ".pot"
    for candidate in (file.parent / component, REPO / "po" / component):
        if candidate.is_file():
            return candidate
    beside = sorted(file.parent.glob("*.pot"))
    return beside[0] if len(beside) == 1 else None


def catalogue(file: Path) -> polib.POFile:
    """Read a catalogue; raises ValueError when it is none, or none that every program reads alike."""
    try:
        text = file.read_text(encoding="utf-8")
        # polib is given the path and not the text, whose lines it would also break at characters inside them.
        entries = polib.pofile(str(file), encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:  # polib raises OSError for a syntax error, too
        raise ValueError(f"cannot be read as a catalogue: {error}") from error
    # po4a and the PowerShell readers end an entry at an empty line, where polib keeps the flag for the next one.
    if re.search(r"^#,[^\n]*\n[ \t]*\n", text, re.MULTILINE):
        raise ValueError("has a line of flags with no entry below it")
    return entries


def held_by(base: str, file: Path) -> set[tuple[str, str]]:
    """The translations in use that a commit's version of a catalogue holds; none if the commit lacks the catalogue.

    Raises subprocess.CalledProcessError when there is no such commit.
    """
    # A hook of git's own names its repository to every git that it starts, whatever directory that one is given.
    environment = {name: value for name, value in os.environ.items() if not name.startswith("GIT_")}

    def git(*arguments: str) -> subprocess.CompletedProcess[bytes]:
        return subprocess.run(["git", "-C", str(file.resolve().parent), *arguments], capture_output=True, env=environment)

    git("rev-parse", "--verify", "--quiet", f"{base}^{{commit}}").check_returncode()
    shown = git("show", f"{base}:./{file.name}")
    if shown.returncode:
        return set()
    with tempfile.TemporaryDirectory() as directory:
        old = Path(directory, file.name)
        old.write_bytes(shown.stdout)
        return {(key_of(entry), text) for entry in catalogue(old)
                if not entry.obsolete and not entry.fuzzy for text in texts_of(entry)}


def main(argv: list[str] | None = None) -> int:
    # A console that is not set to UTF-8, or a pipe on Windows, cannot take the scripts reported here.
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("paths", nargs="*", type=Path, metavar="path",
                        help="a catalogue, or a directory of them; po/ and scripts/po/ by default")
    parser.add_argument("--template", type=Path, help="the template of every catalogue named")
    parser.add_argument("--base", metavar="commit", help="list, and do not refuse, what this commit already holds")
    args = parser.parse_args(argv)

    files: list[Path] = []
    for path in args.paths or [REPO / "po", REPO / "scripts" / "po"]:
        found = sorted(path.glob("*.po")) if path.is_dir() else [path]
        if not found:
            parser.error(f"{path} holds no catalogue")
        files += found

    templates: dict[Path, dict[str, polib.POEntry]] = {}
    refused = listed = checked = 0
    for file in files:
        template = args.template or template_of(file)
        if template is None:
            parser.error(f"no template is known for {file}; name it with --template")
        try:
            entries = catalogue(file)
        except ValueError as error:
            parser.error(f"{file} {error}")
        if template not in templates:
            try:
                templates[template] = {key_of(entry): entry for entry in catalogue(template)}
            except ValueError as error:
                parser.error(f"{template} {error}")
            if not templates[template]:
                parser.error(f"{template} holds no English")
        try:
            known = held_by(args.base, file) if args.base else set()
        except subprocess.CalledProcessError:
            parser.error(f"git knows no commit {args.base}")
        except ValueError as error:
            parser.error(f"{file}, as {args.base} holds it, {error}")

        for entry in entries:
            if entry.obsolete:
                continue
            source = templates[template].get(key_of(entry)) or templates[template].get(entry.msgid) or entry
            english = english_of(source)
            for text in texts_of(entry):
                checked += 1
                excuse = ("it needs editing" if entry.fuzzy else
                          f"{args.base} holds it already" if (key_of(entry), text) in known else "")
                for finding in findings(english, read(text)):
                    refused, listed = refused + (not excuse), listed + bool(excuse)
                    print(f"{f'listed, since {excuse}' if excuse else 'REFUSED'}: {file.name}, line {entry.linenum}, "
                          f"{key_of(entry)[:60]!r}: {finding}")

    print(f"{refused} finding(s) refused and {listed} listed, in {checked} translation(s) of {len(files)} catalogue(s)")
    if refused:
        print("\nGive each translation only the code, markup, addresses, and line breaks of its English. Put a remark in "
              "parentheses where its square brackets are refused. Take out characters that cannot be seen.\n"
              "Correct the catalogues in po/ on Weblate. Only antibiotics.*.po and the catalogues in scripts/po/ are "
              "corrected in the repository.")
    return 1 if refused else 0


if __name__ == "__main__":
    sys.exit(main())
