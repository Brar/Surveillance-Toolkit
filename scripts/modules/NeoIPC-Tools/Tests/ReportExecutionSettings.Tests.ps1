#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate holding the Partner and Reference Reports to a failing chunk that
    fails the render.

.DESCRIPTION
    A rendered Reference Report once typeset an R error into its body before a
    table, lost that table's sparse-data footnote and every later one, and the
    render still reported success. Two settings made that combination possible:
    the footnote fires only on a row whose count falls below the threshold, so
    nothing but a row that needs it shows whether it computed, and
    `execute: error: true` discards the halt where an error happens, which let a
    shown chunk's failure be typeset into the body and the chunks after it go on
    without what that chunk should have bound. A chunk hidden with `include: false`
    halts whatever `execute: error` says, so setup code is not what travels this way.

    So each of the two reports must set `execute: error: false` in its
    `_quarto.yml`, and no layer Quarto reads over it may re-set it: a
    profile or local configuration Quarto merges in, a directory's metadata, and
    a document's own YAML each take `execute`, and a document's own setting
    decides for that document alone, which is how one file could go on swallowing
    its errors while the report as a whole stops. Quarto stops its upward walk at a
    report's own `_quarto.yml` (quarto-cli 1.11.9 project-context.ts:616), so a layer
    above that file is never read; the gate holds that each report directory carries the
    file, which is what makes the layers below it the only ones Quarto merges. Quarto
    merges a `knitr:` configuration's `opts_chunk:` map over the chunk options it built
    from `execute`, at the top level and under a format, in each of those layers; the
    dotted `knitr.opts_chunk:` is not read, because Quarto passes it on as one key and a
    render with it halts as if it were absent. Beyond
    the configuration, a chunk's own `#| error: true` option outranks every one of
    those layers for that chunk, so no chunk of either report may carry it either,
    nor set the option from inside R with `opts_chunk$set(error = …)`, which carries
    to every chunk after it in the same render. The YAML is read with
    powershell-yaml, as the font gate reads it; only the chunk options are matched as
    text, being Quarto's own line format rather than YAML, and that last setting is
    read by R's parser, so this gate needs `Rscript` on the path.

    The Validation Report, the Partner Certificate and the Patient Data Report
    set no `execute:` block at all, and so inherit Quarto's own default; they are
    outside this gate.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportExecutionSettings.Tests.ps1
#>

BeforeDiscovery {
    $reports = @('Partner-Report', 'Reference-Report')
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $reportsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports')).Path

    # The `execute` a parsed Quarto configuration carries, wherever it sits: at
    # its top level, under `format: <fmt>:`, or under a format's `variables:`,
    # which Quarto sends to the renderer beside the format's own settings.
    function Find-ExecuteSetting {
        param([System.Collections.IDictionary] $Config)
        if ($Config.Contains('execute')) { 'execute' }
        # Quarto lifts a bare execution key into the format's execute settings, so a
        # document or layer that writes `error: true` with no `execute:` key re-enables
        # the swallowed halt just the same.
        if ($Config.Contains('error')) { 'error' }
        if (-not $Config.Contains('format')) { return }
        $format = $Config['format']
        if ($format -isnot [System.Collections.IDictionary]) { return }
        foreach ($fmt in $format.Keys) {
            $fmtConfig = $format[$fmt]
            if ($fmtConfig -is [System.Collections.IDictionary]) {
                if ($fmtConfig.Contains('execute')) { "format.$fmt.execute" }
                if ($fmtConfig.Contains('error')) { "format.$fmt.error" }
                $variables = $fmtConfig['variables']
                if ($variables -is [System.Collections.IDictionary] -and $variables.Contains('execute')) {
                    "format.$fmt.variables.execute"
                }
            }
        }
    }

    # The places a report's own top-level `_quarto.yml` carries an execute setting beyond
    # its single sanctioned top-level `execute: error: false` — a bare top-level `error`, or
    # an execute or error under a format or its `variables:`. Those all swallow the halt,
    # while the top-level `execute` is the setting the report is supposed to carry.
    function Find-ExecuteSettingBeyondOwnTopLevel {
        param([System.Collections.IDictionary] $Config)
        @(Find-ExecuteSetting $Config) | Where-Object { $_ -ne 'execute' }
    }

    # The YAML Quarto reads from a .qmd or .Rmd, as one document, found the way
    # quarto-cli's readYamlFromMarkdown finds it.
    function Get-DocumentYaml {
        param([string] $Path)
        $multiline = [System.Text.RegularExpressions.RegexOptions]::Multiline
        $markdown = (Get-Content -Raw -LiteralPath $Path) -replace '\r\n?', "`n"
        $markdown = [regex]::Replace($markdown, '<!--[\W\w]*?-->', '', $multiline)
        $markdown = [regex]::Replace($markdown, '^([\t >]*`{3,})[^`\n]*\n[\W\w]*?\n\1\s*$', '', $multiline)
        $blocks = foreach ($match in [regex]::Matches($markdown,
                '(^)(---[ \t]*[\r\n]+(?![ \t]*[\r\n]+)[\W\w]*?[\r\n]+(?:---|\.\.\.))([ \t]*)$', $multiline)) {
            $block = $match.Groups[2].Value -replace '^---', '' -replace '---\s*$', ''
            $block = ($block -split "`n" | ForEach-Object TrimEnd) -join "`n"
            if (-not $block.StartsWith("`n`n") -and -not $block.StartsWith("`n---") -and $block.Trim()) { $block }
        }
        -join $blocks
    }

    # Whether a chunk-option `error` value discards the halt. Two readings, because the
    # renderer has two: a logical value is a truth value, so only `false`, `no`, `off`, `F`
    # keep the halt; a number, read through its text, is evaluate's stop_on_error, whose measured
    # scale is 0 continue over the error and 1 stop without signalling, so a number keeps the halt
    # only at 2. An empty value is no value at all and keeps it; a name, an expression, or anything
    # else is read as discarding it, because a false alarm here costs one look at a line while
    # a miss typesets an error into a published report.
    function Test-ChunkErrorValue {
        param($Value)
        if ($null -eq $Value) { return $false }
        if ($Value -is [bool]) { return $Value }
        # A number is read as its text: powershell-yaml hands `0`/`1`/`2` as integers, and the
        # text below is what every number, however typed, becomes — so a raw [int] needs no branch
        # of its own; the reader is fed a real integer directly in a dedicated test below.
        $text = "$Value".Trim().ToLowerInvariant()
        if (-not $text) { return $false }
        if ($text -in @('false', 'no', 'off', 'f')) { return $false }
        $number = [double]0
        if ($text -match '^(?<n>[0-9]+)l?$' -and [double]::TryParse($Matches.n, [ref]$number)) {
            return ($number -ne 2)
        }
        $true
    }

    # Whether a configuration's own `knitr: opts_chunk:` map holds an `error` that is not
    # false. The dotted spelling `knitr.opts_chunk:` is not read here: Quarto hands the
    # whole dotted name to the renderer as one key, and a render with that spelling halts
    # as if the line were absent (measured on Quarto 1.11.9), so flagging it would enforce
    # dead configuration. A format's `variables:` goes to Pandoc, not to the renderer.
    function Test-ChunkErrorKnitrMap {
        param([System.Collections.IDictionary] $Config)
        if (-not $Config.Contains('knitr')) { return $false }
        $knitr = $Config['knitr']
        if ($knitr -isnot [System.Collections.IDictionary]) { return $false }
        if (-not $knitr.Contains('opts_chunk')) { return $false }
        $opts = $knitr['opts_chunk']
        if ($opts -isnot [System.Collections.IDictionary]) { return $false }
        if (-not $opts.Contains('error')) { return $false }
        Test-ChunkErrorValue $opts['error']
    }

    # The chunk-option `error` a configuration carries through Quarto's `knitr:` key, at
    # its top level or under a format. Quarto merges that map over the chunk options it
    # built from `execute` (quarto-cli 1.11.9 src/resources/rmd/execute.R:365-371), and a
    # render with `knitr: opts_chunk: error: true` in the project's `_quarto.yml` typeset a
    # failing chunk although the same file set `execute: error: false`.
    function Find-ChunkErrorKnitrSetting {
        param([System.Collections.IDictionary] $Config)
        if (Test-ChunkErrorKnitrMap $Config) { 'knitr.opts_chunk' }
        if (-not $Config.Contains('format')) { return }
        $format = $Config['format']
        if ($format -isnot [System.Collections.IDictionary]) { return }
        foreach ($fmt in $format.Keys) {
            $fmtConfig = $format[$fmt]
            if ($fmtConfig -is [System.Collections.IDictionary] -and (Test-ChunkErrorKnitrMap $fmtConfig)) {
                "format.$fmt.knitr.opts_chunk"
            }
        }
    }

    # The lines of a document in which a chunk opts out of the halt, in either form it can
    # be written: the block-option comment line, or the option in the chunk header. Both
    # are the same opt-out to the renderer, which reads the value rather than the spelling
    # `true`: `on`, `T`, `error=TRUE` and a `!expr` value discard the halt, as does a number
    # other than 2, since a number is evaluate's stop_on_error and only 2 halts. What means
    # logical false (`false`, `no`, `off`, `F`) leaves it standing, and a value that is no
    # value at all is no opt-out. A value outside both readings is read as an opt-out: a
    # false alarm here costs one look at a line, a miss lets an error be typeset.
    function Find-ChunkErrorOptOut {
        param([string] $Path)
        $blockPattern = '^[ \t]*#[ \t]*\|[ \t]*error[ \t]*:[ \t]*(.*?)[ \t]*(?:\s\#.*)?$'
        $headerPattern = '^[ \t]*`{3,}\{[rR][^}\n]*[ ,({]error[ \t]*=[ \t]*([^,}\n]*)'
        $block = @(Select-String -LiteralPath $Path -Pattern $blockPattern)
        $header = @(Select-String -LiteralPath $Path -Pattern $headerPattern)
        $lines = foreach ($found in ($block + $header)) {
            $value = $found.Matches[0].Groups[1].Value.Trim()
            if (-not (Test-ChunkErrorValue $value)) { continue }
            $found.LineNumber
        }
        @($lines | Sort-Object -Unique)
    }
}

