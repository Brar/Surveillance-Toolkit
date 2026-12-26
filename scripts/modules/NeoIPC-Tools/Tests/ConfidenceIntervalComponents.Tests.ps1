#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Gate for the confidence-interval display value of both reports.

.DESCRIPTION
    Both report setups expand params$includeConfidenceIntervals into the
    components behind their display flags. The shared expansion is
    resolve_ci_components() in reports/common/helpers.R, and each setup's own
    block — from `ci_config <- params$includeConfidenceIntervals` to its last
    `include_*_ci <-` line — is what this gate runs: it extracts that block
    from the report source and evaluates it under R with one parameter value,
    so the gate covers the wiring of each setup as well as the shared
    expansion.

    The behaviour pinned here:
    1. Each accepted value prints exactly the flags it names. The Reference
       Report's "rate" is its pooled rate's interval: the report's only rate
       column IS the pooled rate, so "rate" sets the pooled flag and nothing
       else. The Partner Report's "rate" is its own department's rate and
        sets its rate flag; every value there prints as before the shared
        expansion arrived.
    2. A value the report does not accept stops the render with a message
       naming the part and the accepted values, instead of printing fewer
       intervals than the reader asked for without a word. An empty part —
       from an empty value, blank with spaces, or a doubled, leading, or
       trailing comma — is one such value. "all" and "none" are the whole
       setting and stand alone: beside another value they name themselves
       and stop, and spaces around a value are trimmed before it is
       compared. A setting that is not one string — no value, NA, or several
       values — is refused as a caller's mistake rather than choosing a
       display for it.
    3. The same mix is refused at the start of a build, before any data
       step: Assert-NeoIPCConfidenceIntervalsValue in the NeoIPC-Tools
       module, which both builders call and whose mixed list the builders'
       own gates below run end to end.

    The behavioural half executes under Rscript and is skipped where Rscript
    is absent; in continuous integration its presence assertion makes an
    absent R a failure, not a silence.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ConfidenceIntervalComponents.Tests.ps1
#>

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $reportsDir = Join-Path $repoRoot 'reports'
    $helpers = Join-Path $reportsDir 'common' 'helpers.R'
    $setupReference = (Join-Path $reportsDir 'Reference-Report' '_setup.qmd') -replace '\\', '/'
    $setupPartner = (Join-Path $reportsDir 'Partner-Report' '_setup.qmd') -replace '\\', '/'
    $rscript = (Get-Command Rscript -ErrorAction SilentlyContinue)?.Source

    # Runs an R snippet against a freshly sourced helpers.R and returns its
    # stdout, as in ReworkInfectionReads.Tests.ps1; each assertion is
    # independent of the others' bindings.
    function Invoke-RSnippet {
        param([string]$Body, [string[]]$Guard)
        $guardLines = if ($null -eq $Guard) { '' } else {
            ($Guard | ForEach-Object {
                'stopifnot(exists("{0}"), is.function(get("{0}")))' -f $_
            }) -join "`n"
        }
        $script = "source('$($helpers -replace '\\', '/')')`n$guardLines`n$Body"
        $file = New-TemporaryFile
        try {
            [System.IO.File]::WriteAllText($file.FullName, $script, [System.Text.UTF8Encoding]::new($false))
            (& $rscript --vanilla $file.FullName 2>&1) -join "`n"
        } finally {
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
        }
    }

    # Evaluates one setup's confidence-interval block with one parameter value
    # and prints the resulting flags, or the refusal. ValueR is the R literal
    # for the parameter — '"rate"' — or NULL, which stands for the parameter
    # the build omits. The block ends at the setup's last include_*_ci line on
    # purpose: nothing after it needs Quarto or knitr, and every flag the
    # tables read falls inside it.
    function Invoke-CiBlock {
        param([string]$Setup, [string]$ValueR)
        $body = @'
env <- new.env()
params <- list(includeConfidenceIntervals = VALUE)
env$params <- params
lines <- readLines(SETUP, warn = FALSE)
start <- grep("^ci_config <- params\\$includeConfidenceIntervals", lines)
end <- grep("^include_quartile_ci <- ", lines)
stopifnot(length(start) == 1L, length(end) == 1L, end > start)
block <- paste(lines[start:end], collapse = "\n")
outcome <- tryCatch({
  eval(parse(text = block), envir = env)
  "EVALUATED"
}, error = function(e) paste("REFUSED:", conditionMessage(e)))
for (flag in c("include_rate_ci", "include_pooled_ci", "include_quartile_ci")) {
  if (outcome == "EVALUATED" && exists(flag, envir = env, inherits = FALSE)) {
    cat(flag, "=", get(flag, envir = env, inherits = FALSE), "\n")
  }
}
cat(outcome, "\n")
'@
        $body = $body.Replace('VALUE', $ValueR).Replace('SETUP', "`'$Setup`'")
        Invoke-RSnippet -Body $body
    }
}

