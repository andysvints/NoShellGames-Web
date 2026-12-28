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

    # Validate required assessment objects.
    foreach ($section in @('assessment', 'scoring', 'coverage')) {
        $sectionValue = $assessment.$section
    
        if ($null -eq $sectionValue -or
            $sectionValue.GetType() -ne [System.Management.Automation.PSCustomObject]) {
    
            throw "Invalid assessment structure: '$section'."
        }
    }
    
    # Findings must be an array, including when no findings exist.
    if ($assessment.findings -isnot [System.Array]) {
        throw "Invalid assessment structure: 'findings'."
    }

    # Validate the displayed risk score.
    $score = $assessment.scoring.score
    
    $isNumericScore = (
        $score -is [int]     -or
        $score -is [long]    -or
        $score -is [double]  -or
        $score -is [single]  -or
        $score -is [decimal]
    )
    
    if (-not $isNumericScore -or
        -not [double]::IsFinite([double]$score) -or
        $score -lt 0 -or
        $score -gt 100) {
    
        throw "Invalid assessment field: 'scoring.score'."
    }

    $rendererPath = Join-Path `
        -Path $script:this.ModuleBase `
        -ChildPath 'Presentation/ConvertTo-AssessmentHtml.ps1'

    return & $rendererPath -Assessment $assessment
}
