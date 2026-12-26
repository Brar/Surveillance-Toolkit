#!/usr/bin/env python3
"""Tests for check-catalogue-typography.py, for the Weblate flag beside it, and for the committed catalogues.

Three things are held here:

1. what the checker rejects and what it lets through, each case a one-entry catalogue given to the
   script's own entry point, whose return value is the exit code a caller acts on;
2. the project flag that docs/weblate-checks-adoption.md records for Weblate, which has to give the
   checker's answer. The flag is read out of the document, so the text a maintainer copies into Weblate is
   the text that was tested;
3. the committed catalogues of every language that has rules.

The flag is tried with Python's own `re`, which Weblate compiles a flag's pattern with before it hands it
to the `regex` module, and the pattern uses nothing in which the two differ.
"""

import importlib.util
import re
import subprocess
import sys
from pathlib import Path
from types import SimpleNamespace

import polib
import pytest

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "scripts" / "check-catalogue-typography.py"
REGISTER = REPO / "docs" / "weblate-checks-adoption.md"

# The script's name is a command's, with hyphens, so it is loaded by its path.
spec = importlib.util.spec_from_file_location("check_catalogue_typography", SCRIPT)
checker = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = checker  # where dataclasses looks up the module of a class
spec.loader.exec_module(checker)

# Every figure of the reports is written like this one, and its description is translated prose.
FIGURE = '![Кнопка](img/fig-a.png){{#fig-a fig-alt="{0}"}}'

# A name for the case, the translation, and what the report has to name.
REJECTED = [
    ("typewriter apostrophe", "м'яч", "U+0027"),
    ("closing single quotation mark", "м’яч", "U+2019"),
    ("opening single quotation mark", "м‘яч", "U+2018"),
    ("backtick, typed where the layout has no apostrophe", "м`яч", "U+0060"),
    ("acute accent", "м´яч", "U+00B4"),
    ("reversed single quotation mark", "м‛яч", "U+201B"),
    ("prime", "м′яч", "U+2032"),
    ("apostrophe in capitals", "ЗДОРОВ'Я", "U+0027"),
    ("apostrophe before є, outside the range а to я", "об'єкт", "U+0027"),
    ("apostrophe before ї, outside it too", "з'їзд", "U+0027"),
    ("apostrophe before Ї in capitals", "З'ЇЗД", "U+0027"),
    ("apostrophe before a soft hyphen", "обов'\u00adязкове", "between letters"),
    ("apostrophe after a soft hyphen", "під\u00ad'їзд", "between letters"),
    ("acute accent before a soft hyphen", "обов´\u00adязкове", "U+00B4"),
    ("acute accent after a soft hyphen", "під\u00ad´їзд", "U+00B4"),
    ("apostrophe on a later line", "перший рядок\nдругий м'яч", "U+0027"),
    ("apostrophe in inline code", "поле `Ім'я`", "U+0027"),
    ("apostrophe inside a formula's text", 'stem:["Кількість м\'ячів" = 1]', "U+0027"),
    ("quotation in prose", 'Виберіть "Так", якщо так', "U+0022"),
    ("quotation on a later line", 'перший рядок\nдругий "рядок"', "U+0022"),
    ("quoted placeholder", 'Додано "#{S7Dulo4dt8O}" для пацієнта', "U+0022"),
    ("quoted name in Latin script", 'Задає змінну "MRSA" для збудників', "U+0022"),
    ("quotation in a figure's caption", '![Кнопка "Готово"](img/fig-a.png){#fig-a}', "U+0022"),
    ("quotation in inline code", 'поле `"Назва"`', "U+0022"),
    ("quotation right after an equals sign", 'Запис x="Так" помилковий', "U+0022"),
    ("quotation inside a figure's description", FIGURE.format('Кнопка \\"Готово\\" внизу'), "U+0022"),
    ("figure's description without its closing mark", '![Кнопка](img/fig-a.png){#fig-a fig-alt="Знімок екрана}',
     "U+0022"),
    ("figure's description without its opening mark", '![Кнопка](img/fig-a.png){#fig-a fig-alt=Знімок екрана"}',
     "U+0022"),
    ("quotation after a formula",'stem:["Частка" = 1] означає "багато"', "U+0022"),
    ("quotation after inline R", '`r x["a"]` означає "багато"', "U+0022"),
    ("quotation in single typewriter marks", "Кнопка 'Готово' внизу", "U+0027"),
    ("placeholder in single typewriter marks", "Пацієнта '{patient_id}' не знайдено", "U+0027"),
    ("format in single typewriter marks", "Введіть вік як 'ww+d'", "U+0027"),
    ("single typewriter mark that only opens", "Кнопка 'Готово» внизу", "U+0027"),
    ("single typewriter mark that only closes", "Кнопка «Готово' внизу", "U+0027"),
    ("quotation in single typewriter marks inside a figure's description", FIGURE.format("Кнопка 'Готово'"),
     "U+0027"),
    ("quotation in English single marks", "Кнопка ‘Готово’ внизу", "U+2018"),
    ("quotation in English double marks", "Кнопка “Готово” внизу", "U+201D"),
    ("quotation opened as in English and closed as in Ukrainian", "Кнопка “Готово“ внизу", "U+201C"),
    ("quotation closed as in Polish", "Кнопка „Готово” внизу", "U+201D"),
    ("English mark after a correct quotation", "Кнопка „Готово“ або “Далі", "U+201C"),
    ("quoted name and nothing else", '"MRSA"', "U+0022"),
]

