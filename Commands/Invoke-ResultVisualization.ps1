function Invoke-ResultVisualization {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Json
    )

    # Enforce maximum assessment JSON size.
    $maxJsonBytes = 2MB

    if ([System.Text.Encoding]::UTF8.GetByteCount($Json) -gt $maxJsonBytes) {
        throw 'Assessment JSON exceeds the maximum allowed size.'
    }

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

    # Enforce maximum findings collection size.
    $maxFindings = 250
    
    if ($assessment.findings.Count -gt $maxFindings) {
        throw 'Assessment exceeds the maximum allowed number of findings.'
    }

    # Validate both risk score fields.
    foreach ($section in @('scoring', 'assessment')) {
        $score = $assessment.$section.score
    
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
    
            throw "Invalid assessment field: '${section}.score'."
        }
    }
    
    # Validate score consistency.
    if ([double]$assessment.assessment.score -ne
        [double]$assessment.scoring.score) {
    
        throw "Invalid assessment field: 'assessment.score'."
    }
    
    # Validate both risk classifications.
    $allowedRisks = @('low', 'medium', 'high', 'critical', 'unknown')
    
    foreach ($section in @('assessment', 'scoring')) {
        $risk = $assessment.$section.risk
    
        if ($risk -isnot [string] -or
            $risk -notin $allowedRisks) {
    
            throw "Invalid assessment field: '${section}.risk'."
        }
    }
    
    # Validate risk classification consistency.
    if ($assessment.assessment.risk -ne $assessment.scoring.risk) {
        throw "Invalid assessment field: 'scoring.risk'."
    }

    # Validate the displayed assessment counts.
    foreach ($field in @(
        'findingCount'
        'uniqueFindingCount'
        'behaviorCount'
        'capabilityCount'
    )) {
        $count = $assessment.assessment.$field
    
        if (($count -isnot [int] -and $count -isnot [long]) -or
            $count -lt 0 -or
            $count -gt [int]::MaxValue) {
    
            throw "Invalid assessment field: 'assessment.$field'."
        }
    }

    # Validate total and unique finding count consistency.
    if ($assessment.assessment.findingCount -lt
        $assessment.assessment.uniqueFindingCount) {
    
        throw "Invalid assessment field: 'assessment.findingCount'."
    }

    # Validate analysis coverage status.
    $allowedCoverageStatuses = @('complete', 'partial', 'limited')
    $coverageStatus = $assessment.coverage.status
    
    if ($coverageStatus -isnot [string] -or
        $coverageStatus -notin $allowedCoverageStatuses) {
    
        throw "Invalid assessment field: 'coverage.status'."
    }
    
    # Validate the coverage limitation count.
    $limitationCount = $assessment.coverage.limitationCount
    
    if (($limitationCount -isnot [int] -and
         $limitationCount -isnot [long]) -or
        $limitationCount -lt 0 -or
        $limitationCount -gt [int]::MaxValue) {
    
        throw "Invalid assessment field: 'coverage.limitationCount'."
    }
    
    # Validate the limitations collection.
    if ($assessment.coverage.limitations -isnot [System.Array]) {
        throw "Invalid assessment field: 'coverage.limitations'."
    }

    # Limit the number of coverage limitations processed for visualization.
    $maximumCoverageLimitations = 250

    if ($assessment.coverage.limitations.Count -gt $maximumCoverageLimitations) {
        throw 'Assessment exceeds the maximum allowed number of coverage limitations.'
    }
    
    # Validate coverage limitation count consistency.
    if ($assessment.coverage.limitationCount -ne
        $assessment.coverage.limitations.Count) {
    
        throw "Invalid assessment field: 'coverage.limitationCount'."
    }

    # Shared length limit for descriptive assessment text.
    $maximumDescriptiveTextLength = 8192

    # Validate individual coverage limitations.
    for ($i = 0; $i -lt $assessment.coverage.limitations.Count; $i++) {

        $limitation = $assessment.coverage.limitations[$i]
        $limitationPath = "coverage.limitations[$i]"

        # Each limitation must be a JSON object.
        if ($null -eq $limitation -or
            $limitation.GetType() -ne [System.Management.Automation.PSCustomObject]) {

            throw "Invalid assessment structure: '$limitationPath'."
        }

        # Validate the limitation description.
        $description = $limitation.description

        if ($description -isnot [string] -or
            [string]::IsNullOrWhiteSpace($description)) {

            throw "Invalid assessment field: '$limitationPath.description'."
        }

        # Enforce the shared descriptive text length limit.
        if ($description.Length -gt $maximumDescriptiveTextLength) {
            throw "Assessment text field exceeds the maximum allowed length: '$limitationPath.description'."
        }
        
    }
    
    # Define identifier and evidence text length limits.
    $maximumIdentifierLength = 256
    $maximumFlowKindLength = 128
    
    # Track finding identifiers.
    $seenFindingIds = @{}

    # Track capability identities across all findings.
    $seenCapabilityIds = @{}

    # Track behavior identities across all findings.
    $seenBehaviorIds = @{}

    # Validate individual findings.
    for ($i = 0; $i -lt $assessment.findings.Count; $i++) {
        $finding = $assessment.findings[$i]
        $findingPath = "findings[$i]"
    
        # Each finding must be a JSON object.
        if ($null -eq $finding -or
            $finding.GetType() -ne [System.Management.Automation.PSCustomObject]) {
    
            throw "Invalid assessment structure: '$findingPath'."
        }
    
        # Each finding must have a usable identifier.
        if ($finding.id -isnot [string] -or
            [string]::IsNullOrWhiteSpace($finding.id)) {
    
            throw "Invalid assessment field: '$findingPath.id'."
        }

        # Enforce finding identifier length.
        if ($finding.id.Length -gt $maximumIdentifierLength) {
            throw "Assessment text field exceeds the maximum allowed length: '$findingPath.id'."
        }
        
        # Ensure finding identifiers are unique.
        if ($seenFindingIds.ContainsKey($finding.id)) {
            throw "Invalid assessment field: '$findingPath.id'."
        }
        
        $seenFindingIds[$finding.id] = $true
        
        # Validate finding descriptive fields.
        foreach ($field in @('title', 'description', 'recommendation')) {
            $value = $finding.$field
        
            if ($value -isnot [string] -or
                [string]::IsNullOrWhiteSpace($value)) {
        
                throw "Invalid assessment field: '$findingPath.$field'."
            }
        
            # Determine maximum permitted text length.
             $maximumLength = if ($field -eq 'title') {
                512
            }
            else {
                $maximumDescriptiveTextLength
            }
        
            # Enforce descriptive text length restrictions.
            if ($value.Length -gt $maximumLength) {
                throw "Assessment text field exceeds the maximum allowed length: '$findingPath.$field'."
            }
        }
        
        # Validate finding severity.
        $allowedSeverities = @('low', 'medium', 'high', 'critical', 'unknown')
        
        if ($finding.severity -isnot [string] -or
            $finding.severity -notin $allowedSeverities) {
        
            throw "Invalid assessment field: '$findingPath.severity'."
        }
        
        # Validate finding confidence.
        $allowedConfidenceLevels = @('low', 'medium', 'high', 'unknown')
        
        if ($finding.confidence -isnot [string] -or
            $finding.confidence -notin $allowedConfidenceLevels) {
        
            throw "Invalid assessment field: '$findingPath.confidence'."
        }

        # Validate the finding evidence object.
        $evidence = $finding.evidence
        $evidencePath = "$findingPath.evidence"
        
        if ($null -eq $evidence -or
            $evidence.GetType() -ne [System.Management.Automation.PSCustomObject]) {
        
            throw "Invalid assessment structure: '$evidencePath'."
        }
        
        # Validate the evidence kind.
        $allowedEvidenceKinds = @('capability', 'behavior')
        
        if ($evidence.kind -isnot [string] -or
            $evidence.kind -notin $allowedEvidenceKinds) {
        
            throw "Invalid assessment field: '$evidencePath.kind'."
        }

        # Validate standalone capability evidence.
        if ($evidence.kind -eq 'capability') {
            foreach ($field in @(
                'capabilityId'
                'capability'
                'operationId'
            )) {
                $value = $evidence.$field
        
                if ($value -isnot [string] -or
                    [string]::IsNullOrWhiteSpace($value)) {
        
                    throw "Invalid assessment field: '$evidencePath.$field'."
                }

                # Enforce evidence field length.
                if ($value.Length -gt $maximumIdentifierLength) {
                    throw "Assessment text field exceeds the maximum allowed length: '$evidencePath.$field'."
                }
            }
        } # Validate behavior evidence.
        elseif ($evidence.kind -eq 'behavior') {
            foreach ($field in @(
                'behaviorId'
                'behavior'
            )) {
                $value = $evidence.$field
        
                if ($value -isnot [string] -or
                    [string]::IsNullOrWhiteSpace($value)) {
        
                    throw "Invalid assessment field: '$evidencePath.$field'."
                }
                # Enforce behavior field length.
                if ($value.Length -gt $maximumIdentifierLength) {
                    throw "Assessment text field exceeds the maximum allowed length: '$evidencePath.$field'."
                }
            }
        
            # Validate behavior endpoints.
            foreach ($role in @('source', 'sink')) {
                $endpoint = $evidence.$role
                $endpointPath = "$evidencePath.$role"
        
                # Each endpoint must be a JSON object.
                if ($null -eq $endpoint -or
                    $endpoint.GetType() -ne [System.Management.Automation.PSCustomObject]) {
        
                    throw "Invalid assessment structure: '$endpointPath'."
                }
        
                # Validate endpoint capability and operation identifiers.
                foreach ($field in @(
                    'capabilityId'
                    'capability'
                    'operationId'
                )) {
                    $value = $endpoint.$field
        
                    if ($value -isnot [string] -or
                        [string]::IsNullOrWhiteSpace($value)) {
        
                        throw "Invalid assessment field: '$endpointPath.$field'."
                    }
                    # Enforce evidence field length.
                    if ($value.Length -gt $maximumIdentifierLength) {
                        throw "Assessment text field exceeds the maximum allowed length: '$endpointPath.$field'."
                    }
                }
            }

            # Validate the recorded evidence path.
            $path = $evidence.path
            $pathPrefix = "$evidencePath.path"
            
            if ($null -eq $path -or
                $path.GetType() -ne [System.Management.Automation.PSCustomObject]) {
            
                throw "Invalid assessment structure: '$pathPrefix'."
            }

            
            
            # Validate evidence path collections.
            foreach ($field in @('nodes', 'flowKinds')) {
                $items = $path.$field
                $collectionPath = "$pathPrefix.$field"
            
                $minimumCount = if ($field -eq 'nodes') {
                    2
                }
                else {
                    1
                }
            
                # Define maximum collection sizes.
                $maximumCount = if ($field -eq 'nodes') {
                    128
                }
                else {
                    127
                }
            
                # Validate collection type and minimum size.
                if ($items -isnot [System.Array] -or
                    $items.Count -lt $minimumCount) {
            
                    throw "Invalid assessment field: '$collectionPath'."
                }
            
                # Enforce maximum collection size.
                if ($items.Count -gt $maximumCount) {
                    throw "Assessment evidence path exceeds the maximum allowed size: '$collectionPath'."
                }

                # Determine maximum permitted element length.
                $maximumItemLength = if ($field -eq 'flowKinds') {
                    $maximumFlowKindLength
                }
                else {
                    $maximumIdentifierLength
                }
                
                # Validate individual collection elements.
                for ($j = 0; $j -lt $items.Count; $j++) {
                    $value = $items[$j]
            
                    if ($value -isnot [string] -or
                        [string]::IsNullOrWhiteSpace($value)) {
            
                        throw "Invalid assessment field: '${collectionPath}[$j]'."
                    }
                    
                    # Enforce path element length.
                    if ($value.Length -gt $maximumItemLength) {
                        throw "Assessment text field exceeds the maximum allowed length: '${collectionPath}[$j]'."
                    }
                }
            }

            # Validate evidence path connection count.
            if ($path.flowKinds.Count -ne ($path.nodes.Count - 1)) {
                throw "Invalid assessment field: '$pathPrefix.flowKinds'."
            }
            
        }
        # Collect capability references from the current finding.
        $capabilityReferences = if ($evidence.kind -eq 'capability') {
            @{
                Evidence = $evidence
                Path     = $evidencePath
            }
        }
        else {
            @{
                Evidence = $evidence.source
                Path     = "$evidencePath.source"
            }
        
            @{
                Evidence = $evidence.sink
                Path     = "$evidencePath.sink"
            }
        }
        
        # Validate capability identity consistency.
        foreach ($reference in $capabilityReferences) {
            $capability = $reference['Evidence']
            $capabilityPath = $reference['Path']
            $capabilityId = $capability.capabilityId
        
            if ($seenCapabilityIds.ContainsKey($capabilityId)) {
                $knownCapability = $seenCapabilityIds[$capabilityId]
        
                if ($knownCapability.capabilityId -cne $capability.capabilityId -or
                    $knownCapability.capability -cne $capability.capability -or
                    $knownCapability.operationId -cne $capability.operationId) {
        
                    throw "Invalid assessment field: '$capabilityPath.capabilityId'."
                }
            }
            else {
                $seenCapabilityIds[$capabilityId] = $capability
            }
        }

        # Validate behavior identity consistency.
        if ($evidence.kind -eq 'behavior') {
            $behaviorId = $evidence.behaviorId
        
            if ($seenBehaviorIds.ContainsKey($behaviorId)) {
                $knownBehavior = $seenBehaviorIds[$behaviorId]
        
                if ($knownBehavior.behaviorId -cne $evidence.behaviorId -or
                    $knownBehavior.behavior -cne $evidence.behavior -or
                    $knownBehavior.source.capabilityId -cne $evidence.source.capabilityId -or
                    $knownBehavior.sink.capabilityId -cne $evidence.sink.capabilityId) {
        
                    throw "Invalid assessment field: '$evidencePath.behaviorId'."
                }
            }
            else {
                $seenBehaviorIds[$behaviorId] = $evidence
            }
        }

        # Validate the finding source reference.
        $sourceReference = $finding.source
        $sourcePath = "$findingPath.source"
        
        if ($null -eq $sourceReference -or
            $sourceReference.GetType() -ne [System.Management.Automation.PSCustomObject]) {
        
            throw "Invalid assessment structure: '$sourcePath'."
        }
        
        # Validate source kind consistency.
        if ($sourceReference.kind -isnot [string] -or
            $sourceReference.kind -ne $evidence.kind) {
        
            throw "Invalid assessment field: '$sourcePath.kind'."
        }
        
        # Resolve the expected evidence identifier.
        $expectedSourceId = if ($evidence.kind -eq 'capability') {
            $evidence.capabilityId
        }
        else {
            $evidence.behaviorId
        }
        
        # Validate source identifier consistency.
        if ($sourceReference.id -isnot [string] -or
            [string]::IsNullOrWhiteSpace($sourceReference.id) -or
            -not [string]::Equals(
                $sourceReference.id,
                $expectedSourceId,
                [System.StringComparison]::Ordinal
            )) {
        
            throw "Invalid assessment field: '$sourcePath.id'."
        }
        
    }
    
    $rendererPath = Join-Path `
        -Path $script:this.ModuleBase `
        -ChildPath 'Presentation/ConvertTo-AssessmentHtml.ps1'

    return & $rendererPath -Assessment $assessment
}
