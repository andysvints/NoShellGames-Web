function Invoke-ResultVisualization {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Json
    )

    try {
        $assessment = ConvertFrom-Json `
            -InputObject $Json `
            -Depth 32 `
            -NoEnumerate `
            -ErrorAction Stop
    }
    catch {
        throw 'Invalid assessment JSON.'
    }

    if ($null -eq $assessment -or
        $assessment.GetType() -ne [System.Management.Automation.PSCustomObject]) {
    
        throw 'The assessment must be a JSON object.'
    }

    if ($assessment.schemaVersion -isnot [string] -or
        $assessment.schemaVersion -cne 'nsg-assessment/0.2') {
        throw 'Unsupported assessment schema version.'
    }

    $rendererPath = Join-Path `
        -Path $script:this.ModuleBase `
        -ChildPath 'Presentation/ConvertTo-AssessmentHtml.ps1'

    return & $rendererPath -Assessment $assessment
}