ACCEPTED = [
    ("the Ukrainian apostrophe", "мʼяч"),
    ("Ukrainian quotation marks", "Виберіть «Так», а не «Ні»"),
    ("a quotation inside a quotation", "Напис «Кнопка „Готово“ внизу» помилковий"),
    ("a formula's quoted text", 'stem:["Частка ЦВК" = "Дні" / "Усього днів" xx 100]'),
    ("a figure's description", FIGURE.format("Знімок екрана, на якому виділено кнопку.")),
    ("a figure's description that ends in a letter", FIGURE.format("Знімок екрана")),
    ("a figure's description that holds a quotation", FIGURE.format("Кнопка «Готово»")),
    ("a figure's description that holds inline R", FIGURE.format('Частка `r x["a"]` за шкалою O\'Brien')),
    ("an inline R span", 'Інфекції.`r if (nzchar(x)) paste0(" ", x)`'),
    ("an inline R span's element name", '`r sR[["tbl-infectious-agent-detection-rate"]]$intro`'),
    ("an inline R span with single marks", "Інфекції `r x['a']` і далі"),
    ("inline code between two words", "поле `назва` і поле `дата`"),
    ("words and signs that begin like markup", "stem = 5, s=6, а також `rm`"),
    ("a Latin name's own apostrophe", "Аґар O'Meara і шкала O’Brien"),
    ("no translation yet", ""),
]


def catalogue(directory, translation, language="uk", before_header="", flags="", name="draft.po"):
    """A catalogue of one entry, written as Weblate writes one: LF, UTF-8, unwrapped."""
    escaped = translation.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    lines = [
        *([before_header, ""] if before_header else []),
        'msgid ""',
        'msgstr ""',
        f'"Language: {language}\\n"',
        '"Content-Type: text/plain; charset=UTF-8\\n"',
        "",
        *([flags] if flags else []),
        'msgctxt "dataElements/A/NAME"',
        'msgid "source"',
        f'msgstr "{escaped}"',
        "",
    ]
    path = directory / name
    path.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    return path


