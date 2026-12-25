#!/usr/bin/env python3
"""Build a document in which an expert reviews translations: one numbered row per text, English beside it.

The rows come from gettext catalogues, so the document can be built again after every revision, and the
row map written beside it leads from a row's number back to the catalogue's entry. The expert answers by
number, in the empty column, in PDF comments, or in a list.

A YAML file says what the document holds:

    title: Ukrainian Texts That State an Infection Definition
    language: uk                      # of the translations
    document-language: en             # of the title, the introduction, the headings, and the labels; en if left out
    introduction: |                   # paragraphs, a blank line between them
      ...
    labels:                           # the column headings, English where one is left out
      number: "No."
      source: English
      translation: Ukrainian
      remark: Correction or comment
      former: Formerly
    kinds:                            # printed under the number, by the last part of an entry's context
      FORM_NAME: Label
    sections:
      - heading: Pneumonia
        catalogue: po/metadata.uk.po  # relative to this file
        contexts: [...]               # the entries by msgctxt, in this order; or
        references: [...]             # those whose source reference matches a pattern such as doc/*; or neither: all
        former: old/metadata.uk.po    # optional: the English and the translation it holds are printed where they differ

A former entry is found by its context, and where an entry has none, by its English.

Run it:

    python scripts/build-review-document.py review.yaml --out review.typ
    python scripts/build-review-document.py review.yaml --out review.pdf

A .pdf is compiled by Typst with this repository's fonts as PDF/A-2a and PDF/UA-1, like the collection
sheets. The row map is written beside the document as <document>.rows.tsv.

Exit status is non-zero when the document cannot be built whole: an entry asked for is missing, has no
translation, or has one that needs editing, which may belong to an earlier English text; or, for a .pdf, a
character is in none of the fonts, which only Typst finds out. A gap in the document would read as a text
that needs no review. A run that fails leaves the document and the row map of an earlier run as they were.
"""

from __future__ import annotations

import argparse
import csv
import os
import subprocess
import sys
import tempfile
from collections.abc import Iterable
from dataclasses import dataclass, field
from fnmatch import fnmatchcase
from pathlib import Path

try:
    import polib
except ImportError:  # pragma: no cover - dependency is declared in CI and in the docs
    sys.exit("polib is required: python -m pip install 'polib>=1.2'")

try:
    from ruamel.yaml import YAML
    from ruamel.yaml.error import YAMLError
except ImportError:  # pragma: no cover
    sys.exit("ruamel.yaml is required: python -m pip install 'ruamel.yaml>=0.18'")

FONTS = Path(__file__).resolve().parents[1] / "common" / "fonts"
FAMILIES = ("Noto Sans", "Noto Sans Devanagari", "Noto Sans Hebrew", "Noto Sans Math", "Noto Sans Symbols 2")
LABELS = {"number": "No.", "source": "English", "translation": "Translation", "remark": "Correction or comment",
          "former": "Formerly"}

# What a key's value has to be. YAML reads 2026 as a number and 2026-12-28 as a date, which are no longer what somebody wrote.
TEXT = "a text, in quotes where it is a number or a date"
TEXTS = "a list of texts, each in quotes where it is a number or a date"
NAMED_TEXTS = "keys with a text each, in quotes where it is a number or a date"
SECTIONS = "a list of sections"
KEYS = {"title": TEXT, "language": TEXT, "sections": SECTIONS, "document-language": TEXT, "introduction": TEXT, "labels": NAMED_TEXTS,
        "kinds": NAMED_TEXTS}
SECTION_KEYS = {"heading": TEXT, "catalogue": TEXT, "contexts": TEXTS, "references": TEXTS, "former": TEXT}
REQUIRED = ("title", "language", "sections", "heading", "catalogue")

# Typst cuts a cell that may not break and is taller than the page, without a word. So a row is measured first, in the columns it
# will be set in, and stays whole only up to a part of the page's height.
TABLE = """#let columns-of(width) = {
  let rest = width - 22mm
  (22mm, rest / 2.6, rest / 2.6, rest * 0.6 / 2.6)
}
#let review-table(header, ..rows) = layout(size => {
  let columns = columns-of(size.width)
  let height(row) = calc.max(..row.enumerate().map(((n, cell)) => measure(block(width: columns.at(n) - 10pt, cell)).height)) + 10pt
  table(
    columns: columns, stroke: 0.4pt + luma(140), inset: 5pt, align: start + top,
    table.header(..header.map(strong)),
    ..rows.pos().map(row => {
      let breakable = height(row) > size.height * 60%
      row.map(cell => table.cell(breakable: breakable, cell))
    }).flatten()
  )
})"""


