#Requires -Version 7.6
# The lists behind Export-NeoIPCReportListName (Public/ReportListNames.ps1), and how it writes a name.

function Get-NeoIPCReportNameList {
    # The lists whose names the reports print, each as { Name; Catalogue; Entry }: what the file of names calls it, the
    # base name of its catalogue under po, and its entries in order, from the key by which the reports look a name up to
    # the English name, which is the catalogue's key.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$ListDirectory)

    $antibiotics = Join-Path $ListDirectory 'antibiotics'
    $entry = [ordered]@{}
    foreach ($group in @(Get-NeoIPCAntibioticGroup -Path (Join-Path $antibiotics 'NeoIPC-Antibiotic-Groups.csv'))) {
        $entry[[string]$group.Code] = [string]$group.Name
    }
    foreach ($substance in @(Get-NeoIPCAntibioticSubstance -Path (Join-Path $antibiotics 'NeoIPC-Antibiotics.csv'))) {
        # The reports' tables hold substances and groups in one column, told apart by the code alone.
        if ($entry.Contains([string]$substance.Id)) { throw "The code '$($substance.Id)' names a substance and an ATC group." }
        $entry[[string]$substance.Id] = [string]$substance.Name
    }
    [pscustomobject]@{ Name = 'antibiotics'; Catalogue = 'antibiotics'; Entry = $entry }
}

function ConvertTo-NeoIPCYamlQuoted {
    # A text as a double-quoted YAML scalar, which every reader takes for a string.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if ($Text -match '[\x00-\x1F\x7F]') { throw "The text '$Text' holds a control character, which no name has." }
    '"' + $Text.Replace('\', '\\').Replace('"', '\"') + '"'
}
