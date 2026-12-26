#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the translation entry of the strings that a report's dates and header need.

.DESCRIPTION
    A printed date takes its order from one string of reports/common-basics.yaml and its month from
    another. po4a writes a language's file from 80 % of its strings on unless the entry in
    po/reports.po4a.cfg says otherwise, so with a month or two missing, a report would print dates
    in two languages. The entry's `--keep 100` has po4a write the file only for a language that has
    all of them; every other language prints its dates in English. An unlisted key, which po4a's YAML
    module passes over without a word, would leave its string English in a file that counts as
    complete.

    How the reports read the file is tested in reports/tests/testthat/test-string-cascade.R.
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:Entry = @(Get-Content -LiteralPath (Join-Path $repoRoot 'po' 'reports.po4a.cfg') |
            Where-Object { $_.StartsWith('[type: yaml] reports/common-basics.yaml ') })
    $script:GitIgnore = Get-Content -LiteralPath (Join-Path $repoRoot 'reports' '.gitignore')

    # The keys of every level, as po4a's YAML module has to be told them.
    $script:Keys = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $pending = [System.Collections.Generic.Stack[object]]::new()
    $pending.Push((Get-Content -LiteralPath (Join-Path $repoRoot 'reports' 'common-basics.yaml') -Raw |
                ConvertFrom-Yaml -ErrorAction Stop))
    while ($pending.Count -gt 0) {
        $node = $pending.Pop()
        foreach ($key in $node.Keys) {
            $null = $script:Keys.Add($key)
            if ($node[$key] -is [System.Collections.IDictionary]) { $pending.Push($node[$key]) }
        }
    }
}

Describe 'The strings of the reports'' dates and headers' {
    It 'reach a report in a language that has all of them, and in no other' {
        $script:Entry | Should -HaveCount 1
        $script:Entry[0] | Should -Match 'opt:"--keep 100"'
    }

    It 'are all listed in their entry, since po4a passes over a key it is not told' {
        $listed = [regex]::Match($script:Entry[0], "opt:`"-o keys='([^']*)'`"").Groups[1].Value -split ' '
        @($listed | Sort-Object -Unique) | Should -Be @($script:Keys | Sort-Object -Unique)
    }

    It 'stay out of git where po4a generates them' {
        $script:Entry[0] | Should -Match ([regex]::Escape(' $lang:reports/common-basics.$lang.yaml '))
        $script:GitIgnore | Should -Contain 'common-basics.*.yaml'
    }
}
