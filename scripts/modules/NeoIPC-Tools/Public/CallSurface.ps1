#Requires -Version 7.6

<#
.SYNOPSIS
    Finds where the reports call a neoipcr function that a NAMESPACE does not export,
    reach into neoipcr with `:::`, or call an exported name without naming the package.

.DESCRIPTION
    Runs scripts/Get-ReportNeoipcrCalls.R over a directory of reports and compares every
    qualified call it finds with the exports of a NAMESPACE read as the namespace loader
    reads it. Each finding is returned as a NeoIPC.ReportCallSurfaceFinding object with its
    file, line, the called name, and why it is a finding, so a caller can show, filter, or
    assert on it. The counts of the calls, exported names, and patterns go to the host, so a
    reader sees what was read; they are diagnostics, not part of the findings.

    A bare call is checked too: the reports never attach neoipcr — their `_setup.qmd` sources
    the loader, which loads it without attaching — so a call of a named export without a
    namespace finds no function on the search path and halts at render time; the finding says
    to write `neoipcr::name()`. A bare call is flagged only for a name the NAMESPACE exports by
    name. Two names are left alone: one the reports assign for themselves, since R's scoping
    sends that call to the project's own binding, and one that is no named export — the base
    names `c` and `list` the reports call by their own right among them. A qualified call that
    reaches a name by matching an export pattern is accepted on the qualified side, not here.

    A NAMESPACE that exports by pattern admits any name that pattern matches, as the namespace
    loader's own listing does. When a check cannot run — a missing input, no Rscript on the
    path, a collector that fails, or a table the collector never wrote — the function throws,
    so the caller tells a broken check apart from a clean one by an exception rather than by a
    quiet empty result.

.PARAMETER NamespacePath
    The NAMESPACE file to check against, read from the neoipcr remote at the tag under test.

.PARAMETER ReportsPath
    The reports directory. Defaults to the reports directory of the repository.

.PARAMETER Label
    How to name the version the NAMESPACE is from in the output, for example "v0.0.0.9009".

.PARAMETER TempDirectory
    The directory the collector writes its intermediate tables into. When omitted, a fresh
    directory is made under the system temp folder and removed when the run ends; a directory
    named here is used as given and left in place for the caller to manage.

.EXAMPLE
    Get-ReportNeoipcrCallSurface -NamespacePath ../neoipcr-9009/NAMESPACE -Label v0.0.0.9009
