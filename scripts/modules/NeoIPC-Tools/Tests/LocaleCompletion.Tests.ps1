#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests that a report builder's tab-completion offers only languages it takes.

.DESCRIPTION
    Each report builder completes its locale parameter from the languages its report
    has, so a value a user reaches through completion is one the script takes: the
    language has a source, and Resolve-NeoIPCLocaleQmd answers with a file instead of
    refusing. The test extracts each script's ArgumentCompleter from the parsed file,
    invokes it as the shell does on Tab, and hands every offered value to the same
    resolver the builder's pre-flight calls.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/LocaleCompletion.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

# The locale parameter each script completes and the base name of its report. Held at
# discovery scope because -ForEach on the Describe below is bound during discovery,
# before BeforeAll runs.
$Completers = @(
    @{ Script = 'Build-ValidationReport.ps1'; Parameter = 'OutputLocale'; BaseName = 'Validation-Report' }
    @{ Script = 'Build-PatientDataReport.ps1'; Parameter = 'OutputLocale'; BaseName = 'Patient-Data-Report' }
    @{ Script = 'Build-PartnerCertificate.ps1'; Parameter = 'OutputLocale'; BaseName = 'Partner-Certificate' }
    @{ Script = 'Build-PartnerReport.ps1'; Parameter = 'OutputLocales'; BaseName = 'Partner-Report' }
    @{ Script = 'Build-ReferenceReport.ps1'; Parameter = 'OutputLocales'; BaseName = 'Reference-Report' }
)

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:ReportsDir = Join-Path $ScriptsDir '..' 'reports'

    # The completer script block as the shell runs it: read out of the parsed script
    # and invoked with an empty word to complete. The extracted block binds
    # $PSScriptRoot to the directory of the file it was parsed from, so it locates
    # the report directory the very way the running builder's completion does.
    $script:InvokeCompleter = {
        param($ScriptPath, $ParameterName)
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tokens, [ref]$errors)
        $errors.Count | Should -Be 0 -Because "the parsed script $ScriptPath must be free of syntax errors"
        $param = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParamBlockAst] }, $true) |
            ForEach-Object { $_.Parameters } |
            Where-Object { $_.Name.VariablePath.UserPath -eq $ParameterName } |
            Select-Object -First 1
        $param | Should -Not -BeNullOrEmpty -Because "$ScriptPath must declare the parameter $ParameterName"
        $attribute = $param.Attributes |
            Where-Object { $_.TypeName.Name -eq 'ArgumentCompleter' } |
            Select-Object -First 1
        $attribute | Should -Not -BeNullOrEmpty -Because "$ParameterName of $ScriptPath must carry an ArgumentCompleter"
        $completer = $attribute.FindAll({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockAst] }, $true) |
            Select-Object -First 1
        @(& $completer.GetScriptBlock() 'Test-Completer' $ParameterName '' $null @{})
    }
}

Describe 'A builder completes only languages its report has a source for' -ForEach $Completers {
    It '<Script> offers exactly the languages its report ships' {
        # The expected set comes from the report directory itself, read the way the
        # resolver reads it, and not from the offered values: an enumeration that
        # resolved nowhere would still offer the appended 'en' and pass an assertion
        # over nonemptiness alone.
        $languages = Get-ChildItem -LiteralPath (Join-Path $ReportsDir $BaseName) -File -Filter "$BaseName.*.qmd" |
            ForEach-Object { $_.BaseName.Substring("$BaseName.".Length) }
        $expected = @(@($languages) + 'en' | Sort-Object -Unique)
        $offered = @(& $InvokeCompleter (Join-Path $ScriptsDir $Script) $Parameter | Sort-Object)
        $offered | Should -BeExactly $expected -Because "the report ships $(($expected -join ', ')) and completion must list exactly those"
    }

    It '<Script> takes every value its completion offers' {
        $offered = & $InvokeCompleter (Join-Path $ScriptsDir $Script) $Parameter
        foreach ($value in $offered) {
            { Resolve-NeoIPCLocaleQmd -ReportDirPath (Join-Path $ReportsDir $BaseName) `
                -BaseName $BaseName -Locale $value } |
                Should -Not -Throw -Because "completion offered '$value', so the build must take it"
        }
    }
}
