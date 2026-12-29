#Requires -Version 7.6

<#
.SYNOPSIS
Refuse a confidence-interval value list that no report can show.

.DESCRIPTION
Both report builders take -ConfidenceIntervals as a list of accepted names,
in which "all" and "none" are the whole setting and stand alone. A list that
names either one beside another value asks for every interval and a part of
it at once; the reports' shared resolve_ci_components() refuses such a value
in the render, and the builders call this check at their start instead, so
the build stops before its first data step. The comparison trims and
lower-cases each entry; the builders bind the names case-insensitively and
join them lower-cased for the render.

.PARAMETER Value
The values one -ConfidenceIntervals argument carries.

.EXAMPLE
Assert-NeoIPCConfidenceIntervalsValue -Value @('rate', 'quartiles')

Passes: components combine freely.

.EXAMPLE
Assert-NeoIPCConfidenceIntervalsValue -Value @('all', 'rate')

Throws: "all" stands alone.
#>
function Assert-NeoIPCConfidenceIntervalsValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]
        $Value
    )

    $parts = @($Value | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLowerInvariant() })
    if ($parts.Count -le 1) {
        return
    }
    $hit = @($parts | Where-Object { $_ -in @('all', 'none') })
    if ($hit.Count -gt 0) {
        throw ('The confidence-interval value "' + ($parts -join ',') + '" uses "' + $hit[0] +
            '" beside other values; "all" and "none" stand alone. Name "all" or "none" on its own, ' +
            'or name the components without it.')
    }
}
