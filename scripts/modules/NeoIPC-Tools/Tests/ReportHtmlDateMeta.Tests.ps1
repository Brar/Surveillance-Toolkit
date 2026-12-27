#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gates the reports' HTML render-date metadata.

.DESCRIPTION
    Quarto resolves the special value `now` for its own document date but passes `date-meta` to
    Pandoc unchanged. A small render exercises the repository filter that resolves the latter to a
    UTC render instant, while a configuration check holds every HTML report using the marker in the
    filter list. The check and explicit-date test stay local where Quarto is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportHtmlDateMeta.Tests.ps1
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReportsRoot = Join-Path $script:RepoRoot 'reports'
    $script:FilterPath = Join-Path $script:ReportsRoot 'filters' 'date-meta-now.lua'
    $script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    function script:Invoke-SmallHtmlRender {
        param(
            [string]$Directory,
            [string]$Name,
            [string[]]$FrontMatter
        )

        $qmdPath = Join-Path $Directory "$Name.qmd"
        [System.IO.File]::WriteAllText(
            $qmdPath,
            (($FrontMatter -join "`n") + "`n`nTest text.`n"),
            $script:Utf8NoBom)

        $render = & quarto render $qmdPath --to html --lua-filter $script:FilterPath 2>&1 | Out-String
        $renderTail = ($render -split "`n" | Select-Object -Last 12) -join "`n"
        $LASTEXITCODE | Should -Be 0 -Because "the filter must accept a small HTML document; the last lines were:`n$renderTail"
        return [System.IO.File]::ReadAllText((Join-Path $Directory "$Name.html"))
    }

    function script:Get-QmdFrontMatter {
        param([string]$Path)

        # Pandoc accepts blank lines before its document metadata. A delimiter
        # further in the file is a thematic break, not front matter.
        $text = [System.IO.File]::ReadAllText($Path)
        if ($text -notmatch '(?s)\A\uFEFF?[ \t]*(?:\r?\n)*---\r?\n(.*?)\r?\n---(?:\r?\n|$)') {
            return @{}
        }
        $frontMatter = ConvertFrom-Yaml -ErrorAction Stop $Matches[1]
        if ($null -eq $frontMatter) { return @{} }
        return $frontMatter
    }
}

Describe 'The HTML render-date filter' {
    It 'resolves date-meta: now to a UTC render time' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only the render itself proves the metadata'
            return
        }

        $scratch = Join-Path $TestDrive 'now'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $html = Invoke-SmallHtmlRender -Directory $scratch -Name 'now' -FrontMatter @(
            '---'
            'title: "Small"'
            'date-meta: now'
            'format: html'
            'execute:'
            '  enabled: false'
            '---'
        )

        $match = [regex]::Match($html, '<meta[^>]*name="dcterms\.date"[^>]*content="([^"]+)"')
        $match.Success | Should -BeTrue -Because 'the HTML must carry the report date for an archive'
        $match.Groups[1].Value | Should -Not -BeExactly 'now'

        $stamp = [DateTimeOffset]::ParseExact(
            $match.Groups[1].Value,
            'yyyy-MM-ddTHH:mm:ssZ',
            [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::AssumeUniversal)
        ([DateTimeOffset]::UtcNow - $stamp).Duration().TotalMinutes | Should -BeLessThan 15
    }

    It 'leaves a date set by the document as it is' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'given'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $html = Invoke-SmallHtmlRender -Directory $scratch -Name 'given' -FrontMatter @(
            '---'
            'title: "Small"'
            'date-meta: 2026-03-04'
            'format: html'
            'execute:'
            '  enabled: false'
            '---'
        )

        $html | Should -Match '<meta[^>]*name="dcterms\.date"[^>]*content="2026-03-04"'
    }

    It 'adds no date where the document names none' {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'the filter is only needed when a render happens'
            return
        }

        $scratch = Join-Path $TestDrive 'none'
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $html = Invoke-SmallHtmlRender -Directory $scratch -Name 'none' -FrontMatter @(
            '---'
            'title: "Small"'
            'format: html'
            'execute:'
            '  enabled: false'
            '---'
        )

        $html | Should -Not -Match 'name="dcterms\.date"'
    }
}

Describe 'The report date-metadata configuration' {
    It 'names the filter in every HTML report that asks for the render time' {
        $configPaths = @(Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '_quarto.yml' -File -Recurse)
        $configPaths.Count | Should -BeGreaterThan 0 -Because 'the reports live under reports/'

        foreach ($configPath in $configPaths) {
            $config = ConvertFrom-Yaml -ErrorAction Stop ([System.IO.File]::ReadAllText($configPath))
            if ($null -eq $config) { continue }

            $html = $config.format.html
            $dateMeta = $config.'date-meta'
            if ($html -and "$dateMeta" -eq 'now') {
                @($config.filters) | Should -Contain '../filters/date-meta-now.lua' `
                    -Because "$($configPath.Name) produces HTML and asks for a render time"
            }

            if (-not $html) {
                "$dateMeta" | Should -Not -Be 'now' `
                    -Because "$($configPath.Name) produces no HTML, where the key could have an effect"
            }
        }
    }

    It 'recognizes front matter that begins after blank lines' {
        $qmdPath = Join-Path $TestDrive 'leading-blank.qmd'
        [System.IO.File]::WriteAllLines(
            $qmdPath,
            @('', '---', 'date-meta: now', '---', 'Body'),
            (New-Object System.Text.UTF8Encoding $false))

        $frontMatter = Get-QmdFrontMatter -Path $qmdPath
        "$($frontMatter.'date-meta')" | Should -BeExactly 'now'
    }

    It 'keeps the source qmds free of the ineffective marker' {
        $qmdPaths = @(Get-ChildItem -LiteralPath $script:ReportsRoot -Filter '*.qmd' -File -Recurse)
        $marked = foreach ($qmdPath in $qmdPaths) {
            $frontMatter = Get-QmdFrontMatter -Path $qmdPath
            if ("$($frontMatter.'date-meta')" -eq 'now') { $qmdPath.FullName }
        }
        @($marked) | Should -BeNullOrEmpty `
            -Because 'date-meta belongs to the report project that adds the filter, not to a locale wrapper'
    }
}