@pytest.fixture
def check(capsys):
    """Run the checker as its command line does, but in this process: starting Python once for every case
    costs more than all the cases together."""
    def run(*arguments):
        try:
            code = checker.main([str(argument) for argument in arguments])
        except SystemExit as leaving:  # argparse, on an argument it refuses
            code = leaving.code
        printed = capsys.readouterr()
        return SimpleNamespace(code=code, out=printed.out, err=printed.err, all=printed.out + printed.err)
    return run


@pytest.mark.parametrize(("translation", "named"), [case[1:] for case in REJECTED],
                         ids=[case[0] for case in REJECTED])
def test_rejects(check, tmp_path, translation, named):
    result = check(catalogue(tmp_path, translation))
    assert result.code == 1, result.all
    assert named in result.out
    assert "dataElements/A/NAME" in result.out


@pytest.mark.parametrize("translation", [case[1] for case in ACCEPTED], ids=[case[0] for case in ACCEPTED])
def test_accepts(check, tmp_path, translation):
    result = check(catalogue(tmp_path, translation))
    assert result.code == 0, result.all


def test_a_string_that_needs_editing_is_checked_too(check, tmp_path):
    result = check(catalogue(tmp_path, "м'яч", flags="#, fuzzy"))
    assert result.code == 1, result.all


def test_an_obsolete_entry_is_passed_over(check, tmp_path):
    path = catalogue(tmp_path, "мʼяч")
    with path.open("a", encoding="utf-8", newline="\n") as file:
        file.write('\n#~ msgid "retired"\n#~ msgstr "м\'яч"\n')
    result = check(path)
    assert result.code == 0, result.all


def test_every_plural_form_is_checked(check, tmp_path):
    path = tmp_path / "plural.po"
    path.write_text("\n".join([
        'msgid ""', 'msgstr ""', '"Language: uk\\n"', '"Content-Type: text/plain; charset=UTF-8\\n"',
        '"Plural-Forms: nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && n%10<=4 && '
        '(n%100<10 || n%100>=20) ? 1 : 2);\\n"',
        "", 'msgid "ball"', 'msgid_plural "balls"',
        'msgstr[0] "мʼяч"', 'msgstr[1] "мʼячі"', 'msgstr[2] "м\'ячів"', "",
    ]), encoding="utf-8", newline="\n")
    result = check(path)
    assert result.code == 1, result.all


def test_a_header_set_off_by_a_blank_line_is_still_read(check, tmp_path):
    result = check(catalogue(tmp_path, "м'яч", before_header="# Ukrainian translations"))
    assert result.code == 1, result.all


def test_a_directory_is_searched_for_languages_with_rules(check, tmp_path):
    catalogue(tmp_path, "м'яч", name="reports.uk.po")
    catalogue(tmp_path, "l'âge", language="fr", name="reports.fr.po")
    result = check(tmp_path)
    assert result.code == 1, result.all
    assert "reports.uk.po [" in result.out
    assert "reports.fr.po [" not in result.out


def test_a_named_catalogue_without_rules_is_an_error_rather_than_a_pass(check, tmp_path):
    result = check(catalogue(tmp_path, "l'âge", language="fr"))
    assert result.code == 2, result.all
    assert "no typography rules for 'fr'" in result.err


def test_a_directory_with_nothing_to_check_is_an_error_rather_than_a_pass(check, tmp_path):
    (tmp_path / "reports").mkdir()
    catalogue(tmp_path / "reports", "м'яч")
    catalogue(tmp_path, "l'âge", language="fr")
    result = check(tmp_path)
    assert result.code == 2, result.all
    assert "holds no catalogue of a language with typography rules" in result.err


def test_a_missing_path_is_an_error_rather_than_a_pass(check, tmp_path):
    result = check(tmp_path / "absent.po")
    assert result.code == 2, result.all
    assert "absent.po" in result.err


def test_a_file_that_is_not_gettext_is_an_error_rather_than_a_finding(check, tmp_path):
    path = catalogue(tmp_path, "мʼяч")
    with path.open("a", encoding="utf-8", newline="\n") as broken:
        broken.write("a line that is not gettext\n")
    result = check(path)
    assert result.code == 2, result.all
    assert "draft.po cannot be read" in result.err


