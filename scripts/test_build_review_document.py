#!/usr/bin/env python3
"""Tests for build-review-document.py: what a reviewer gets to read, and that an answer finds its entry again.

A document that leaves a text out is the failure that matters, since the reviewer cannot see it, so the
refusals are tested as closely as the rows, and that no text is cut is read from the pages Typst lays out.
"""

import csv
import importlib.util
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import polib
import pytest
from ruamel.yaml import YAML

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "scripts" / "build-review-document.py"
TYPST_FONTS = ("--font-path", str(REPO / "common" / "fonts"), "--ignore-system-fonts")

# The script's name is a command's, with hyphens, so it is loaded by its path.
spec = importlib.util.spec_from_file_location("build_review_document", SCRIPT)
tool = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = tool  # where dataclasses looks up the module of a class
spec.loader.exec_module(tool)

MARKUP = 'Take "#{x}" *not* _that_ $1$, @ref, [a] \\name // b\nnew line <c> `d`'


def catalogue(path: Path, *entries: tuple, flags: tuple = ()) -> Path:
    """A catalogue of (context, English, translation[, source file]) entries."""
    po = polib.POFile(encoding="utf-8")
    po.metadata = {"Content-Type": "text/plain; charset=UTF-8"}
    for context, english, translation, *source in entries:
        po.append(polib.POEntry(msgctxt=context, msgid=english, msgstr=translation, flags=list(flags),
                                occurrences=[(name, "1") for name in source]))
    po.save(str(path))
    return path


def build(directory: Path, specification: dict, out: str = "review.typ") -> tuple[int, Path]:
    path = directory / "review.yaml"
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        YAML().dump({"title": "Texts to review", "language": "uk", **specification}, handle)
    return tool.main([str(path), "--out", str(directory / out)]), directory / out


def run(directory: Path, specification: str, out: str = "review.typ") -> int:
    """Build from a file as somebody writes it by hand."""
    path = directory / "review.yaml"
    path.write_text(f"{specification}\n", encoding="utf-8", newline="\n")
    return tool.main([str(path), "--out", str(directory / out)])


def one_section(**section: object) -> dict:
    return {"sections": [{"heading": "A", "catalogue": "a.po", **section}]}


def row_map(document: Path) -> list[dict]:
    with document.with_name(f"{document.name}.rows.tsv").open(encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def typst() -> str:
    """Typst, or a skip, except on a runner, where a check that did not run must not read as one that passed."""
    found = shutil.which("typst")
    if found:
        return found
    if os.environ.get("CI"):
        pytest.fail("typst is missing on this runner")
    pytest.skip("typst is not installed")


def query(document: Path, probe: str) -> object:
    """What a Typst expression says about the laid-out document, whose elements it finds with query()."""
    found = subprocess.run([typst(), "eval", *TYPST_FONTS, probe, "--in", str(document)],
                           capture_output=True, text=True, encoding="utf-8", check=False)
    assert found.returncode == 0, found.stderr
    return json.loads(found.stdout)


def flat(node: object) -> str:
    """The text of a piece of content, as Typst writes it to JSON."""
    if isinstance(node, list):
        return "".join(map(flat, node))
    if not isinstance(node, dict):
        return ""
    if node.get("func") in ("linebreak", "parbreak"):
        return "\n"
    if node.get("func") == "space":
        return " "
    if isinstance(node.get("text"), str):
        return node["text"]
    return "".join(flat(node.get(key)) for key in ("body", "child", "children"))


def cells(document: Path) -> list[list[str]]:
    """The cells of each table row, the header row first."""
    out = []
    for table in query(document, "query(table)"):
        for child in table["children"]:
            out += [flat(cell) for cell in (child["children"] if child["func"] == "header" else [child])]
    return [out[n:n + 4] for n in range(0, len(out), 4)]


# ── The rows and their map ──────────────────────────────────────────────────────────────────────────


def test_rows_are_numbered_through_the_document_and_lead_back_to_their_entries(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "Yes", "Так"), ("x/2", "No", "Ні"), ("x/3", "Yes", "Так"))
    catalogue(tmp_path / "b.po", ("y/1", "Blood", "Кров"))
    code, out = build(tmp_path, {"sections": [{"heading": "A", "catalogue": "a.po"}, {"heading": "B", "catalogue": "b.po"}]})
    assert code == 0
    assert [(r["number"], r["catalogue"], r["msgctxt"], r["msgid"], r["msgstr"]) for r in row_map(out)] == [
        ("1", "a.po", "x/1", "Yes", "Так"), ("1", "a.po", "x/3", "Yes", "Так"), ("2", "a.po", "x/2", "No", "Ні"),
        ("3", "b.po", "y/1", "Blood", "Кров")]


