#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the locale helpers behind a report build's language choice.

.DESCRIPTION
    Split-NeoIPCLocale splits a locale or language tag at either separator, and
    Resolve-NeoIPCLocaleQmd takes a report's source for a language from the QMD files
    the report directory holds: it returns the suffixed source of the asked-for
    language, and refuses a language the report does not have, naming the languages it
    has. The fixture reports carry one file per language they have, from a constant the
    test itself decides.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportLocale.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

BeforeAll {
    $script:FixtureDir = Join-Path $TestDrive 'Locale-Report'
    New-Item -ItemType Directory -Path $FixtureDir | Out-Null
    # A fixture with two translations, neither of them French. The language set is a test
    # constant, so the refusal message is asserted against a list the test decides itself
    # and not against the same file-name split the function under test makes.
    $script:FixtureLanguages = @('de', 'it')
    foreach ($name in @('Locale-Report') + ($FixtureLanguages | ForEach-Object { "Locale-Report.$_" })) {
        Set-Content -LiteralPath (Join-Path $FixtureDir "$name.qmd") -Value "---\ntitle: fixture\n---" -Encoding utf8NoBOM
    }
    $script:HasText = @($FixtureLanguages + 'en' | Sort-Object)
}

Describe 'Split-NeoIPCLocale takes a tag apart' {
    It 'splits the bare language' {
        $parts = Split-NeoIPCLocale -Locale 'de'
        $parts.Language | Should -BeExactly 'de'
        $parts.Territory | Should -BeNullOrEmpty
        $parts.Code | Should -BeExactly 'de'
    }

    It 'splits the underscore form with the territory upper-cased, as its LC_ALL form needs it' {
        $parts = Split-NeoIPCLocale -Locale 'de_at'
        $parts.Language | Should -BeExactly 'de'
        $parts.Territory | Should -BeExactly 'AT'
    }

    It 'splits the hyphenated tag the same way' {
        $parts = Split-NeoIPCLocale -Locale 'de-AT'
        $parts.Language | Should -BeExactly 'de'
        $parts.Territory | Should -BeExactly 'AT'
    }

    It 'writes the part behind the first separator in capitals only where it is two letters' {
        $parts = Split-NeoIPCLocale -Locale 'zh_Hans_CN'
        $parts.Language | Should -BeExactly 'zh'
        $parts.Territory | Should -BeExactly 'Hans_CN'
        $parts = Split-NeoIPCLocale -Locale 'ca_ES@valencia'
        $parts.Language | Should -BeExactly 'ca'
        $parts.Territory | Should -BeExactly 'ES@valencia'
        $parts = Split-NeoIPCLocale -Locale ('de-at' + [char]10)
        $parts.Territory | Should -BeExactly ('at' + [char]10)
    }

    It 'keeps the code as it was given' {
        (Split-NeoIPCLocale -Locale 'de-AT').Code | Should -BeExactly 'de-AT'
    }
}

Describe 'Resolve-NeoIPCLocaleQmd answers from the report''s own sources' {
    It 'takes the suffixed source of a bare language' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'de' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.de.qmd')
    }

    It 'takes the source without a suffix for English' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'en' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.qmd')
    }

    It 'goes on to the source of its language for the underscore tag' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'de_AT' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.de.qmd')
    }

    It 'goes on to the source of its language for the hyphenated tag' {
        Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'de-AT' |
            Should -BeExactly (Join-Path $FixtureDir 'Locale-Report.de.qmd')
    }

    It 'refuses a language the report does not have' {
        { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'zz' } |
            Should -Throw '*has no source for language*'
    }

    It 'names the asked-for language in the refusal' {
        { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'zz' } |
            Should -Throw '*language ''zz''*'
    }

    It 'names the languages the report has, which are the ones its sources make' {
        # The expected list is the fixture's own constant, so this pins how the function
        # reads languages off the file names instead of re-running that split in the test.
        $message = $null
        try { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'zz' }
        catch { $message = $_.Exception.Message }
        $message | Should -Not -BeNullOrEmpty
        $joined = "'$(($script:HasText | Sort-Object) -join "', '")'"
        $message | Should -Match ([regex]::Escape($joined)) -Because "the refusal must name exactly the report's languages: $joined"
    }

    It 'refuses French, a language the fixture has no source for' {
        # The fixture's own files decide which language is absent here; the guard below
        # reads them before the refusal is asked for.
        $languages = Get-ChildItem -LiteralPath $FixtureDir -File -Filter 'Locale-Report.*.qmd' |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] }
        'fr' | Should -Not -BeIn @($languages)
        $languages | Should -Not -Contain 'fr'
        $message = $null
        try { Resolve-NeoIPCLocaleQmd -ReportDirPath $FixtureDir -BaseName 'Locale-Report' -Locale 'fr' }
        catch { $message = $_.Exception.Message }
        $message | Should -Not -BeNullOrEmpty -Because 'the fixture has no French source'
        $joined = "'$(($script:HasText | Sort-Object) -join "', '")'"
        $message | Should -Match ([regex]::Escape($joined)) -Because 'the refusal to French must name exactly the languages the report has'
    }
}