Describe 'The <_> fails the render on a failing chunk' -ForEach $reports {
    BeforeAll {
        $reportDir = Join-Path $reportsDir $_
    }

    It 'sets execute: error: false in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        $execute = $config['execute']
        $execute | Should -BeOfType ([System.Collections.IDictionary]) -Because 'the report must set execute'
        $execute['error'] | Should -BeFalse -Because 'a failing chunk must fail the render, not print into the report'
    }

    It 'sets nothing beyond that execute in its _quarto.yml' {
        # The report's own `_quarto.yml` is a Quarto configuration like any other, so a
        # `format: <fmt>: execute:` there, a bare `error`, or a bare top-level `error`
        # would re-enable the swallowed halt. Only the top-level `execute` the test above
        # fixes to false is sanctioned.
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        @(Find-ExecuteSettingBeyondOwnTopLevel $config) |
            Should -BeNullOrEmpty -Because 'the master file''s own top-level execute: error: false is the only execute setting Quarto may read from it'
    }

    It 'sets no chunk error through knitr.opts_chunk in its _quarto.yml' {
        $config = Get-Content -Raw -LiteralPath (Join-Path $reportDir '_quarto.yml') | ConvertFrom-Yaml
        @(Find-ChunkErrorKnitrSetting $config) | Should -BeNullOrEmpty -Because 'Quarto merges that map over the options built from execute, so it would swallow the halt again'
    }

    It 'has no profile or local configuration that sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -File |
                Where-Object Name -Match '^_quarto-.+\.ya?ml$|^_quarto\.ya?ml\.local$') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                Find-ExecuteSetting $config | ForEach-Object { "$($file.Name): $_" }
                Find-ChunkErrorKnitrSetting $config | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no directory metadata that sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '_metadata.yml', '_metadata.yaml') {
            $config = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml
            if ($config -is [System.Collections.IDictionary]) {
                $name = [System.IO.Path]::GetRelativePath($reportDir, $file.FullName)
                Find-ExecuteSetting $config | ForEach-Object { "${name}: $_" }
                Find-ChunkErrorKnitrSetting $config | ForEach-Object { "${name}: $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no document whose YAML sets execute' {
        $overrides = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd') {
            $yaml = Get-DocumentYaml $file.FullName
            $config = if ($yaml) { ConvertFrom-Yaml $yaml }
            if ($config -is [System.Collections.IDictionary]) {
                Find-ExecuteSetting $config | ForEach-Object { "$($file.Name): $_" }
                Find-ChunkErrorKnitrSetting $config | ForEach-Object { "$($file.Name): $_" }
            }
        }
        $overrides | Should -BeNullOrEmpty
    }

    It 'has no chunk that opts out with error: true' {
        $chunks = foreach ($file in Get-ChildItem -LiteralPath $reportDir -Recurse -Include '*.qmd', '*.Rmd') {
            $lines = Find-ChunkErrorOptOut $file.FullName
            if ($lines) { "$($file.Name): line $($lines -join ', ')" }
        }
        $chunks | Should -BeNullOrEmpty
    }

    It 'has no chunk that sets error through opts_chunk$set' {
        # Quarto writes execute: error: false once, into the session's default chunk
        # options, and knitr merges each chunk over whatever that store holds when the
        # chunk runs — so a setting made in one chunk carries to every chunk after it.
        $setsFile = Join-Path $TestDrive 'chunk-error-sets.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $reportDir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the report must be readable by the parser'
        $settings = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' })
        $shown = ($settings | ForEach-Object { "$($_.file):$($_.line) = $($_.value)" }) -join '; '
        $settings | Should -BeNullOrEmpty -Because ('a setting of error that is not false lets a later failing chunk be typeset; found ' + $shown)
    }
}