def test_one_english_text_with_two_translations_is_two_rows(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "Other", "Інше"), ("x/2", "Other", "Інші"))
    _, out = build(tmp_path, one_section())
    assert [(r["number"], r["msgstr"]) for r in row_map(out)] == [("1", "Інше"), ("2", "Інші")]


def test_contexts_choose_the_entries_and_their_order(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"), ("x/2", "Two", "Два"), ("x/3", "Three", "Три"))
    _, out = build(tmp_path, one_section(contexts=["x/3", "x/1"]))
    assert [r["msgctxt"] for r in row_map(out)] == ["x/3", "x/1"]


def test_a_context_that_several_entries_share_brings_them_all(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("list", "One", "Один"), ("list", "Two", "Два"))
    _, out = build(tmp_path, one_section(contexts=["list"]))
    assert [r["msgid"] for r in row_map(out)] == ["One", "Two"]


def test_references_choose_the_entries_of_a_source_by_its_exact_name(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", (None, "One", "Один", "doc/definitions/nec.adoc"), (None, "Two", "Два", "doc/main.adoc"),
              (None, "Three", "Три", "Doc/definitions/nec.adoc"))
    _, out = build(tmp_path, one_section(references=["doc/definitions/*"]))
    assert [r["msgid"] for r in row_map(out)] == ["One"]


# ── What is refused ─────────────────────────────────────────────────────────────────────────────────


@pytest.mark.parametrize(("section", "named"), [
    ({"contexts": ["x/1", "x/9"]}, "x/9"),
    ({"contexts": ["x/1", "x/2"]}, "no translation for x/2"),
    ({}, "no translation for x/2"),
    ({"references": ["doc/none.adoc"]}, "doc/none.adoc"),
    ({"contexts": ["x/1"], "references": ["*"]}, "not both"),
    ({"contexts": []}, "no entry"),
    ({"context": ["x/1"]}, "unknown key(s) context"),
    ({"heading": ""}, "has no heading"),
    ({"catalogue": "none.po"}, "none.po"),
    ({"contexts": ["x/1"], "former": "none.po"}, "none.po"),
], ids=["a context that does not exist", "an untranslated entry asked for", "an untranslated entry of a whole catalogue",
        "a pattern that matches nothing", "two selections at once", "a section without entries", "a misspelt key",
        "a section without a heading", "a catalogue that does not exist", "a former catalogue that does not exist"])
def test_a_document_with_a_gap_is_refused(tmp_path: Path, capsys: pytest.CaptureFixture, section: dict, named: str) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один", "doc/a.adoc"), ("x/2", "Two", ""))
    code, out = build(tmp_path, one_section(**section))
    assert code == 1
    assert named in capsys.readouterr().err
    assert not out.exists() and not out.with_name(f"{out.name}.rows.tsv").exists()


def test_an_unknown_key_of_the_file_is_refused(tmp_path: Path, capsys: pytest.CaptureFixture) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    assert build(tmp_path, {"introducton": "Read me.", **one_section()})[0] == 1
    assert "introducton" in capsys.readouterr().err


@pytest.mark.parametrize(("lines", "named"), [
    ("title: 2026", "title has to be a text"),
    ("title: 2026-12-28", "title has to be a text"),
    ("title: T\nintroduction:", "introduction has to be a text"),
    ("title: T\nlabels: {remark: 1}", "labels has to be"),
    ("title: T\nkinds: [NAME, Label]", "kinds has to be"),
    ("title: T\nkinds: {1: Label}", "kinds has to be"),
], ids=["a number as the title", "a date as the title", "an introduction without a value", "a number as a label", "kinds as a list",
        "a number as a kind"])
def test_a_value_that_is_not_what_its_key_needs_is_refused(
        tmp_path: Path, capsys: pytest.CaptureFixture, lines: str, named: str) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    assert run(tmp_path, f"{lines}\nlanguage: uk\nsections: [{{heading: A, catalogue: a.po}}]") == 1
    assert named in capsys.readouterr().err


@pytest.mark.parametrize(("lines", "named"), [
    ("contexts:", "contexts has to be a list"),
    ("contexts: x/1", "contexts has to be a list"),
    ("contexts: [x/1, 2]", "contexts has to be a list"),
    ("references:", "references has to be a list"),
    ("former:", "former has to be a text"),
], ids=["contexts without a value", "one context that is no list", "a number as a context", "references without a value",
        "a former catalogue without a value"])
def test_a_value_of_a_section_that_is_not_what_its_key_needs_is_refused(
        tmp_path: Path, capsys: pytest.CaptureFixture, lines: str, named: str) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    assert run(tmp_path, f"title: T\nlanguage: uk\nsections:\n  - heading: A\n    catalogue: a.po\n    {lines}") == 1
    assert f"section 1: {named}" in capsys.readouterr().err


@pytest.mark.parametrize(("text", "named"), [
    ("title: [T", "review.yaml"),
    ("title: T\ntitle: U", "review.yaml"),
    ("", "the file"),
    ("- title: T", "the file"),
    ("title: T\nlanguage: uk\nsections: {heading: A, catalogue: a.po}", "sections has to be a list"),
    ("title: T\nlanguage: uk\nsections: [A]", "section 1"),
], ids=["a bracket left open", "a key given twice", "an empty file", "a list", "sections that are no list", "a section that is a text"])
def test_a_file_that_describes_no_document_is_refused(tmp_path: Path, capsys: pytest.CaptureFixture, text: str, named: str) -> None:
    assert run(tmp_path, text) == 1
    assert named in capsys.readouterr().err


def test_files_that_cannot_be_read_or_written_are_named(tmp_path: Path, capsys: pytest.CaptureFixture) -> None:
    asked = "title: T\nlanguage: uk\nsections: [{heading: A, catalogue: a.po}]"
    assert tool.main([str(tmp_path / "none.yaml"), "--out", str(tmp_path / "review.typ")]) == 1
    assert "none.yaml" in capsys.readouterr().err
    (tmp_path / "a.po").write_text("no catalogue\n", encoding="utf-8", newline="\n")
    assert run(tmp_path, asked) == 1
    assert "a.po" in capsys.readouterr().err
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    assert run(tmp_path, asked, "none/review.typ") == 1
    assert f"no folder {(tmp_path / 'none').resolve()}" in capsys.readouterr().err


def test_a_pdf_without_typst_is_refused(tmp_path: Path, capsys: pytest.CaptureFixture, monkeypatch: pytest.MonkeyPatch) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    monkeypatch.setenv("PATH", str(tmp_path))
    assert build(tmp_path, one_section(), "review.pdf")[0] == 1
    assert "Typst" in capsys.readouterr().err


def test_a_translation_that_needs_editing_is_refused(tmp_path: Path, capsys: pytest.CaptureFixture) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "Less than 7 days", "Менше 5 днів"), flags=("fuzzy",))
    assert build(tmp_path, one_section())[0] == 1
    assert "needs editing for x/1" in capsys.readouterr().err