#>
function Get-ReportNeoipcrCallSurface {
    [CmdletBinding()]
    [OutputType('NeoIPC.ReportCallSurfaceFinding')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$NamespacePath,
        [string]$ReportsPath,
        [string]$Label = 'the given NAMESPACE',
        [string]$TempDirectory
    )

    if (-not $ReportsPath) {
        $ReportsPath = Join-Path $script:NeoIPCRepoRoot 'reports'
    }
    $collector = Join-Path (Join-Path $script:NeoIPCRepoRoot 'scripts') 'Get-ReportNeoipcrCalls.R'

    foreach ($required in @($collector, $NamespacePath, $ReportsPath)) {
        if (-not (Test-Path -LiteralPath $required)) {
            throw "Not found: $required"
        }
    }

    $rscript = Get-Command Rscript -ErrorAction SilentlyContinue
    if (-not $rscript) {
        throw 'Rscript is not on the path, so the reports cannot be read.'
    }

    $createdDirectory = $null
    $workDirectory = $TempDirectory
    if (-not $workDirectory) {
        $workDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ('neoipc-call-surface-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $workDirectory | Out-Null
        $createdDirectory = $workDirectory
    }

    try {
        $callsPath = Join-Path $workDirectory 'calls.tsv'
        $exportsPath = Join-Path $workDirectory 'exports.tsv'
        $patternHitsPath = Join-Path $workDirectory 'pattern-hits.tsv'
        $symbolsPath = Join-Path $workDirectory 'symbols.tsv'

        # The collector writes its tables to files and a one-line progress summary to standard
        # output; that line is sent to Out-Null so it stays out of the value this function returns.
        # Standard error is not piped, so a failing collector's message still reaches the caller's
        # error stream, and the native exit code below is what the check reads.
        & $rscript.Source --vanilla $collector $ReportsPath $callsPath $NamespacePath $exportsPath $patternHitsPath $symbolsPath | Out-Null
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $callsPath)) {
            throw "The call collector failed with exit code $LASTEXITCODE."
        }

        # The collector writes all four tables on every run, so one that is missing means the
        # reading came apart rather than that the reports hold nothing, and the check says so
        # rather than reporting a clean surface.
        foreach ($written in @($exportsPath, $patternHitsPath, $symbolsPath)) {
            if (-not (Test-Path -LiteralPath $written)) {
                throw "The collector wrote no $([System.IO.Path]::GetFileName($written)), so the surface it read cannot be judged."
            }
        }

        $exports = @(Get-Content -LiteralPath $exportsPath | Where-Object { $_ })
        $patterns = @($exports | Where-Object { $_ -like 'pattern:*' })
        $named = @($exports | Where-Object { $_ -notlike 'pattern:*' })
        $patternHits = @(Get-Content -LiteralPath $patternHitsPath | Where-Object { $_ })

        $calls = @(Import-Csv -Delimiter "`t" -LiteralPath $callsPath)
        $symbols = @(Import-Csv -Delimiter "`t" -LiteralPath $symbolsPath)
        $assigned = @($symbols | Where-Object { $_.kind -eq 'assign' } | ForEach-Object { $_.name } | Sort-Object -Unique)
        $findings = [System.Collections.Generic.List[object]]::new()
        foreach ($call in $calls) {
            if ($call.operator -eq ':::') {
                $findings.Add([pscustomobject]@{
                    PSTypeName = 'NeoIPC.ReportCallSurfaceFinding'
                    File = $call.file; Line = $call.line; Called = "neoipcr$($call.operator)$($call.called)"
                    Reason = 'reaches into the package with `:::`'
                })
                continue
            }
            if ($named -ccontains $call.called) { continue }
            if ($patternHits -ccontains $call.called) { continue }
            $findings.Add([pscustomobject]@{
                PSTypeName = 'NeoIPC.ReportCallSurfaceFinding'
                File = $call.file; Line = $call.line; Called = "neoipcr$($call.operator)$($call.called)"
                Reason = "is not exported by $Label"
            })
        }
        # The reports load neoipcr without attaching it (reports/common/load-neoipcr.R), so a bare
        # call of one of its named exports finds no function on the search path and halts the
        # render; the check catches it when run by hand. A name the report assigns for itself is left
        # alone: the report means its own value there, and only the render can say which binding a
        # name reaches — R skips a binding that is not a function, but with neoipcr unattached such a
        # call finds no function and halts. Only a named export is flagged here (the `$named` test
        # above), so a name that is no named export — the base names `c` and `list` among them — is
        # not a bare-call finding; an export pattern governs only the qualified calls in the loop
        # above.
        $unqualified = 0
        foreach ($symbol in $symbols) {
            if ($symbol.kind -ne 'call') { continue }
            if (-not ($named -ccontains $symbol.name)) { continue }
            if ($assigned -ccontains $symbol.name) { continue }
            $unqualified++
            $findings.Add([pscustomobject]@{
                PSTypeName = 'NeoIPC.ReportCallSurfaceFinding'
                File = $symbol.file; Line = $symbol.line; Called = $symbol.name
                Reason = "is a call of an exported name that does not name the package; write neoipcr::$($symbol.name)()"
            })
        }

        Write-Host "$($calls.Count) calls into neoipcr, $($named.Count) exported names of $Label."
        if ($unqualified) {
            Write-Host "$unqualified of them call an exported name without naming the package."
        }
        if ($patterns.Count) {
            Write-Host "$($patterns.Count) export patterns are declared; a name R matches against one is accepted."
        }

        $findings
    } finally {
        if ($createdDirectory) {
            Remove-Item -LiteralPath $createdDirectory -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