class ReviewError(Exception):
    """The document asked for cannot be built whole."""


@dataclass
class Row:
    """One text to review, with every entry of its catalogue that holds it."""

    number: int
    source: str
    translation: str
    former_sources: list[str] = field(default_factory=list)
    former_translations: list[str] = field(default_factory=list)
    kinds: list[str] = field(default_factory=list)
    contexts: list[str] = field(default_factory=list)


@dataclass
class Section:
    heading: str
    catalogue: str
    rows: list[Row]


def _is(value: object, form: str) -> bool:
    if form == NAMED_TEXTS:
        return isinstance(value, dict) and all(isinstance(text, str) for pair in value.items() for text in pair)
    if form == TEXTS:
        return isinstance(value, list) and all(isinstance(text, str) for text in value)
    return isinstance(value, list if form == SECTIONS else str)


def check_keys(given: object, known: dict[str, str], where: str) -> None:
    """Refuse a key that means nothing, and a value its key cannot take: what they were meant to say would be left out without a word."""
    if not isinstance(given, dict):
        raise ReviewError(f"{where}: is no list of keys and values")
    if unknown := [str(key) for key in given if key not in known]:
        raise ReviewError(f"{where}: unknown key(s) {', '.join(unknown)}; known are {', '.join(known)}")
    if missing := [key for key in known if key in REQUIRED and not given.get(key)]:
        raise ReviewError(f"{where}: has no {', '.join(missing)}")
    if wrong := [f"{key} has to be {known[key]}" for key, value in given.items() if not _is(value, known[key])]:
        raise ReviewError(f"{where}: {'; '.join(wrong)}")


def read_specification(path: Path) -> object:
    try:
        return YAML(typ="safe").load(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, YAMLError) as error:
        raise ReviewError(f"cannot read {path}: {error}") from error