def test_plural_forms_are_refused_as_what_they_are(tmp_path: Path, capsys: pytest.CaptureFixture) -> None:
    po = polib.POFile(encoding="utf-8")
    po.append(polib.POEntry(msgctxt="x/1", msgid="day", msgid_plural="days", msgstr_plural={0: "день", 1: "дні", 2: "днів"}))
    po.save(str(tmp_path / "a.po"))
    assert build(tmp_path, one_section())[0] == 1
    assert "plural forms" in capsys.readouterr().err


# ── What is printed ─────────────────────────────────────────────────────────────────────────────────


def test_a_text_is_printed_as_it_stands_whatever_markup_it_resembles(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/NAME", MARKUP, MARKUP.replace("Take", "Візьміть")))
    code, out = build(tmp_path, {"kinds": {"NAME": "Label"}, "sections": [{"heading": "*A* #b", "catalogue": "a.po"}]})
    assert code == 0
    assert cells(out)[1:] == [["1\nLabel", MARKUP, MARKUP.replace("Take", "Візьміть"), ""]]


def test_a_tab_is_printed_as_spaces(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "left\tright", "ліворуч\tправоруч"))
    _, out = build(tmp_path, one_section())
    assert cells(out)[1][1:3] == ["left    right", "ліворуч    праворуч"]


