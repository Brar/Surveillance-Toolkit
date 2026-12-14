#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Holds the Partner Report wrapper to formatting its period bounds with the invariant culture.
.DESCRIPTION
    Build-PartnerReport.ps1 formats the nullable DateOnly period bounds it forwards to the R
    generation script and to Quarto with ToString('yyyy-MM-dd') at four sites. A DateOnly is
    formatted with the current culture's calendar: under th-TH, whose culture carries the
    Buddhist calendar, 2026-12-14 reads as 2569-12-14, and every bound then arrives in the
    report a Buddhist year off. The sites therefore pass [cultureinfo]::InvariantCulture, as
    Tracker.ps1 does.

    One pair of sites sits behind a ShouldProcess guard and the other only assembles a local
    hashtable before the render guard, so a caller-run test cannot observe either without the
    wrapper's full input graph of resolved sites, metadata and a Quarto install; the gate
    therefore reads the sites from the script's own syntax tree with PowerShell's parser and
    evaluates each site's extracted expression under th-TH with the bound parameter names
    bound to a fixed DateOnly.

    What this cannot see is a bound formatted through another variable than the two bound
    parameters, or a DateOnly formatted anywhere else in the wrapper under a format string
    other than 'yyyy-MM-dd'.
.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/PartnerReportBoundCulture.Tests.ps1
#>

BeforeAll {
    $scriptPath = Join-Path $PSScriptRoot '..' '..' '..' 'Build-PartnerReport.ps1'
    $parseErrors = $null
    $tokens = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        $scriptPath, [ref]$tokens, [ref]$parseErrors)
    $parseErrors | Should -BeNullOrEmpty
    $found = $ast.FindAll({
        param($node)
        $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
        $node.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $node.Member.Value -eq 'ToString' -and
        $node.Expression -is [System.Management.Automation.Language.VariableExpressionAst] -and
        $node.Expression.VariablePath.UserPath -like 'ReportingPeriod*' -and
        $node.Arguments.Count -ge 1 -and
        $node.Arguments[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $node.Arguments[0].Value -eq 'yyyy-MM-dd'
    }, $true)
    $boundSites = @($found | ForEach-Object { @{
        Extent = $_.Extent.Text
        Line = $_.Extent.StartLineNumber
    } })
}

Describe 'Build-PartnerReport.ps1 period bound formatting' {
    It 'holds the four sites that format the bounds' {
        $boundSites.Count | Should -Be 4
    }

    It 'writes the Gregorian year at every bound site under a Buddhist-calendar culture' {
        $original = [cultureinfo]::CurrentCulture
        try {
            [cultureinfo]::CurrentCulture = [cultureinfo]::new('th-TH')
            $ReportingPeriodFrom = [DateOnly]::new(2026, 12, 14)
            $ReportingPeriodTo = [DateOnly]::new(2026, 12, 14)
            foreach ($site in $boundSites) {
                $block = [scriptblock]::Create($site.Extent)
                & $block | Should -BeExactly '2026-12-14' `
                    -Because "the site at line $($site.Line) reads $($site.Extent)"
            }
        } finally {
            [cultureinfo]::CurrentCulture = $original
        }
    }
}