Describe 'The Reference Report''s interval value prints its flags' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    It 'Rscript is present because this continuous-integration gate needs it' {
        $rscript | Should -Not -BeNullOrEmpty -Because 'the gate runs the setups'' blocks under R'
    }

    Context 'the values that already printed these flags keep doing so' {
        It 'all shows the pooled interval and the quartiles''' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"all"'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
            $out | Should -Match 'EVALUATED'
        }

        It 'none shows nothing' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"none"'
            $out | Should -Match 'include_pooled_ci = FALSE'
            $out | Should -Match 'include_quartile_ci = FALSE'
            $out | Should -Match 'EVALUATED'
        }

        It 'pooled alone shows only the pooled interval' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"pooled"'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = FALSE'
            $out | Should -Match 'EVALUATED'
        }

        It 'quartiles alone shows only the quartiles''' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"quartiles"'
            $out | Should -Match 'include_pooled_ci = FALSE'
            $out | Should -Match 'include_quartile_ci = TRUE'
            $out | Should -Match 'EVALUATED'
        }

        It 'the components combined at a comma show both' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"pooled,quartiles"'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
            $out | Should -Match 'EVALUATED'
        }

        It 'spaces around a component do not hide it' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '" pooled , quartiles "'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
            $out | Should -Match 'EVALUATED'
        }

        It 'spaces around the convenience all keep it whole' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '" all "'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
            $out | Should -Match 'EVALUATED' -Because 'the value is trimmed before "all" is compared'
        }

        It 'spaces around the convenience none keep it whole' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '" none "'
            $out | Should -Match 'include_pooled_ci = FALSE'
            $out | Should -Match 'include_quartile_ci = FALSE'
            $out | Should -Match 'EVALUATED' -Because 'the value is trimmed before "none" is compared'
        }

        It 'the omitted parameter keeps the default of all' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR 'NULL'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
            $out | Should -Match 'EVALUATED'
        }
    }

    Context 'rate selects the interval of the pooled rate' {
        It 'rate shows the pooled interval, without the quartiles''' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"rate"'
            $out | Should -Match 'EVALUATED' -Because 'rate is an accepted value of the Reference Report'
            $out | Should -Match 'include_pooled_ci = TRUE' -Because 'the Reference Report''s only rate column is the pooled rate, so rate is its interval'
            $out | Should -Match 'include_quartile_ci = FALSE' -Because 'rate names the pooled interval alone, not the quartiles'''
        }

        It 'rate with the quartiles shows both' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"rate,quartiles"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
        }

        It 'rate and pooled together print one pooled interval, not two' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"rate,pooled"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = FALSE'
        }

        It 'rate named twice still prints one pooled interval' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"rate,rate"'
            $out | Should -Match 'EVALUATED' -Because 'a repeated component is not an unknown part'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = FALSE'
        }
    }

    Context 'a value the report does not accept stops the render' {
        It 'an unknown component is refused, naming itself and the accepted values' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"pooledd"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'pooledd' -Because 'the message names the part it refused'
            $out | Should -Match 'pooled' -Because 'the message lists the accepted values'
            $out | Should -Match 'quartiles' -Because 'the message lists the accepted values'
        }

        It 'an empty value is refused instead of reading as none' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '""'
            $out | Should -Match 'REFUSED'
        }

        It 'a doubled comma is refused, with its empty part named' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"pooled,,quartiles"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'empty part' -Because 'the message names the empty part as the reason'
        }

        It 'a trailing comma is refused, where strsplit would drop the empty part' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"pooled,"'
            $out | Should -Match 'REFUSED' -Because 'strsplit leaves no empty part to check, so the split itself must refuse'
            $out | Should -Match 'empty part' -Because 'the message names the empty part as the reason'
        }

        It 'a value blank with spaces is refused instead of reading as none' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"  "'
            $out | Should -Match 'REFUSED' -Because 'a blank trims to the empty value, which names no component'
        }

        It 'the convenience all mixed with a component is refused as standing alone' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"pooled,all"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'stand alone' -Because 'the message says all is the whole setting'
        }

        It 'a leading comma is refused with its empty part named' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '",rate"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'empty part' -Because 'strsplit keeps the leading empty field, and the part check must refuse it'
        }

        It 'a misspelt part is named even beside valid parts' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"rate,quartile"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'part "quartile"' -Because 'the message names the part it refused'
            $out | Should -Not -Match 'Unknown confidence-interval part "rate"' -Because 'rate is an accepted alias, and the message must not blame a part it did not refuse'
        }

        It 'the refusal lists the accepted values in full' {
            $out = Invoke-CiBlock -Setup $setupReference -ValueR '"rate,quartile"'
            $out | Should -Match 'Accepted values are "all", "none", and the components "pooled", "quartiles", "rate", combined with commas\.'
        }
    }
}