def read_catalogue(path: Path, where: str) -> polib.POFile:
    if not path.is_file():
        raise ReviewError(f"{where}: there is no catalogue {path}")
    try:
        return polib.pofile(str(path), encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        raise ReviewError(f"{where}: cannot read the catalogue {path}: {error}") from error


def _entries(catalogue: polib.POFile, section: dict, where: str) -> list[polib.POEntry]:
    """The entries a section asks for, in its order for contexts and in the catalogue's otherwise."""
    live = [entry for entry in catalogue if not entry.obsolete]
    if "contexts" in section and "references" in section:
        raise ReviewError(f"{where}: takes contexts or references, not both")
    if "contexts" in section:
        by_context: dict[str, list[polib.POEntry]] = {}
        for entry in live:
            by_context.setdefault(entry.msgctxt or "", []).append(entry)
        if missing := [context for context in section["contexts"] if context not in by_context]:
            raise ReviewError(f"{where}: not in the catalogue: {', '.join(missing)}")
        return [entry for context in dict.fromkeys(section["contexts"]) for entry in by_context[context]]
    if "references" in section:
        # fnmatchcase, since fnmatch would tell upper from lower case on Linux and not on Windows.
        if idle := [pattern for pattern in section["references"]
                    if not any(fnmatchcase(path, pattern) for entry in live for path, _ in entry.occurrences)]:
            raise ReviewError(f"{where}: no entry's source reference matches {', '.join(idle)}")
        return [entry for entry in live
                if any(fnmatchcase(path, pattern) for path, _ in entry.occurrences for pattern in section["references"])]
    return live


def _refuse_gaps(entries: Iterable[polib.POEntry], where: str) -> None:
    faults: dict[str, list[str]] = {}
    for entry in entries:
        if entry.msgid_plural:
            fault = "plural forms, which this document has no place for"
        elif not entry.msgstr:
            fault = "no translation"
        elif entry.fuzzy:
            fault = "a translation that needs editing"
        else:
            continue
        faults.setdefault(fault, []).append(entry.msgctxt or entry.msgid)
    if faults:
        raise ReviewError(f"{where}: " + "; ".join(f"{fault} for {', '.join(names)}" for fault, names in faults.items()))


def _former(catalogue: polib.POFile | None) -> dict[tuple[str, str], polib.POEntry]:
    """The former entries by context, and by English where there is no context or it stands for several entries."""
    found: dict[tuple[str, str], polib.POEntry] = {}
    shared = set()
    for entry in catalogue or ():
        if entry.obsolete or not entry.msgstr:
            continue
        found["text", f"{entry.msgctxt or ''}\x04{entry.msgid}"] = entry
        if entry.msgctxt:
            if ("context", entry.msgctxt) in found:
                shared.add(entry.msgctxt)
            found["context", entry.msgctxt] = entry
    for context in shared:
        del found["context", context]
    return found


def _add_once(values: list[str], value: str) -> None:
    if value not in values:
        values.append(value)


def read_sections(specification: dict, base: Path) -> list[Section]:
    """The sections with their rows, numbered through the document.

    A text that a section holds several times with one translation is one row, since the expert reads it once;
    the row map names every entry it stands for.
    """
    check_keys(specification, KEYS, "the file")
    check_keys(specification.get("labels", {}), dict.fromkeys(LABELS, TEXT), "labels")
    number = 0
    sections = []
    kinds = specification.get("kinds", {})
    for position, asked in enumerate(specification["sections"], 1):
        check_keys(asked, SECTION_KEYS, f"section {position}")
        where = f"section '{asked['heading']}'"
        entries = _entries(read_catalogue(base / asked["catalogue"], where), asked, where)
        _refuse_gaps(entries, where)
        former = _former(read_catalogue(base / asked["former"], where) if "former" in asked else None)
        rows: dict[tuple[str, str], Row] = {}
        for entry in entries:
            row = rows.get((entry.msgid, entry.msgstr))
            if row is None:
                number += 1
                row = rows[entry.msgid, entry.msgstr] = Row(number, entry.msgid, entry.msgstr)
            row.contexts.append(entry.msgctxt or "")
            before = former.get(("text", f"{entry.msgctxt or ''}\x04{entry.msgid}")) or former.get(("context", entry.msgctxt or ""))
            if before is not None and before.msgid != entry.msgid:
                _add_once(row.former_sources, before.msgid)
            if before is not None and before.msgstr != entry.msgstr:
                _add_once(row.former_translations, before.msgstr)
            if kind := kinds.get((entry.msgctxt or "").rsplit("/", 1)[-1]):
                _add_once(row.kinds, kind)
        if not rows:
            raise ReviewError(f"{where}: holds no entry")
        sections.append(Section(asked["heading"], asked["catalogue"], list(rows.values())))
    return sections


def quoted(text: str) -> str:
    """A Typst string literal, in which markup characters are text. Typst prints no tab, so one becomes spaces."""
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "    ") + '"'


def language_of(tag: str) -> str:
    """The arguments by which Typst knows a language, from which it derives the direction it is written in."""
    primary, _, region = tag.replace("-", "_").partition("_")
    return f"lang: {quoted(primary)}, region: {quoted(region) if region else 'none'}"


