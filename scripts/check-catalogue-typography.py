#!/usr/bin/env python3
"""Find typewriter punctuation in the catalogues of a language whose typography has characters of its own.

A keyboard offers ' and " where a language may write neither. Ukrainian writes its apostrophe as U+02BC
MODIFIER LETTER APOSTROPHE, a letter among letters, so that a word holding one stays one word to a search
and to hyphenation; and it quotes with «…», and with „…“ inside those. The substitutes look right in an
editor and print as typed: Pandoc turns some of them into typographic characters, but only in prose that
it parses, never in a string that a report's R code puts into a table.

What is rejected, in every translation, one that still needs editing included:

1. a character that stands in for the apostrophe between two letters of the language's script;
2. in prose, a quotation mark that the language does not write: " and ” anywhere, “ unless it closes a „,
   and ' ‘ ’ unless letters stand on both sides, as in a name kept in Latin script ("O'Meara").

Some strings hold " as markup, which is no prose: in an inline R span, in a formula, and around the value of
an attribute, whose own text is prose again. Whether « and » come in pairs, and whether „…“ stands inside
«…», is not checked.

    python scripts/check-catalogue-typography.py                    every catalogue in po/
    python scripts/check-catalogue-typography.py draft.po other.po  prepared files, wherever they lie
    python scripts/check-catalogue-typography.py downloads          every catalogue in a directory

A directory is searched, without its subdirectories, for catalogues of languages that have rules, by their
Language header, and the others in it are passed over. A file named on its own must have rules, and a
directory named must hold a catalogue that has, so that a clean result always means that something was read.
Exits with 0 when nothing is found, 1 when something is, and 2 when it could not check.
"""

from __future__ import annotations

import argparse
import itertools
import re
import sys
import unicodedata
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

import polib

REPO = Path(__file__).resolve().parent.parent


@dataclass(frozen=True)
class Typography:
    """What a language writes where a keyboard offers ' and "."""

    letters: str  # the letters of its script, as the inside of a regular expression's character class
    apostrophe: str
    outer_quotes: str  # the opening and the closing mark
    inner_quotes: str


# Keyed by the Language header of the catalogue.
RULES = {
    "uk": Typography(letters="\u0400-\u04ff", apostrophe="\u02bc", outer_quotes="«»", inner_quotes="„“"),
}

# What is typed or pasted in an apostrophe's place: ' ` ´ ‘ ’ ‛ ′
STAND_INS = "'`\u00b4\u2018\u2019\u201b\u2032"

# A quotation mark wherever it stands, and one that is an apostrophe instead between two letters.
LETTER = r"[^\W\d_]"
QUOTATION_MARK = re.compile(rf"[\"\u201c\u201d]|(?<!{LETTER})['\u2018\u2019]|['\u2018\u2019](?!{LETTER})")

# Markup is taken out by its shape, since no parser reads a fragment of AsciiDoc or Markdown on its own.
INLINE_R = re.compile(r"`r [^`]*`")
FORMULA = re.compile(r"stem:\[[^\]]*\]")
ATTRIBUTE = re.compile(r'="([^"]*)"(?=\})')

# Put in a removed span's place, so that the characters around it do not become neighbours.
GAP = "\ufffc"

# Marks where a word may break and prints as nothing, so it must not hide what stands beside a letter.
SOFT_HYPHEN = "\u00ad"


def described(text: str, position: int) -> str:
    """The character at a position by its code point and name, with enough around it to recognize the place."""
    character = text[position]
    around = text[max(0, position - 20):position + 21].replace("\n", " ")
    return f"U+{ord(character):04X} {unicodedata.name(character)} in {around!r}"


def findings(text: str, rules: Typography) -> Iterator[str]:
    """Describe every character of one translation that the language does not write."""
    without_r = INLINE_R.sub(GAP, text.replace(SOFT_HYPHEN, ""))

    # Both neighbours are only looked at, so that a letter between two of them counts for each.
    between_letters = rf"(?<=[{rules.letters}])[{re.escape(STAND_INS)}](?=[{rules.letters}])"
    for match in re.finditer(between_letters, without_r):
        yield (f"{described(without_r, match.start())}: between letters, "
               f"the apostrophe is U+{ord(rules.apostrophe):04X}")

    prose = ATTRIBUTE.sub(r"=\1", FORMULA.sub(GAP, without_r))
    # Each pair is searched for on its own, since one may stand inside the other.
    closing_marks = {match.end() - 1
                     for opening, closing in (rules.outer_quotes, rules.inner_quotes)
                     for match in re.finditer(f"{opening}[^{opening}{closing}]*{closing}", prose)}
    for match in QUOTATION_MARK.finditer(prose):
        if match.start() not in closing_marks:
            yield (f"{described(prose, match.start())}: quotations stand in "
                   f"{'…'.join(rules.outer_quotes)}, and in {'…'.join(rules.inner_quotes)} inside those")


def language_of(file: Path) -> str:
    """A catalogue's Language header.

    Read from the first entry, which is the header, since a directory holds catalogues of thousands of
    entries in languages without rules. A file laid out otherwise is parsed whole.
    """
    with file.open(encoding="utf-8") as lines:
        header = "".join(itertools.takewhile(str.strip, lines))
    return (polib.pofile(header).metadata.get("Language")
            or polib.pofile(str(file)).metadata.get("Language", ""))


def translations(entry: polib.POEntry) -> list[str]:
    """Every form of an entry's translation: the one it has, or each of its plural forms."""
    return list(entry.msgstr_plural.values()) or [entry.msgstr]


def main(argv: list[str] | None = None) -> int:
    # A console that is not set to UTF-8, or a pipe on Windows, cannot take the scripts reported here.
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("paths", nargs="*", type=Path, metavar="path",
                        help="a catalogue, or a directory of them; the repository's po/ by default")
    args = parser.parse_args(argv)

    checked = 0
    found = 0
    for path in args.paths or [REPO / "po"]:
        # polib takes a path that does not exist for the text of a catalogue.
        if not path.exists():
            parser.error(f"there is no {path}")
        checked_before = checked
        for file in sorted(path.glob("*.po")) if path.is_dir() else [path]:
            try:
                language = language_of(file)
                entries = polib.pofile(str(file)) if language in RULES else []
            except (OSError, UnicodeDecodeError) as error:  # polib raises OSError for a syntax error, too
                parser.error(f"{file} cannot be read as a catalogue: {error}")
            if language not in RULES:
                if path.is_dir():
                    continue
                parser.error(f"there are no typography rules for {language!r}, the language of {file}; "
                             f"there are for: {', '.join(sorted(RULES))}")
            checked += 1
            for entry in entries:
                if entry.obsolete:
                    continue
                for text in translations(entry):
                    for finding in findings(text, RULES[language]):
                        found += 1
                        print(f"{file.name} [{entry.msgctxt or f'line {entry.linenum}'}] {finding}")
        # The repository's own po/, searched when no path is named, may hold no such language yet.
        if args.paths and checked == checked_before:
            parser.error(f"{path} holds no catalogue of a language with typography rules")

    print(f"{found} finding(s) in {checked} catalogue(s) of a language with typography rules "
          f"({', '.join(sorted(RULES))})")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