def test_a_file_in_another_encoding_is_an_error_rather_than_a_finding(check, tmp_path):
    path = catalogue(tmp_path, "м'яч")
    path.write_bytes(path.read_text(encoding="utf-8").encode("cp1251"))
    result = check(path)
    assert result.code == 2, result.all
    assert "draft.po cannot be read" in result.err


def test_the_command_itself_fails_and_reports_in_utf_8(tmp_path):
    result = subprocess.run([sys.executable, str(SCRIPT), str(catalogue(tmp_path, "м'яч"))],
                            capture_output=True, encoding="utf-8", check=False)
    assert result.returncode == 1, result.stdout + result.stderr
    assert "м'яч" in result.stdout


def test_the_committed_catalogues_hold_their_languages_typography(check):
    result = check()
    assert result.code == 0, result.all
    ukrainian = [file.name for file in (REPO / "po").glob("*.uk.po")]
    assert f" in {len(ukrainian)} catalogue(s) " in result.out, result.all


def weblate_pattern():
    """The pattern of the project flag, read from the register as Weblate reads it from its form."""
    flags = re.findall(r'^regex:r"(.+)"$', REGISTER.read_text(encoding="utf-8"), re.MULTILINE)
    assert len(flags) == 1, f"the register documents {len(flags)} regex flags, one was expected"
    pattern = flags[0]
    # Weblate refuses a longer pattern, ends the value at a bare quotation mark, and unescapes a
    # backslash before a quotation mark or another backslash.
    assert len(pattern) <= 1024
    assert '"' not in pattern
    assert "\\\\" not in pattern
    return re.compile(pattern)


# What the flag lets through although the checker rejects it, as the register says.
BEYOND_THE_FLAG = {"quoted name and nothing else"}


@pytest.mark.parametrize(("name", "translation"), [case[:2] for case in REJECTED],
                         ids=[case[0] for case in REJECTED])
def test_the_weblate_flag_fails_what_the_checker_rejects(name, translation):
    # Weblate fails a string in which the pattern finds nothing.
    assert bool(weblate_pattern().findall(translation)) == (name in BEYOND_THE_FLAG)


@pytest.mark.parametrize("translation", [case[1] for case in ACCEPTED], ids=[case[0] for case in ACCEPTED])
def test_the_weblate_flag_passes_what_the_checker_accepts(translation):
    assert weblate_pattern().findall(translation)


@pytest.mark.parametrize("name", ["reports", "documentation", "metadata"])
def test_the_weblate_flag_answers_as_the_checker_does_on_every_source_string(name):
    """The sources hold every shape of markup and of quotation that a translation has to deal with. As they
    stand, in English, the flag passes them all, as it has to pass every language but Ukrainian; with a
    Ukrainian word in front, it answers as the checker does."""
    pattern, rules = weblate_pattern(), checker.RULES["uk"]
    sources = [entry.msgid for entry in polib.pofile(str(REPO / "po" / f"{name}.pot"))]
    assert [text for text in sources if not pattern.findall(text)] == []
    ukrainian = [f"Так {text}" for text in sources]
    assert ([text for text in ukrainian if not pattern.findall(text)]
            == [text for text in ukrainian if any(checker.findings(text, rules))])


OTHER_SCRIPTS = [
    ("French", "l'âge de l'enfant"),
    ("Greek", 'Η ηλικία του "παιδιού"'),
    ("Hebrew", 'רמב"ם'),
    ("Nepali", 'पहिलो "हो"'),
]


@pytest.mark.parametrize("translation", [case[1] for case in OTHER_SCRIPTS],
                         ids=[case[0] for case in OTHER_SCRIPTS])
def test_the_weblate_flag_passes_every_other_script(translation):
    assert weblate_pattern().findall(translation)