def test_title_introduction_headings_and_column_labels_are_printed(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    code, out = build(tmp_path, {"title": "The title", "introduction": "First\nparagraph.\n\nSecond.", "labels": {"remark": "Your answer"},
                                 "sections": [{"heading": "The first", "catalogue": "a.po"}, {"heading": "The second", "catalogue": "a.po"}]})
    assert code == 0
    assert [flat(h["body"]) for h in query(out, "query(heading)")] == ["The first", "The second"]
    assert [flat(p["body"]) for p in query(out, "query(par)")][:2] == ["First paragraph.", "Second."]
    assert cells(out)[0] == ["No.", "English", "Translation", "Your answer"]
    assert [table["children"][0]["func"] for table in query(out, "query(table)")] == ["header", "header"], (
        "the labels are no header row, which repeats on each page and is tagged as one")
    assert query(out, "query(title).len()") == 1
    assert 'title: "The title"' in out.read_text(encoding="utf-8")


def test_a_former_text_is_printed_where_it_differs(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"), ("x/2", "Two", "Два"), ("x/3", "Three", "Три"), ("x/4", "Seven days", "Сім днів"),
              (None, "Five", "Пʼять"))
    catalogue(tmp_path / "old.po", ("x/1", "One", "Одне"), ("x/2", "Two", "Два"), ("x/4", "Five days", "Пʼять днів"), (None, "Five", "Пять"))
    code, out = build(tmp_path, {"labels": {"former": "Було"}, **one_section(former="old.po")})
    assert code == 0
    assert [row[1:3] for row in cells(out)[1:]] == [
        ["One", "Один\nБуло: Одне"], ["Two", "Два"], ["Three", "Три"],
        ["Seven days\nБуло: Five days", "Сім днів\nБуло: Пʼять днів"], ["Five", "Пʼять\nБуло: Пять"]]


def test_a_former_context_that_several_entries_share_is_matched_by_the_english(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", ("list", "One", "Один"), ("list", "Three", "Три"))
    catalogue(tmp_path / "old.po", ("list", "One", "Одне"), ("list", "Two", "Два"))
    _, out = build(tmp_path, one_section(former="old.po"))
    assert [row[1:3] for row in cells(out)[1:]] == [["One", "Один\nFormerly: Одне"], ["Three", "Три"]]


@pytest.mark.parametrize(("language", "document_language", "of_document", "of_translation"), [
    ("uk", None, ("en", "ltr"), ("uk", "ltr")),
    ("uk", "uk", ("uk", "ltr"), ("uk", "ltr")),
    ("he", None, ("en", "ltr"), ("he", "rtl")),
    ("he", "he", ("he", "rtl"), ("he", "rtl")),
    ("yi", None, ("en", "ltr"), ("yi", "rtl")),
    ("yi", "yi", ("yi", "rtl"), ("yi", "rtl")),
], ids=["Ukrainian in an English document", "Ukrainian", "Hebrew in an English document", "Hebrew", "Yiddish in an English document",
        "Yiddish"])
def test_every_text_carries_its_own_language_and_direction(
        tmp_path: Path, language: str, document_language: str | None, of_document: tuple, of_translation: tuple) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "@"))
    asked = {"language": language, **({"document-language": document_language} if document_language else {}), "labels": {"translation": "%"}}
    code, out = build(tmp_path, {**asked, **one_section()})
    assert code == 0
    # A mark before and one after each text say which language is in force there and, by where they land, how the text runs.
    source = out.read_text(encoding="utf-8")
    source = source.replace("#title()", "#title()\n#context [#metadata(text.lang) <document>]")
    for function in ("en", "tr"):
        start = source.index(f"#let {function}(s) = ")
        end = source.index("\n", start)
        line = source[start:end]
        mark = f"box(context [#metadata(text.lang) <{function}>])"
        source = source.replace(line, line.replace(", s)", f", {mark} + s + {mark})"))
    out.write_text(source, encoding="utf-8", newline="\n")

    def language_and_direction(function: str) -> list[tuple[str, str]]:
        marks = query(out, f"query(<{function}>).map(m => (m.value, m.location().position().x / 1pt))")
        assert all(before[0] == after[0] and before[1] != after[1] for before, after in zip(marks[::2], marks[1::2]))
        return [(before[0], "ltr" if before[1] < after[1] else "rtl") for before, after in zip(marks[::2], marks[1::2])]

    # The document runs as its columns do: the number's comes first, the English text's after it.
    number, *_, text = query(out, "query(<en>).map(m => m.location().position().x / 1pt)")[::2]
    assert (query(out, "query(<document>).first().value"), "ltr" if number < text else "rtl") == of_document
    assert language_and_direction("tr") == [of_translation]
    # The source text, and the labels that nobody has given, which are English whatever the document's language is.
    assert language_and_direction("en") == [("en", "ltr")] * 4, (
        "the English text and the three English labels are not all marked as English")