Describe 'The Partner Report''s interval value keeps printing what it printed' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    Context 'every accepted value prints as before' {
        It 'all shows the rate, pooled, and quartiles intervals' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"all"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = TRUE'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
        }

        It 'none shows nothing' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"none"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = FALSE'
            $out | Should -Match 'include_pooled_ci = FALSE'
            $out | Should -Match 'include_quartile_ci = FALSE'
        }

        It 'rate alone shows the department''s own rate interval' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"rate"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = TRUE'
            $out | Should -Match 'include_pooled_ci = FALSE'
            $out | Should -Match 'include_quartile_ci = FALSE'
        }

        It 'pooled alone shows the pooled interval' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"pooled"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = FALSE'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = FALSE'
        }

        It 'quartiles alone shows the quartiles and no rate interval' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"quartiles"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = FALSE' -Because 'quartiles names the quartiles alone; the default of rate stands only for the omitted parameter'
            $out | Should -Match 'include_pooled_ci = FALSE'
            $out | Should -Match 'include_quartile_ci = TRUE'
        }

        It 'the components combined print each of them' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"rate, pooled ,quartiles"'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = TRUE'
            $out | Should -Match 'include_pooled_ci = TRUE'
            $out | Should -Match 'include_quartile_ci = TRUE'
        }

        It 'the omitted parameter keeps the default of rate' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR 'NULL'
            $out | Should -Match 'EVALUATED'
            $out | Should -Match 'include_rate_ci = TRUE'
            $out | Should -Match 'include_pooled_ci = FALSE'
        }
    }

    Context 'a value the report does not accept stops the render' {
        It 'an unknown component is refused' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"quartile"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'part "quartile"' -Because 'the message names the refused part in quotes, not merely a word inside the accepted list'
        }

        It 'an empty value is refused instead of reading as none' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '""'
            $out | Should -Match 'REFUSED'
        }

        It 'a doubled comma is refused, with its empty part named' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"pooled,,quartiles"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'empty part' -Because 'the message names the empty part as the reason'
        }

        It 'a trailing comma is refused, where strsplit would drop the empty part' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"pooled,"'
            $out | Should -Match 'REFUSED' -Because 'strsplit leaves no empty part to check, so the split itself must refuse'
            $out | Should -Match 'empty part' -Because 'the message names the empty part as the reason'
        }

        It 'the convenience none mixed with a component is refused as standing alone' {
            $out = Invoke-CiBlock -Setup $setupPartner -ValueR '"none,rate"'
            $out | Should -Match 'REFUSED'
            $out | Should -Match 'stand alone' -Because 'the message says none is the whole setting'
        }
    }
}