Describe 'Each report is its own Quarto project' {
    It 'holds its own _quarto.yml, so no layer above it is read' -ForEach $reports {
        # resolveProjectConfig walks up from a document and stops at the first directory
        # holding a _quarto.yml (quarto-cli 1.11.9 project-context.ts:616), and merges
        # directory metadata only from that file down (project-shared.ts:320-321), so a report
        # whose own directory holds the file is governed by nothing above it. Holding that file
        # is what makes the per-report layers the gate reads the only ones Quarto sees; were it
        # absent, a parent's _quarto.yml and any execute in it would govern the report.
        $reportDir = Join-Path $reportsDir $_
        $own = @(Get-ChildItem -LiteralPath $reportDir -File |
            Where-Object Name -Match '^_quarto\.ya?ml$')
        $own | Should -Not -BeNullOrEmpty -Because 'Quarto stops its upward walk at the report''s own project file, so a report without one would be governed by a parent layer'
    }
}

Describe 'The detectors find what they forbid' {
    BeforeAll {
        $scratch = Join-Path ([System.IO.Path]::GetTempPath()) 'neoipc-execution-settings-fixtures'
        New-Item -ItemType Directory -Force -Path $scratch | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $scratch 'top-level.yml'), "execute:`n  error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'bare-error.yml'), "error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format.yml'), "format:`n  pdf:`n    execute:`n      error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'under-format-bare-error.yml'), "format:`n  pdf:`n    error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'variables.yml'), "format:`n  html:`n    variables:`n      execute:`n        error: true`n")
        # A master _quarto.yml that carries its sanctioned top-level execute: false and,
        # beyond it, a format that swallows the halt; and one that carries only the sanction.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'master-format.yml'), "execute:`n  error: false`nformat:`n  pdf:`n    execute:`n      error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'master-clean.yml'), "execute:`n  error: false`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'document.qmd'), "---`nexecute:`n  error: true`n---`n`nText.`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opt-outs.qmd'),
            ('```{r Show}' + "`n" + '#| error: TRUE' + "`n" + '1 + 1' + "`n" + '```' + "`n"))
        [System.IO.File]::WriteAllText((Join-Path $scratch 'header-opt-out.qmd'),
            ('```{r Show, error=TRUE}' + "`n" + '1 + 1' + "`n" + '```' + "`n"))
        # Every spelling a chunk's opt-out takes, and the values that mean the halt stays.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opt-out-forms.qmd'), (@(
            '```{r One}'
            '#| error: true # a comment after the value'
            '1 + 1'
            '```'
            ''
            '```{r Two}'
            '#| error: !expr is_production'
            '1 + 1'
            '```'
            ''
            '```{r Three, error=T}'
            '1 + 1'
            '```'
            ''
            '```{r Four, error=FALSE}'
            '1 + 1'
            '```'
            ''
            '```{r Five-false}'
            '#| error: false # the halt stays'
            '1 + 1'
            '```'
            ''
            '```{r Five-zero}'
            '#| error: 0'
            '1 + 1'
            '```'
            ''
            '```{r Six}'
            '#| error: on'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        # `error:` with no value stops knitr 1.51 ("invalid 'x' type in 'x && y'") and is not a
        # boolean to Quarto's schema, so it stands in its own document, not the forms document.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'empty-error.qmd'), (@(
            '```{r Empty}'
            '#| error:'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-top-level.yml'),
            "execute:`n  error: false`nknitr:`n  opts_chunk:`n    error: true`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-under-format.yml'),
            "format:`n  pdf:`n    knitr:`n      opts_chunk:`n        error: on`n")
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-false.yml'),
            "knitr:`n  opts_chunk:`n    error: false`n")
        # The dotted spelling is one key to Quarto, and a render with it halts as if the
        # line were absent, so the detector must not report it.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'knitr-dotted.yml'),
            "knitr.opts_chunk:`n  error: true`n")
        # A number is no truth value to the renderer: eng_r hands it to evaluate as
        # stop_on_error, whose measured scale is 0 continue, 1 stop-without-signalling, 2
        # halt. So a numeric error keeps the halt only at 2; 0 and 1 let an error through.
        [System.IO.File]::WriteAllText((Join-Path $scratch 'numeric-opt-outs.qmd'), (@(
            '```{r Zero}'
            '#| error: 0'
            '1 + 1'
            '```'
            ''
            '```{r One}'
            '#| error: 1'
            '1 + 1'
            '```'
            ''
            '```{r Two}'
            '#| error: 2'
            '1 + 1'
            '```'
            ''
        ) -join "`n"))
        $script:scratch = $scratch
    }

    AfterAll {
        if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
    }

    It 'reads execute at the top level of a configuration' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'top-level.yml'))) |
            Should -Be 'execute'
    }

    It 'reads an error set through knitr.opts_chunk at the top level' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-top-level.yml')))) |
            Should -Be 'knitr.opts_chunk'
    }

    It 'reads an error set through knitr.opts_chunk under a format' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-under-format.yml')))) |
            Should -Be 'format.pdf.knitr.opts_chunk'
    }

    It 'leaves a knitr.opts_chunk error that is false alone' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-false.yml')))) |
            Should -BeNullOrEmpty
    }

    It 'leaves the dotted knitr.opts_chunk spelling alone, which Quarto does not read' {
        @(Find-ChunkErrorKnitrSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'knitr-dotted.yml')))) |
            Should -BeNullOrEmpty
    }

    It 'reads every way a chunk sets error through opts_chunk$set' {
        [System.IO.File]::WriteAllText((Join-Path $scratch 'opts-set-forms.qmd'), (@(
            '```{r One}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
            '```{r Two}'
            '  opts_chunk$set('
            '    error = FALSE'
            '  )'
            '```'
            ''
            '```{r Three}'
            '# knitr::opts_chunk$set(error = 1)'
            's <- "opts_chunk$set(error = 2)"'
            'knitr:::opts_chunk$set(error = is_production)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'sets.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $scratch $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixtures'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # The value only the render can answer is read as discarding the halt; the FALSE
        # written across lines keeps it, and neither the comment nor the string is a call.
        $discarded | Should -Be @('opts-set-forms.qmd:2', 'opts-set-forms.qmd:14')
    }

    It 'reads a chunk that sets error to a name, never R''s false, as discarding the halt' {
        # `f <- TRUE; opts_chunk$set(error = f)` gives the render a logical TRUE, which
        # discards the halt. The lower-cased reading mistook the name `f` for R's false
        # `F` and let it keep the halt; a name is not R's false, and the reader reads it
        # as discarding the halt, the safe direction. The reader never evaluates the
        # binding — it flags any unresolved name, whatever it is bound to — so the binding
        # stands here for what the render would see, not because the reader resolves it.
        $dir = Join-Path $TestDrive 'alias-true-error'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'alias-true.qmd'), (@(
            '```{r Alias-true}'
            'f <- TRUE'
            'knitr::opts_chunk$set(error = f)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-true.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixture'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be 'alias-true.qmd:3'
    }

    It 'reads a bare error key that Quarto lifts into the execute settings' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'bare-error.yml'))) |
            Should -Be 'error'
    }

    It 'reads execute under a format' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'under-format.yml'))) |
            Should -Be 'format.pdf.execute'
    }

    It 'reads a bare error under a format, which Quarto lifts the same way' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'under-format-bare-error.yml'))) |
            Should -Be 'format.pdf.error'
    }

    It 'reads execute under a format''s variables' {
        Find-ExecuteSetting (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'variables.yml'))) |
            Should -Be 'format.html.variables.execute'
    }

    It 'reads a format that swallows the halt beyond a master file''s own top-level execute' {
        @(Find-ExecuteSettingBeyondOwnTopLevel (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'master-format.yml')))) |
            Should -Be 'format.pdf.execute'
    }

    It 'leaves a master file that carries only its sanctioned top-level execute alone' {
        @(Find-ExecuteSettingBeyondOwnTopLevel (ConvertFrom-Yaml (Get-Content -Raw (Join-Path $scratch 'master-clean.yml')))) |
            Should -BeNullOrEmpty
    }

    It 'reads execute from a document''s own YAML' {
        $config = ConvertFrom-Yaml (Get-DocumentYaml (Join-Path $scratch 'document.qmd'))
        $config.Contains('execute') | Should -BeTrue
    }

    It 'finds a chunk that opts out on its own comment line' {
        Find-ChunkErrorOptOut (Join-Path $scratch 'opt-outs.qmd') | Should -Be 2
    }

    It 'finds a chunk that opts out in its header' {
        Find-ChunkErrorOptOut (Join-Path $scratch 'header-opt-out.qmd') | Should -Be 1
    }

    It 'reads every spelling of the opt-out and none of the values that keep the halt' {
        # 2 `true`, 7 the `!expr`, 11 `T`, 25 the numeric 0, 30 `on` discard the halt; the
        # `false` on 20 and the header `FALSE` on 15 keep it. Each value stands in its own chunk,
        # since knitr refuses a repeated block option key. 0 and `on` reach knitr as a halt value
        # only with Quarto's YAML validation off (the schema wants a boolean); the reader still
        # reads what stands in the file.
        Find-ChunkErrorOptOut (Join-Path $scratch 'opt-out-forms.qmd') | Should -Be @(2, 7, 11, 25, 30)
    }

    It 'reads an empty chunk error as keeping the halt' {
        # `error:` with no value is no opt-out; its own document because both renderers refuse it.
        @(Find-ChunkErrorOptOut (Join-Path $scratch 'empty-error.qmd')) | Should -BeNullOrEmpty
    }

    It 'flags a chunk whose numeric error lets the render pass an error' {
        # 0 and 1 reach evaluate as a stop_on_error that does not halt; only 2 halts, so 0
        # and 1 are opt-outs and 2 is not.
        Find-ChunkErrorOptOut (Join-Path $scratch 'numeric-opt-outs.qmd') | Should -Be @(2, 7)
    }

    It 'reads numeric, list, and alias forms of opts_chunk$set(error = ...)' {
        # Its own directory, so the collector over it reads only these chunks.
        $dir = Join-Path $TestDrive 'opts-set-numeric-alias'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'opts-set-numeric-alias.qmd'), (@(
            '```{r Set-zero}'
            'knitr::opts_chunk$set(error = 0)'
            '```'
            ''
            '```{r Set-two}'
            'knitr::opts_chunk$set(error = 2)'
            '```'
            ''
            '```{r Set-list}'
            'opts_chunk$set(list(error = TRUE))'
            '```'
            ''
            '```{r Set-alias}'
            'oc <- knitr::opts_chunk'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'numeric-alias.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixtures'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $discarded = @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        # A numeric 0, the unnamed list, and the alias all discard the halt; only the
        # numeric 2 keeps it.
        $discarded | Should -Be @('opts-set-numeric-alias.qmd:2', 'opts-set-numeric-alias.qmd:10',
            'opts-set-numeric-alias.qmd:15')
        @($rows | Where-Object { $_.line -eq '6' -and $_.keeps_halt -eq 'TRUE' }) |
            Should -Not -BeNullOrEmpty -Because 'a numeric error of 2 is evaluate halt-on-first-error'
    }

    It 'reads a name-held list, a super-assign alias, and a resolvable name set' {
        # knitr unwraps any single unnamed argument that evaluates to a list, a `<<-` reaches
        # the same option store as `<-`, and a bare name the render resolves may set error to
        # anything — all three discard the halt and must be flagged.
        $dir = Join-Path $TestDrive 'opts-set-name-alias-name'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'forms.qmd'), (@(
            '```{r Name-held-list}'
            'o <- list(error = TRUE)'
            'opts_chunk$set(o)'
            '```'
            ''
            '```{r Super-alias}'
            'oc <<- knitr::opts_chunk'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r Resolvable-name}'
            'no <- TRUE'
            'opts_chunk$set(error = no)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'name-alias-name.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the fixtures'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $discarded = @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('forms.qmd:3', 'forms.qmd:8', 'forms.qmd:13')
    }

    It 'reads a chunk that subsets with an omitted argument' {
        # `df[, 2]` holds R's empty symbol mid-call; the reader steps over it and still reports
        # the error set in the same chunk, rather than stopping on the subsetting form.
        $dir = Join-Path $TestDrive 'opts-set-omitted-arg'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'subsets.qmd'), (@(
            '```{r Subset}'
            'd <- df[, 2]'
            'knitr::opts_chunk$set(error = TRUE)'
            'e <- df[]'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'omitted-arg.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'a subsetting call with an omitted argument must not stop the reader'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        $discarded = @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' } |
            ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('subsets.qmd:3')
    }

    It 'carries an alias bound in an included setup file to a later included file' {
        # Quarto splices each include's chunks where its shortcode stands and runs the whole
        # document in one session, so `oc`, bound in the setup file included first, reaches a set
        # in the file included later; chunk-local reading cannot see that carry.
        $dir = Join-Path $TestDrive 'alias-carries-includes'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            'title: t'
            '---'
            '{{< include _content.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_content.qmd'), (@(
            '{{< include _setup.qmd >}}'
            ''
            'prose'
            ''
            '{{< include _tables.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_setup.qmd'), (@(
            '```{r bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_tables.qmd'), (@(
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-carries.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_tables.qmd:2')
    }

    It 'carries an alias through one document only, never across two documents' {
        # A project renders each document in its own session, so an alias bound in one
        # document's include tree must not reach a set in another's, where the name is unknown:
        # a session-wide carry would flag what no render can actually reach.
        $dir = Join-Path $TestDrive 'alias-scoped-per-document'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'DocA.qmd'), (@(
            '---'
            'title: a'
            '---'
            '{{< include _setupA.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_setupA.qmd'), (@(
            '```{r bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'DocB.qmd'), (@(
            '---'
            'title: b'
            '---'
            '{{< include _contentB.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_contentB.qmd'), (@(
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r control}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-scoped.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over both documents'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # only the control set is reported: DocB never binds oc, so its set is no opts_chunk set
        $discarded | Should -Be @('_contentB.qmd:6')
    }

    It 'resolves a nested include against the rendered document''s directory, not the file holding it' {
        # resolvePath binds every include to the rendered document's directory, so the alias in
        # _shared.qmd — reached from sub/_outer.qmd by a path relative to the document, not to
        # the file holding the shortcode — carries to _tail.qmd. A reader that resolved each
        # include against its own file would look for sub/_shared.qmd and miss the binding.
        $dir = Join-Path $TestDrive 'include-entry-dir'
        New-Item -ItemType Directory -Force -Path (Join-Path $dir 'sub') | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            'title: a'
            '---'
            '{{< include sub/_outer.qmd >}}'
            '{{< include _tail.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'sub/_outer.qmd'), (@(
            '{{< include _shared.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_shared.qmd'), (@(
            '```{r bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_tail.qmd'), (@(
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'entry-dir.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_tail.qmd:2')
    }

    It 'follows an include of a file whatever its extension' {
        # standaloneInclude reads whatever file the path names; only following .qmd would miss
        # an opts_chunk$set written in a chunk inside an included .md.
        $dir = Join-Path $TestDrive 'include-any-extension'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< include _setup.md >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_setup.md'), (@(
            '```{r s}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'any-ext.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_setup.md:2')
    }

    It 'follows a quoted include target with a space in its name' {
        # the shortcode parser strips a quoted parameter's quotes, so `"a b.qmd"` names the
        # file `a b.qmd`; a reader that took the token to the first space would capture `"a`.
        $dir = Join-Path $TestDrive 'include-quoted-name'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< include "_my setup.qmd" >}}'
            '{{< include _usec.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_my setup.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_usec.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'quoted.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_usec.qmd:2')
    }

    It 'follows an include whose name is capitalized inside an included file' {
        # an included file's lines match the name case-insensitively, so `{{< INCLUDE ... >}}`
        # splices _bind.qmd, whose alias then carries to the file included after it.
        $dir = Join-Path $TestDrive 'include-capitalized-name'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< include _inc.qmd >}}'
            '{{< include _used.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_inc.qmd'), (@(
            '{{< INCLUDE _bind.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_used.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'capitalized.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the include tree'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_used.qmd:2')
    }

    It 'reads the document''s own capitalized include as no include' {
        # the handler dispatches by the exact name, so a capitalized name on the document's own
        # lines is left literal; the alias in _bind.qmd therefore never reaches the set below it.
        $dir = Join-Path $TestDrive 'include-root-capitalized'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{< Include _bind.qmd >}}'
            ''
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r control}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'root-capitalized.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # only the control: a capitalized include is literal on the document itself, so oc is unknown there
        $discarded | Should -Be @('Doc.qmd:10')
    }

    It 'splices only a standalone include shortcode, not a joined or trailing one' {
        # Quarto's block test wants a single space after `{{<` and nothing after `>}}`; an
        # include written inline or with trailing text is no standalone include and must not be
        # spliced, or it would carry an alias Quarto never bound.
        $dir = Join-Path $TestDrive 'include-inline-not-spliced'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '---'
            '---'
            '{{<include _e1.qmd >}}'
            '{{< include _e2.qmd >}} and more text'
            ''
            '```{r use}'
            'oc$set(error = TRUE)'
            '```'
            ''
            '```{r control}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_e1.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_e2.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'inline.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        # only the control: no standalone include splices _e1 or _e2, so oc stays unknown in `use`
        $discarded | Should -Be @('Doc.qmd:11')
    }

    It 'reads do.call and rlang::exec forms of opts_chunk$set' {
        # the option table's $set reaches the store whether called directly, handed to do.call,
        # or handed to rlang::exec; a list that names no `error` sets nothing.
        $dir = Join-Path $TestDrive 'do-call-exec-set'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r a}'
            'do.call(knitr::opts_chunk$set, list(error = TRUE))'
            '```'
            ''
            '```{r b}'
            'rlang::exec(opts_chunk$set, error = TRUE)'
            '```'
            ''
            '```{r c}'
            'oc <- knitr::opts_chunk'
            'do.call(oc$set, list(error = TRUE))'
            '```'
            ''
            '```{r d}'
            'do.call(knitr::opts_chunk$set, list(dpi = 300))'
            '```'
            ''
            '```{r e}'
            'rlang::exec(knitr::opts_chunk$set, list(error = TRUE))'
            '```'
            ''
            '```{r f}'
            'do.call(args = list(error = TRUE), what = opts_chunk$set)'
            '```'
            ''
            '```{r g}'
            'do.call(knitr::opts_chunk$set, args = list(error = TRUE))'
            '```'
            ''
            '```{r h}'
            'do.call(what = opts_chunk$set, list(error = TRUE))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'do-call-exec.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the chunks'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('Doc.qmd:2', 'Doc.qmd:6', 'Doc.qmd:11', 'Doc.qmd:19',
            'Doc.qmd:23', 'Doc.qmd:27', 'Doc.qmd:31')
    }

    It 'reads an rlang splice of an argument list into opts_chunk$set' {
        # `!!!list(...)` splices the arguments into the call, so the `error` it names sets the
        # store as surely as a named argument written out.
        $dir = Join-Path $TestDrive 'exec-splice-set'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Splice-true}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(error = TRUE))'
            '```'
            ''
            '```{r Splice-false}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(error = FALSE))'
            '```'
            ''
            '```{r Splice-dpi}'
            'rlang::exec(knitr::opts_chunk$set, !!!list(dpi = 300))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'exec-splice.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the chunk'
        # Only the spliced TRUE discards the halt. The spliced FALSE and the spliced list
        # that names no `error` are decided solely by unwrapping the `!!!`: a reader that left
        # them opaque would read each as the store's value and report a third discarded line.
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('Doc.qmd:2')
    }

    It 'splices no include inside a cell whose fence declares shortcodes = false' {
        # Quarto skips the include scan for a cell whose whole verbatim carries the marker
        # `shortcodes = false`, matched case-sensitively and at any position in the cell. The
        # opening cell `{shortcodes=false}` carries it and is skipped; the `{r, shortcodes = FALSE}`
        # cell is not, because `FALSE` is not `false`. _skip.qmd, in the skipped cell, is read
        # standalone, where `oc` binds nowhere and its set is no opts_chunk set, so nothing is
        # reported for it; a reader that spliced it would report it through the document's own
        # alias. _splice.qmd, in the unmarked cell, is expanded and reported. The document's own
        # set controls that the reader ran.
        $dir = Join-Path $TestDrive 'shortcodes-false-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r setup}'
            'oc <- knitr::opts_chunk'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
            '```{shortcodes=false}'
            '{{< include _skip.qmd >}}'
            '```'
            ''
            '```{r, shortcodes = FALSE}'
            '{{< include _splice.qmd >}}'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_skip.qmd'), (@(
            '```{r s}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_splice.qmd'), (@(
            '```{r s}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'shortcodes-false.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" } | Sort-Object)
        $discarded | Should -Be @('_splice.qmd:2', 'Doc.qmd:3')
    }

    It 'splices an include standing inside an ordinary code cell' {
        # Quarto expands the shortcode before the engine runs, so the cell's remaining code
        # still parses; a reader that kept the raw shortcode line would fail to parse the chunk,
        # and a render erroring on it is no excuse for the gate dying.
        $dir = Join-Path $TestDrive 'include-in-code-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r a}'
            'x <- 1'
            '{{< include _tail.qmd >}}'
            'y <- 2'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_tail.qmd'), (@(
            '```{r s}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'in-cell.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'a shortcode line inside a chunk must not stop the reader'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_tail.qmd:2')
    }

    It 'skips every include in a cell whose text holds the shortcodes-false marker' {
        # Quarto searches the cell's whole text for the marker (base.ts:356-361), so the
        # ` ```{shortcodes=false} ` line standing inside this ` ```markdown ` cell makes Quarto
        # skip the cell for the include scan, and the include inside it is never expanded. With
        # `_bind.qmd` unexpanded, `oc` is no known alias, so `_use.qmd`'s `oc$set(error = TRUE)`
        # is no chunk-error setting — nothing is reported.
        $dir = Join-Path $TestDrive 'marker-in-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '````markdown'
            '```{shortcodes=false}'
            '{{< include _bind.qmd >}}'
            '```'
            '````'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'marker-in-cell.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'the whole markdown cell is skipped, so _bind.qmd never expands and _use.qmd''s oc is no opts_chunk alias'
    }

    It 'splices an include in an ordinary markdown cell that holds no such marker' {
        # The same document without the marker: a plain ` ```markdown ` block is not a cell of its
        # own — it toggles the code state inside the surrounding markdown cell — so that cell keeps
        # its include, `oc` is bound, and `_use.qmd`'s `oc$set(error = TRUE)` is the opt-out that
        # must be reported.
        $dir = Join-Path $TestDrive 'ordinary-markdown-cell'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '````markdown'
            'some prose text'
            '{{< include _bind.qmd >}}'
            '````'
            ''
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'ordinary-markdown.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $discarded = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" })
        $discarded | Should -Be @('_use.qmd:2')
    }

    It 'keeps a fence open to its own run length, leaving the marker and include in one cell' {
        # Quarto closes a fence only on a bare fence of its OWN run length (break-quarto-md.ts),
        # so the four-backtick line below does not close the three-backtick region it stands in.
        # The marker line, that 4-backtick line, and the ` ```markdown ` include all stay inside
        # one markdown cell, which the marker then skips whole: `_bind.qmd` never splices, `oc`
        # binds nowhere, and `_use.qmd`'s `oc$set(error = TRUE)` is no reported setting. A reader
        # that closed on a longer fence would split the cell here, expand `_bind.qmd`, and report
        # `_use.qmd:2`.
        $dir = Join-Path $TestDrive 'run-length-close'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```'
            '```{shortcodes=false}'
            '````'
            '```markdown'
            '{{< include _bind.qmd >}}'
            '```'
            '{{< include _use.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_bind.qmd'), (@(
            '```{r b}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir '_use.qmd'), (@(
            '```{r u}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'run-length-close.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile) |
            Should -BeNullOrEmpty -Because 'the equal-length close keeps the marker and the include in one markdown cell, which Quarto skips whole'
    }

    It 'flags a chunk that replaces the error output hook, at the line it stands on' {
        # The one way past the render guard is code that replaces knitr's `error` output hook
        # again. The static gate flags each removal form it can read on the hooks table or a name
        # bound to it, through the same alias and qualified forms it follows for opts_chunk; the
        # render guard is the defence for the rest. A write to another hook (`chunk`, `warning`,
        # `message`) is legitimate report code and is not flagged.
        $dir = Join-Path $TestDrive 'hook-removal-forms'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Set-true}'
            'knitr::knit_hooks$set(error = function(x, options) x)'
            '```'
            ''
            '```{r Alias-set}'
            'kh <- knitr::knit_hooks'
            'kh$set(error = "x")'
            '```'
            ''
            '```{r List-set}'
            'knitr::knit_hooks$set(list(error = "x", dpi = 300))'
            '```'
            ''
            '```{r Merge-list}'
            'knitr::knit_hooks$merge(list(error = "x"))'
            '```'
            ''
            '```{r Restore}'
            'knitr::knit_hooks$restore()'
            '```'
            ''
            '```{r Delete-error}'
            'knitr::knit_hooks$delete("error")'
            '```'
            ''
            '```{r Delete-vector}'
            'knitr::knit_hooks$delete(c("plot", "error"))'
            '```'
            ''
            '```{r Do-call-delete}'
            'do.call(knitr::knit_hooks$delete, list("error"))'
            '```'
            ''
            '```{r Exec-delete}'
            'rlang::exec(knitr::knit_hooks$delete, "error")'
            '```'
            ''
            '```{r Chunk-option}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
            '```{r Legit-chunk-hook}'
            'knitr::knit_hooks$set(chunk = function(x, options) x)'
            '```'
            ''
            '```{r Delete-other}'
            'knitr::knit_hooks$delete(c("plot", "source"))'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'hook-removal.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $hookRows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" })
        $hookRows | Should -Be @(
            'Doc.qmd:2',   # knit_hooks$set(error = ...)
            'Doc.qmd:7',   # kh$set(error = ...) through an alias
            'Doc.qmd:11',  # set(list(error = ...))
            'Doc.qmd:15',  # merge(list(error = ...))
            'Doc.qmd:19',  # restore() resets every hook, the guard among them
            'Doc.qmd:23',  # delete("error")
            'Doc.qmd:27',  # delete(c("plot", "error")) names error among a vector of keys
            'Doc.qmd:31',  # do.call(knit_hooks$delete, list("error"))
            'Doc.qmd:35'   # rlang::exec(knit_hooks$delete, "error")
        ) -Because 'each form that removes the error output hook is flagged, and a write or delete that leaves it is not'
        $chunkRows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'chunk-option' } | ForEach-Object { "$($_.file):$($_.line)" })
        $chunkRows | Should -Be @('Doc.qmd:39') -Because 'the chunk-option `error: true` is read as a chunk-option setting, not a hook removal'
    }

    It 'flags a hook removal written in a sourced helper, not only in a chunk' {
        # The setup chunks source() helper .R files, whose code runs in the render exactly as
        # chunk code does; a hook replaced there defeats the guard as surely as in a chunk. The
        # reader already reads such a file on its own, so the detector reads it too.
        $dir = Join-Path $TestDrive 'hook-in-sourced-helper'
        New-Item -ItemType Directory -Path (Join-Path $dir 'common') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Load}'
            'source("common/_helper.R")'
            '```'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' '_helper.R'), (@(
            'knitr::knit_hooks$set(error = function(x, options) x)'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'hook-in-helper.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the helper'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('common/_helper.R:1') -Because 'a hook write in a sourced helper is flagged where it stands'
    }

    It 'does not flag the guard file that installs the error hook' {
        # error-halt-guard.R installs the guard with knit_hooks$set(error = ...); it is the file
        # the gate exempts by path, the legitimate installer. Every other write is flagged. The
        # control file stands in the same `common/` directory with the same hook write, and must
        # be flagged: that proves the gate read the guard file's own directory, so its empty result
        # is the exemption at work, not a file the reader never reached.
        $dir = Join-Path $TestDrive 'guard-exempt'
        New-Item -ItemType Directory -Path (Join-Path $dir 'common') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Guard}'
            'source("common/error-halt-guard.R")'
            'register_render_halt_guard()'
            '```'
            ''
        ) -join "`n"))
        $install = @(
            'register_render_halt_guard <- function() {'
            '  knitr::knit_hooks$set(error = function(x, options) {'
            '    rlang::abort("render halt guard")'
            '  })'
            '}'
            ''
        )
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' 'error-halt-guard.R'), ($install -join "`n"))
        # Same hook write, a name the gate does not exempt: the positive control.
        [System.IO.File]::WriteAllText((Join-Path $dir 'common' '_control.R'), ($install -join "`n"))
        $setsFile = Join-Path $TestDrive 'guard-exempt.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the guard'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        ($rows | Where-Object { $_.kind -eq 'knit-hooks' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('common/_control.R:1') -Because 'the identical write at a non-exempt path is flagged, so the reader did reach this directory'
        @($rows | Where-Object { $_.file -eq 'common/error-halt-guard.R' }) |
            Should -BeNullOrEmpty -Because 'the file that installs the guard is exempt, so its own write is no finding'
    }

    It 'emits a kind column naming each finding chunk-option or knit-hooks' {
        # The two findings are different things; the column names them, and the summary counts
        # each kind. This pins the column the other hook tests read.
        $dir = Join-Path $TestDrive 'kind-column'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Hook}'
            'knitr::knit_hooks$set(error = "x")'
            '```'
            ''
            '```{r Opt}'
            'knitr::opts_chunk$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'kind-column.tsv'
        & Rscript --vanilla (Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R') $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        ($rows.kind | Sort-Object -Unique) | Should -Be @('chunk-option', 'knit-hooks')
        ($rows | Where-Object { $_.file -eq 'Doc.qmd' -and $_.line -eq '2' }).kind |
            Should -Be 'knit-hooks' -Because 'the hook write on line 2 is a knit-hooks finding'
        ($rows | Where-Object { $_.file -eq 'Doc.qmd' -and $_.line -eq '6' }).kind |
            Should -Be 'chunk-option' -Because 'the chunk-option error on line 6 is a chunk-option setting'
    }
}