# ── Whole pages ─────────────────────────────────────────────────────────────────────────────────────


@pytest.mark.parametrize("case", ["many short lines", "many short lines in English", "a long text", "a long label of the kind", "many kinds"])
def test_no_text_is_cut_when_a_row_is_taller_than_the_page(tmp_path: Path, case: str) -> None:
    lines = "\n".join(f"рядок {n}" for n in range(80))
    english, translation, contexts, kinds = "Text", "Текст", ["x/1"], {}
    if case == "many short lines":
        translation = lines
    elif case == "many short lines in English":
        english = lines.replace("рядок", "line")
    elif case == "a long text":
        translation = "Довгий текст. " * 500
    elif case == "a long label of the kind":
        kinds = {"1": "Дуже довга назва виду тексту " * 40}
    else:
        contexts = [f"x/{n}" for n in range(80)]
        kinds = {str(n): f"Вид {n}" for n in range(80)}
    catalogue(tmp_path / "a.po", *((context, english, translation) for context in contexts))
    code, out = build(tmp_path, {"kinds": kinds, **one_section()})
    assert code == 0
    # Each cell ends with a mark. A mark on the page of the table's first row, or below the page's edge, is one whose text was cut.
    source = out.read_text(encoding="utf-8").replace("row.map(cell => table.cell(breakable: breakable, cell))",
                                                     "row.map(cell => table.cell(breakable: breakable, cell + [#metadata(0) <end>]))")
    assert "<end>" in source
    out.write_text(source, encoding="utf-8", newline="\n")
    ends = query(out, "query(<end>).map(m => { let p = m.location().position(); (p.page, p.y / 1mm) })")
    assert max(page for page, _ in ends) > 1, "a row taller than the page does not go on to the next one"
    assert all(y < 196 for _, y in ends), "a cell ends below the page's lower margin, so its last lines are cut"


def test_a_row_that_fits_a_page_is_not_split_between_two(tmp_path: Path) -> None:
    catalogue(tmp_path / "a.po", *((f"x/{n}", f"Text {n}", f"Рядок {n}. " * 60) for n in range(30)))
    code, out = build(tmp_path, one_section())
    assert code == 0
    source = out.read_text(encoding="utf-8").replace(
        "row.map(cell => table.cell(breakable: breakable, cell))",
        "row.map(cell => table.cell(breakable: breakable, [#metadata(0) <start>] + cell + [#metadata(0) <end>]))")
    out.write_text(source, encoding="utf-8", newline="\n")
    starts, ends = (query(out, f"query(<{mark}>).map(m => m.location().page())") for mark in ("start", "end"))
    assert len(starts) == 120 and starts[-1] > 1
    assert starts == ends


