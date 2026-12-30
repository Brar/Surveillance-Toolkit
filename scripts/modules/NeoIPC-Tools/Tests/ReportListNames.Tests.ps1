#Requires -Version 7.6

<#
.SYNOPSIS
    Tests the files with which the reports name the entries of NeoIPC's lists in their languages.

.DESCRIPTION
    Export-NeoIPCReportListName writes reports/common/list-names.<language>.yaml from the lists and their gettext
    catalogues. The first tests run it over small invented lists; the others over the committed ones, whose names
    the released reports print, and over the steps of Invoke-Localization.ps1 that call it.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportListNames.Tests.ps1
#>

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
    Import-Module (Join-Path $PSScriptRoot '..' 'NeoIPC-Tools.psd1') -Force
    Import-Module powershell-yaml
    function Set-TestFile {
        param([string]$Path, [string]$Text)
        [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), [System.Text.UTF8Encoding]::new($false))
    }
}

Describe 'Export-NeoIPCReportListName' {
    Context 'over invented lists' {
        BeforeEach {
            $lists = (New-Item -ItemType Directory -Path (Join-Path $TestDrive "lists-$(New-Guid)")).FullName
            $po = (New-Item -ItemType Directory -Path (Join-Path $lists 'po')).FullName
            $out = (New-Item -ItemType Directory -Path (Join-Path $lists 'out')).FullName
            $null = New-Item -ItemType Directory -Path (Join-Path $lists 'antibiotics')
            Set-TestFile (Join-Path $lists 'antibiotics' 'NeoIPC-Antibiotic-Groups.csv') @'
code,name,shortName,uid
J01DH,Carbapenems,Carbapenems,aaaaaaaaaaa
J01XX,"Other antibacterials, ""reserve""",Other,bbbbbbbbbbb
'@
            Set-TestFile (Join-Path $lists 'antibiotics' 'NeoIPC-Antibiotics.csv') @'
id,atc_code,name,atc_group,aware_category,uid
J01DH02,J01DH02,Meropenem,J01DH,Watch,ccccccccccc
J01DH51,J01DH51,Imipenem/Cilastatin,J01DH,Watch,ddddddddddd
tmp_001,,Micronomicin,J01XX,Watch,eeeeeeeeeee
'@
            Set-TestFile (Join-Path $po 'antibiotics.de.po') @'
msgid ""
msgstr "Content-Type: text/plain; charset=UTF-8\n"

msgid "Carbapenems"
msgstr "Carbapeneme"

msgid "Other antibacterials, \"reserve\""
msgstr "Andere Antibiotika, \"Reserve\" \\ y"

msgid "Meropenem"
msgstr "Meropenem"

#, fuzzy
msgid "Imipenem/Cilastatin"
msgstr "Imipenem"

msgid "Micronomicin"
msgstr ""

msgid "A description"
msgstr "Eine Beschreibung"
'@
            $written = @(Export-NeoIPCReportListName -ListDirectory $lists -PoDirectory $po -OutputDirectory $out)
            $file = Join-Path $out 'list-names.de.yaml'
        }

        It 'writes the names that the catalogue translates, by the codes of the list, and no other text of it' {
            (Get-ChildItem -LiteralPath $out).Name | Should -BeExactly 'list-names.de.yaml'
            $names = (Get-Content -Raw -LiteralPath $file | ConvertFrom-Yaml -Ordered)['antibiotics']
            @($names.Keys) | Should -BeExactly @('J01DH', 'J01XX')
            $names['J01DH'] | Should -BeExactly 'Carbapeneme'
            $names['J01XX'] | Should -BeExactly 'Andere Antibiotika, "Reserve" \ y'
        }

        It 'counts a name that is the same in the language as translated, and names those without a translation' {
            $written.Language, $written.List, $written.Names | Should -BeExactly @('de', 'antibiotics', 2)
            $written.Untranslated | Should -BeExactly @('Imipenem/Cilastatin', 'Micronomicin')
        }

        It 'writes LF and UTF-8 without a byte order mark, in the portable subset of YAML' {
            $bytes = [System.IO.File]::ReadAllBytes($file)
            $bytes | Should -Not -Contain 13
            $bytes[0] | Should -Be 0x23
            & (Get-Module NeoIPC-Tools) { param($Text) Get-NeoIPCYamlPortabilityFinding -Text $Text -StringsOnly } (Get-Content -Raw -LiteralPath $file) |
                Should -BeNullOrEmpty
        }

        It 'writes an empty mapping for a language whose catalogue translates nothing yet' {
            Set-TestFile (Join-Path $po 'antibiotics.el.po') "msgid `"Carbapenems`"`nmsgstr `"`"`n"
            $null = Export-NeoIPCReportListName -ListDirectory $lists -PoDirectory $po -OutputDirectory $out
            $names = Get-Content -Raw -LiteralPath (Join-Path $out 'list-names.el.yaml') | ConvertFrom-Yaml -Ordered
            $names.Contains('antibiotics') | Should -BeTrue
            $names['antibiotics'].Count | Should -Be 0
        }

        It 'writes nothing with -WhatIf' {
            Remove-Item -LiteralPath $file
            $preview = @(Export-NeoIPCReportListName -ListDirectory $lists -PoDirectory $po -OutputDirectory $out -WhatIf)
            $preview.Names | Should -Be 2
            Get-ChildItem -LiteralPath $out | Should -BeNullOrEmpty
        }

        It 'refuses a code that names a substance and a group' {
            Add-Content -LiteralPath (Join-Path $lists 'antibiotics' 'NeoIPC-Antibiotics.csv') -Value "`nJ01DH,J01DH,Carbapenem,J01DH,Watch,fffffffffff"
            { Export-NeoIPCReportListName -ListDirectory $lists -PoDirectory $po -OutputDirectory $out } |
                Should -Throw "*'J01DH' names a substance and an ATC group*"
        }
    }

    Context 'over the committed lists' {
        BeforeAll {
            $script:out = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'committed')).FullName
            $script:written = @(Export-NeoIPCReportListName -OutputDirectory $script:out)
            $directory = Join-Path $repoRoot 'metadata' 'common' 'antibiotics'
            $script:english = @{}
            foreach ($row in Import-Csv -LiteralPath (Join-Path $directory 'NeoIPC-Antibiotics.csv')) { $script:english[$row.id] = $row.name }
            foreach ($row in Import-Csv -LiteralPath (Join-Path $directory 'NeoIPC-Antibiotic-Groups.csv')) { $script:english[$row.code] = $row.name }
        }

        # Whether every name is translated is no property of a commit: a substance that joins the list has no
        # translation yet, and the report prints its English name.
        It 'accounts for every antibiotic and group of the list in each language, as translated, the same, or missing' {
            foreach ($language in $script:written) {
                $map = & (Get-Module NeoIPC-Tools) { param($Path) Get-NeoIPCPoTranslationMap -Path $Path } (Join-Path $repoRoot 'po' "antibiotics.$($language.Language).po")
                $names = (Get-Content -Raw -LiteralPath $language.Path | ConvertFrom-Yaml -Ordered)['antibiotics']
                $names.Count | Should -Be $language.Names -Because $language.Language
                foreach ($code in $names.Keys) {
                    $script:english.ContainsKey($code) | Should -BeTrue -Because "$($language.Language) names $code"
                    $names[$code] | Should -BeExactly $map[$script:english[$code]] -Because "$($language.Language) $code"
                }
                $translated = @($script:english.Values | Where-Object { $map.Contains($_) })
                $translated.Count | Should -Be $language.Names -Because $language.Language
            }
        }

        It 'has a file for each language in which a report comes' {
            $languages = Get-ChildItem -Path (Join-Path $repoRoot 'reports') -Directory |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter "$($_.Name).*.qmd" } |
                ForEach-Object { $_.BaseName.Split('.')[1] } | Sort-Object -Unique
            $languages | Should -Contain 'de'
            foreach ($language in $languages) {
                Test-Path -LiteralPath (Join-Path $script:out "list-names.$language.yaml") | Should -BeTrue -Because $language
            }
        }
    }

    Context 'in the localization pipeline' {
        It 'takes its step with <Arguments>' -ForEach @(
            @{ Arguments = '-Update -Config reports -NonInteractive' }
            @{ Arguments = '-Update -Config antibiotics -NonInteractive' }
            @{ Arguments = '-Render -Config reports' }
        ) {
            $said = & pwsh -NoProfile -NonInteractive -Command "& '$(Join-Path $repoRoot 'scripts' 'Invoke-Localization.ps1')' $Arguments -DryRun" *>&1
            $said | Out-String | Should -Match 'Export-NeoIPCReportListName'
        }

        It 'has git ignore the files, which are build output' {
            git -C $repoRoot check-ignore --quiet -- 'reports/common/list-names.de.yaml'
            $LASTEXITCODE | Should -Be 0
        }
    }
}