Describe 'resolve_ci_components expands a value into components' -Skip:(-not $env:CI -and -not (Get-Command Rscript -ErrorAction SilentlyContinue)) {

    It 'the shared expansion exists in the common helpers' {
        $out = Invoke-RSnippet -Body 'cat("PASS\n")' -Guard @('resolve_ci_components')
        $out | Should -Contain 'PASS'
    }

    It 'all returns every accepted component' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
got <- resolve_ci_components("all", accepted = c("pooled", "quartiles"), aliases = c(rate = "pooled"))
cat("RES", identical(sort(got), c("pooled", "quartiles")), "\n")
'@
        # The marker carries the verdict: an R error text can hold the word
        # TRUE in some locales, and only the marker's line may answer.
        $out | Should -Match 'RES TRUE'
    }

    It 'none returns no component' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
got <- resolve_ci_components("none", accepted = c("pooled", "quartiles"), aliases = c(rate = "pooled"))
cat("RES", length(got) == 0L, "\n")
'@
        $out | Should -Match 'RES TRUE'
    }

    It 'an alias names the component once, even beside it' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
got <- resolve_ci_components("rate,pooled", accepted = c("pooled", "quartiles"), aliases = c(rate = "pooled"))
cat("RES", identical(got, "pooled"), "\n")
'@
        $out | Should -Match 'RES TRUE'
    }

    It 'a value with no alias expands to its trimmed components' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
got <- resolve_ci_components(" rate , quartiles ", accepted = c("rate", "pooled", "quartiles"))
cat("RES", identical(got, c("rate", "quartiles")), "\n")
'@
        $out | Should -Match 'RES TRUE'
    }

    It 'a setting that is not one string is refused' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
odd <- list(NULL, NA, NA_character_, character(0), c("rate", ""), c("rate", "quartiles"))
refused <- vapply(odd, function(value) {
  inherits(try(resolve_ci_components(value, accepted = c("rate", "pooled", "quartiles")),
              silent = TRUE), "try-error")
}, logical(1))
cat("RES", all(refused), length(refused), "\n")
'@
        # The marker carries the verdict: an R error text can hold the word
        # TRUE in some locales, and only the marker's line may answer.
        $out | Should -Match 'RES TRUE 6'
    }

    It 'a trailing comma leaves no part to check, so the split refuses it' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
refused <- inherits(try(resolve_ci_components("rate,", accepted = c("rate", "pooled", "quartiles")),
                        silent = TRUE), "try-error")
cat("RES", refused, "\n")
'@
        $out | Should -Match 'RES TRUE'
    }

    It 'the blank value is refused, where the split yields no part' {
        $out = Invoke-RSnippet -Guard @('resolve_ci_components') -Body @'
refused <- inherits(try(resolve_ci_components("   ", accepted = c("rate", "pooled", "quartiles")),
                        silent = TRUE), "try-error")
cat("RES", refused, "\n")
'@
        $out | Should -Match 'RES TRUE'
    }
}

Describe 'The builders'' shared interval-value check' {

    BeforeAll {
        Import-Module (Join-Path $repoRoot 'scripts' 'modules' 'NeoIPC-Tools') -Force -Verbose:$false
    }

    It 'a lone all passes' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('all') } | Should -Not -Throw
    }

    It 'a lone none passes' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('none') } | Should -Not -Throw
    }

    It 'components combined pass' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('rate', 'quartiles') } | Should -Not -Throw
    }

    It 'all beside a component is refused as standing alone' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('all', 'rate') } | Should -Throw '*stand alone*'
    }

    It 'none beside a component is refused as standing alone' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('rate', 'none') } | Should -Throw '*stand alone*'
    }

    It 'all named twice is refused, as the joined value is refused by the render' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('all', 'all') } | Should -Throw '*stand alone*'
    }

    It 'a case variant of all is refused beside a component' {
        { Assert-NeoIPCConfidenceIntervalsValue -Value @('ALL', 'rate') } | Should -Throw '*stand alone*'
    }

    It 'the refusal names the value and the token that stands alone' {
        $failure = $null
        try {
            Assert-NeoIPCConfidenceIntervalsValue -Value @('ALL', 'Rate')
        } catch {
            $failure = $_
        }
        $failure | Should -Not -BeNullOrEmpty
        $failure.Exception.Message | Should -Match '"all,rate"' -Because 'the refusal names the value trimmed and lower-cased'
        $failure.Exception.Message | Should -Match 'uses "all"' -Because 'the message names the token that stands alone'
    }
}