# ── The PDF, and what a failed run leaves ───────────────────────────────────────────────────────────


@pytest.mark.parametrize("language", ["uk", "he", "ne"])
def test_the_pdf_is_archival_and_accessible_and_knows_its_language(tmp_path: Path, language: str) -> None:
    typst()
    text = {"uk": "Обʼєкт ☑", "he": "טקסט ☐", "ne": "पाठ"}[language]
    catalogue(tmp_path / "a.po", *((f"x/{n}", f"Text {n}", f"{text} {n}") for n in range(80)))
    code, out = build(tmp_path, {"language": language, "document-language": language, "introduction": text, **one_section()}, "review.pdf")
    assert code == 0
    blob = out.read_bytes()
    for marker, what in ((b"pdfaid", "PDF/A"), (b"conformance>A", "the accessible level"), (b"pdfuaid", "PDF/UA"),
                         (f"/Lang ({language})".encode(), "its language")):
        assert marker in blob.replace(b"/Lang(", b"/Lang ("), f"the document does not declare {what}"
    assert len({r["number"] for r in row_map(out)}) == 80


@pytest.mark.parametrize("fault", ["a letter the fonts lack", "a warning of Typst"])
def test_a_failed_run_leaves_the_earlier_document_and_its_map(
        tmp_path: Path, capsys: pytest.CaptureFixture, monkeypatch: pytest.MonkeyPatch, fault: str) -> None:
    typst()
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    code, out = build(tmp_path, one_section(), "review.pdf")
    assert code == 0
    before = out.read_bytes(), row_map(out)
    if fault == "a letter the fonts lack":
        catalogue(tmp_path / "a.po", ("x/2", "Two", "一"))
    else:
        catalogue(tmp_path / "a.po", ("x/2", "Two", "Два"))
        monkeypatch.setattr(tool, "FAMILIES", (*tool.FAMILIES, "No Such Family"))
    assert build(tmp_path, one_section(), "review.pdf")[0] == 1
    assert "Typst" in capsys.readouterr().err
    assert (out.read_bytes(), row_map(out)) == before
    assert sorted(p.name for p in tmp_path.iterdir()) == ["a.po", "review.pdf", "review.pdf.rows.tsv", "review.yaml"]


def test_a_file_that_cannot_be_replaced_leaves_both_as_they_were(
        tmp_path: Path, capsys: pytest.CaptureFixture, monkeypatch: pytest.MonkeyPatch) -> None:
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    _, out = build(tmp_path, one_section())
    before = out.read_bytes(), row_map(out)
    catalogue(tmp_path / "a.po", ("x/2", "Two", "Два"))
    replace = os.replace

    def refuse_the_map(source: object, target: object) -> None:
        if Path(source).name == "made.tsv":
            raise PermissionError(13, "in use", str(target))
        replace(source, target)

    monkeypatch.setattr(tool.os, "replace", refuse_the_map)
    assert build(tmp_path, one_section())[0] == 1
    assert "review.typ.rows.tsv" in capsys.readouterr().err
    assert (out.read_bytes(), row_map(out)) == before


def test_the_map_of_a_typst_source_does_not_replace_that_of_a_pdf(tmp_path: Path) -> None:
    typst()
    catalogue(tmp_path / "a.po", ("x/1", "One", "Один"))
    _, pdf = build(tmp_path, one_section(), "review.pdf")
    catalogue(tmp_path / "a.po", ("x/2", "Two", "Два"))
    build(tmp_path, one_section(), "review.typ")
    assert [r["msgid"] for r in row_map(pdf)] == ["One"]


def test_the_help_describes_the_file(capsys: pytest.CaptureFixture) -> None:
    with pytest.raises(SystemExit):
        tool.main(["--help"])
    text = capsys.readouterr().out
    for key in (*tool.KEYS, *tool.SECTION_KEYS):
        assert f"{key}:" in text, f"the help does not name the key {key}"