def typst_document(specification: dict, sections: Iterable[Section]) -> str:
    given = specification.get("labels", {})
    families = ", ".join(quoted(family) for family in FAMILIES)

    def label(key: str) -> str:
        return quoted(given[key]) if given.get(key) else f"en({quoted(LABELS[key])})"

    def earlier(texts: list[str], function: str) -> str:
        return "".join(f" + parbreak() + small({label('former')} + \": \" + {function}({quoted(text)}))" for text in texts)

    lines = [
        "// Generated by scripts/build-review-document.py. Do not edit: the catalogues are the source.",
        f"#set document(title: {quoted(specification['title'])}, date: auto)",
        f"#set text(font: ({families}), fallback: false, size: 9pt, {language_of(specification.get('document-language') or 'en')})",
        '#set page(paper: "a4", flipped: true, margin: 15mm, numbering: "1 / 1")',
        "#set par(leading: 0.55em)",
        "#show heading: set block(above: 1.4em, below: 0.8em)",
        f"#let en(s) = text({language_of('en')}, s)",
        f"#let tr(s) = text({language_of(specification['language'])}, s)",
        "#let small(s) = text(size: 7.5pt, fill: luma(80), s)",
        TABLE,
        "#title()",
    ]
    for paragraph in specification.get("introduction", "").strip().split("\n\n"):
        if paragraph:
            lines += [f"#par({quoted(' '.join(paragraph.split()))})", ""]
    for section in sections:
        lines += [
            f"#heading(level: 1, {quoted(section.heading)})",
            "#review-table(",
            "  (" + ", ".join(label(key) for key in ("number", "source", "translation", "remark")) + "),",
        ]
        for row in section.rows:
            number = quoted(str(row.number)) + "".join(f" + linebreak() + small({quoted(kind)})" for kind in row.kinds)
            source = f"en({quoted(row.source)})" + earlier(row.former_sources, "en")
            translation = f"tr({quoted(row.translation)})" + earlier(row.former_translations, "tr")
            lines.append(f"  ([#({number})], [#({source})], [#({translation})], []),")
        lines += [")", ""]
    return "\n".join(lines) + "\n"


def write_row_map(path: Path, sections: Iterable[Section]) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, delimiter="\t", lineterminator="\n")
        writer.writerow(("number", "catalogue", "msgctxt", "msgid", "msgstr"))
        for section in sections:
            for row in section.rows:
                for context in row.contexts:
                    writer.writerow((row.number, section.catalogue, context, row.source, row.translation))


def compile_pdf(source: Path, target: Path) -> None:
    try:
        done = subprocess.run(["typst", "compile", "--font-path", str(FONTS), "--ignore-system-fonts", "--pdf-standard", "a-2a,ua-1",
                               str(source), str(target)], capture_output=True, text=True, encoding="utf-8", check=False)
    except FileNotFoundError as error:
        raise ReviewError("a .pdf is compiled by Typst, which is not on the PATH") from error
    if done.returncode or "warning:" in done.stderr:
        raise ReviewError(f"Typst did not compile the document cleanly:\n{done.stderr.strip()}")


def replace_together(made: dict[Path, Path], keep: Path) -> None:
    """Move the files made to their places, all of them or none, so that a document never stands beside another's row map."""
    aside: dict[Path, Path] = {}
    placed: list[Path] = []
    try:
        for target in made.values():
            if target.exists():
                os.replace(target, keep / f"{target.name}.former")
                aside[target] = keep / f"{target.name}.former"
        for source, target in made.items():
            os.replace(source, target)
            placed.append(target)
    except OSError as error:
        for target in placed:
            target.unlink()
        for target, former in aside.items():
            os.replace(former, target)
        raise ReviewError(f"cannot replace {error.filename}, which another program may have open: {error.strerror}") from error


def build(specification: dict, base: Path, out: Path) -> list[Section]:
    sections = read_sections(specification, base)
    folder = out.resolve().parent
    if not folder.is_dir():
        raise ReviewError(f"there is no folder {folder} to write the document to")
    # Beside the target, since a file can be moved into its place only on the same drive.
    with tempfile.TemporaryDirectory(dir=folder) as directory:
        work = Path(directory)
        source, document, row_map = work / "review.typ", work / f"made{out.suffix}", work / "made.tsv"
        source.write_text(typst_document(specification, sections), encoding="utf-8", newline="\n")
        if out.suffix == ".pdf":
            compile_pdf(source, document)
        else:
            document = source
        write_row_map(row_map, sections)
        replace_together({document: out, row_map: out.with_name(f"{out.name}.rows.tsv")}, work)
    return sections


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("specification", type=Path, help="the YAML file that says what the document holds")
    parser.add_argument("--out", type=Path, required=True, help="the document, .typ or .pdf")
    options = parser.parse_args(argv)
    if options.out.suffix not in (".typ", ".pdf"):
        parser.error("--out takes a .typ or a .pdf file")
    try:
        sections = build(read_specification(options.specification), options.specification.parent, options.out)
    except ReviewError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(f"{options.out}: {sum(len(section.rows) for section in sections)} rows in {len(sections)} section(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