# Each report's own code uses none of these six forms, so the per-report scan above never
# exercises the rule that handles it. Each test here carries one such form, and the rule goes
# red the moment it is dropped: the rule is real but was reading nothing the reports contain.
Describe 'A form no report uses still fails the reader when its rule is dropped' {
    BeforeAll {
        $reader = Join-Path $repoRoot 'scripts' 'Get-ReportChunkErrorSets.R'
    }

    It 'reads an opts_chunk alias bound with the equals sign' {
        # The alias scan admits `<-`, `<<-` and `=`; the reports bind with `<-` alone, so the
        # `=` branch is exercised nowhere but here. A binding made with `=` reaches the very
        # store the render reads, so a set through it must be reported like one through `<-`.
        $dir = Join-Path $TestDrive 'alias-equals'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Bind}'
            'ac = knitr::opts_chunk'
            '```'
            ''
            '```{r Set}'
            'ac$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'alias-equals.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:6')
    }

    It 'reads opts_chunk$set made through a bare exec' {
        # The reader matches both `rlang::exec` and a bare `exec`, which is what a file that
        # attaches rlang runs; only the qualified form appears in the existing test, so the
        # bare symbol is exercised nowhere else.
        $dir = Join-Path $TestDrive 'bare-exec'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Set}'
            'exec(knitr::opts_chunk$set, error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'bare-exec.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:2')
    }

    It 'resolves an include led by a slash against the project root, not the file holding it' {
        # A document in a subdirectory includes a partial by a root-led path. The document
        # binds an opts_chunk alias that the partial then sets through, so the partial's
        # `oc$set` is readable only once spliced after the binding — scanned on its own it
        # names an unknown alias and yields nothing. Resolving the slash against the
        # document's own directory instead of the project root finds no partial to splice, so
        # the setting is never read: only the root-led resolution surfaces it.
        $proj = Join-Path $TestDrive 'slash-include'
        $sub = Join-Path $proj 'sub'
        New-Item -ItemType Directory -Force -Path $sub | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $proj '_quarto.yml'), "title: proj`n")
        [System.IO.File]::WriteAllText((Join-Path $sub 'Doc.qmd'), (@(
            '```{r Bind}'
            'oc <- knitr::opts_chunk'
            '```'
            ''
            '{{< include /_inc.qmd >}}'
            ''
        ) -join "`n"))
        [System.IO.File]::WriteAllText((Join-Path $proj '_inc.qmd'), (@(
            '```{r Set}'
            'oc$set(error = TRUE)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'slash-include.tsv'
        & Rscript --vanilla $reader $proj $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the project'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('_inc.qmd:2')
    }

    It 'keeps the halt for a chunk that sets error to F' {
        # R's own false is the literal `FALSE` and the constant `F`; the reports set the halt
        # with `FALSE`, so the `F` constant is exercised nowhere but here. A chunk setting
        # `error = F` keeps the halt and must not be read as an opt-out.
        $dir = Join-Path $TestDrive 'false-constant'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            '```{r Set}'
            'knitr::opts_chunk$set(error = F)'
            '```'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'false-constant.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        $rows = @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile)
        @($rows | Where-Object { $_.keeps_halt -ne 'TRUE' }) |
            Should -BeNullOrEmpty -Because 'a chunk setting error to F keeps the halt, not opts out of it'
        $rows | ForEach-Object keeps_halt | Should -Be @('TRUE') -Because 'the F constant is R''s false'
    }

    It 'reads a numeric, no, off, and F error through Quarto''s knitr opts_chunk map' {
        # powershell-yaml types `no`, `off` and `F` as text and `0`/`1`/`2` as integers, which
        # the value reader reaches through their text; the per-report scan never carries a number
        # or these spellings, so both the number reading and these keeps-halt words are tested
        # only here. A number keeps the halt only at 2; no, off and F keep it.
        $cases = @(
            @{ Text = '0'; Flagged = $true }
            @{ Text = '1'; Flagged = $true }
            @{ Text = '2'; Flagged = $false }
            @{ Text = 'no'; Flagged = $false }
            @{ Text = 'off'; Flagged = $false }
            @{ Text = 'F'; Flagged = $false }
        )
        foreach ($case in $cases) {
            $config = "knitr:`n  opts_chunk:`n    error: $($case.Text)" | ConvertFrom-Yaml
            $found = @(Find-ChunkErrorKnitrSetting $config)
            if ($case.Flagged) {
                $found | Should -Be @('knitr.opts_chunk') -Because "a configuration error of $($case.Text) discards the halt"
            } else {
                $found | Should -BeNullOrEmpty -Because "a configuration error of $($case.Text) keeps the halt"
            }
        }
    }

    It 'reads a real integer error through the value reader itself' {
        # The value reader is called directly with the typed value too, not only through the YAML
        # map above, so a genuine [int] must reach its text: 2 keeps the halt, 0 and 1 discard it.
        # Without the reader's numeric text handling a raw integer would fall through as a name.
        Test-ChunkErrorValue ([int]2) | Should -BeFalse -Because 'the number 2 keeps the halt'
        Test-ChunkErrorValue ([int]0) | Should -BeTrue -Because 'the number 0 discards the halt'
        Test-ChunkErrorValue ([int]1) | Should -BeTrue -Because 'the number 1 discards the halt'
    }

    It 'keeps a code chunk open past a shorter fence, by its run length' {
        # A chunk opened with four backticks closes only on four, not on the three that sit
        # inside it; the reports open every chunk with three, so the run-length close is
        # exercised nowhere but here. The three sit inside a multi-line string, so the chunk is
        # valid R and the set on the line after them must be read. A line stands before the
        # opening fence because knitr 1.51 closes a four-backtick chunk that opens on the first
        # line at the inner three and then fails to parse; a close that matched the three would
        # end the chunk mid-string, leaving the set outside and the chunk unparseable.
        $dir = Join-Path $TestDrive 'fence-run-length'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $dir 'Doc.qmd'), (@(
            'Prose before the chunk.'
            '````{r Set}'
            'x <- "'
            '```'
            '"'
            'knitr::opts_chunk$set(error = TRUE)'
            '````'
            ''
        ) -join "`n"))
        $setsFile = Join-Path $TestDrive 'fence-run-length.tsv'
        & Rscript --vanilla $reader $dir $setsFile
        $LASTEXITCODE | Should -Be 0 -Because 'the reader must run over the document'
        @(Import-Csv -Delimiter "`t" -LiteralPath $setsFile |
            Where-Object { $_.keeps_halt -ne 'TRUE' } | ForEach-Object { "$($_.file):$($_.line)" }) |
            Should -Be @('Doc.qmd:6')
    }
}
