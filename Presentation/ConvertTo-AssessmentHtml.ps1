# Render an existing NoShellGames assessment as HTML.
# Detection, scoring and assessment generation remain in the Engine.

[CmdletBinding()]
[OutputType([string])]
param(
    [Parameter(Mandatory)]
    [ValidateNotNull()]
    [object]$Assessment
)
    # Every assessment-supplied value must be encoded before insertion into HTML.
    $h = { param($value) [System.Net.WebUtility]::HtmlEncode([string]$value) }
    # Load shared semantic presentation definitions.
    $presentationCatalogPath = Join-Path  -Path $PSScriptRoot -ChildPath 'SemanticCatalog.ps1'
    
    if (-not (Test-Path -LiteralPath $presentationCatalogPath -PathType Leaf)) {
        throw 'Semantic presentation catalog was not found.'
    }
    
    . $presentationCatalogPath
    $risk = ([string]$Assessment.assessment.risk).ToLowerInvariant()
    if ($risk -notin @('low', 'medium', 'high', 'critical', 'unknown')) { $risk = 'unknown' }
    $score = & $h $Assessment.scoring.score

    # Format an optional source location as human-readable plain text.
    $formatSourceLocation = {
        param($Location)

        # Ignore missing or malformed location objects.
        if ($null -eq $Location -or
            $Location.GetType() -ne [System.Management.Automation.PSCustomObject]) {

            return ''
        }

        $line = $Location.line
        $column = $Location.column

        # Require a valid positive line number.
        if (($line -isnot [int] -and $line -isnot [long]) -or
            $line -lt 1 -or
            $line -gt [int]::MaxValue) {

            return ''
        }

        $locationText = "Line $line"

        # Include the column only when it adds useful information.
        if (($column -is [int] -or $column -is [long]) -and
            $column -gt 1 -and
            $column -le [int]::MaxValue) {

            $locationText += ", column $column"
        }

        return $locationText
    }
    
    # The public assessment includes complete findings, but only the behaviors
    # and capabilities referenced by finding evidence. Do not invent missing items.
    $behaviorItems = [System.Collections.Generic.List[object]]::new()
    $capabilityItems = [System.Collections.Generic.List[object]]::new()
    $seenBehaviors = @{}
    $seenCapabilities = @{}

        # Register a capability once and preserve all associated findings.
    $registerCapability = {
        param(
            $Capability,
            [string]$Role,
            [string]$FindingId,
            [string]$FindingTitle
        )

        $capabilityId = [string]$Capability.capabilityId

        if ([string]::IsNullOrWhiteSpace($capabilityId)) {
            return
        }

        # Create the capability only on its first occurrence.
        if (-not $seenCapabilities.ContainsKey($capabilityId)) {

            $capabilityItem = [pscustomobject]@{
                id                 = $capabilityId
                name               = [string]$Capability.capability
                role               = $Role
                operationId        = [string]$Capability.operationId
                associatedFindings = [ordered]@{}
            }

            $seenCapabilities[$capabilityId] = $capabilityItem
            $capabilityItems.Add($capabilityItem)
        }

        # Preserve each distinct finding association.
        $existingCapability = $seenCapabilities[$capabilityId]

        if (-not [string]::IsNullOrWhiteSpace($FindingId) -and
            -not $existingCapability.associatedFindings.Contains($FindingId)) {

            $existingCapability.associatedFindings[$FindingId] = $FindingTitle
        }
    }
    
    foreach ($finding in @($Assessment.findings)) {
        if ($null -eq $finding) { continue }
        $e = $finding.evidence
        if ($null -eq $e -or $e.kind -ne 'behavior') { continue }
        $relatedFindingTitle = [string]$finding.title
        if ([string]::IsNullOrWhiteSpace($relatedFindingTitle)) {
            $relatedFindingTitle = [string]$finding.finding
        }
        
        if ([string]::IsNullOrWhiteSpace($relatedFindingTitle)) {
            $relatedFindingTitle = 'View associated finding'
        }
        $behaviorId = [string]$e.behaviorId
        if ($behaviorId -and -not $seenBehaviors.ContainsKey($behaviorId)) {
            $seenBehaviors[$behaviorId] = $true
            $behaviorItems.Add([pscustomobject]@{
                id = $behaviorId
                name = [string]$e.behavior
                findingId = [string]$finding.id
                findingTitle = $relatedFindingTitle
                evidence = $e
            })
        }

       foreach ($role in @('source', 'sink')) {
            $c = $e.$role
        
            if ($null -eq $c) { continue }
        
            & $registerCapability `
                -Capability $c `
                -Role $role `
                -FindingId $finding.id `
                -FindingTitle $relatedFindingTitle
        }
    }

    # Collect standalone capability evidence not already represented
    # through behavior-based findings.
    foreach ($finding in @($Assessment.findings)) {
        if ($null -eq $finding) { continue }
    
        $e = $finding.evidence
    
        if ($null -eq $e -or $e.kind -ne 'capability') {
            continue
        }
    
        $capabilityId = [string]$e.capabilityId
    
        if ([string]::IsNullOrWhiteSpace($capabilityId)) {
            continue
        }
    
    
        $relatedFindingTitle = [string]$finding.title
    
        if ([string]::IsNullOrWhiteSpace($relatedFindingTitle)) {
            $relatedFindingTitle = [string]$finding.finding
        }
    
        if ([string]::IsNullOrWhiteSpace($relatedFindingTitle)) {
            $relatedFindingTitle = 'View associated finding'
        }
    
        & $registerCapability -Capability $e -Role 'standalone' -FindingId $finding.id -FindingTitle $relatedFindingTitle
    }

    $findingCards = [System.Collections.Generic.List[string]]::new()
    foreach ($finding in @($Assessment.findings)) {
        if ($null -eq $finding) { continue }
        $id = & $h $finding.id
        $title = & $h $finding.title
        if (-not $title) { $title = & $h $finding.finding }
        $description = & $h $finding.description
        $recommendation = & $h $finding.recommendation
        $confidence = & $h $finding.confidence
        $severity = ([string]$finding.severity).ToLowerInvariant()
        if ($severity -notin @('low','medium','high','critical','unknown')) { $severity = 'unknown' }
        $related = ''
        if ($finding.evidence -and $finding.evidence.behaviorId) {
            $behaviorRef = & $h $finding.evidence.behaviorId
        
            $relatedBehaviorDefinition = & $getBehaviorDefinition `
                ([string]$finding.evidence.behavior)
        
            $relatedBehaviorTitle = & $h $relatedBehaviorDefinition.Title
        
            $related = "<p class='nsg-meta'>Related behavior: <a href='#nsg-panel-behaviors' data-nsg-behavior-target='$behaviorRef'>$relatedBehaviorTitle</a></p>"
        }elseif ($finding.evidence -and
                $finding.evidence.kind -eq 'capability' -and
                $finding.evidence.capabilityId) {
        
            $capabilityRef = & $h $finding.evidence.capabilityId
        
            $relatedCapabilityTitle = & $h (
                & $getCapabilityLabel ([string]$finding.evidence.capability)
            )
        
            $related = "<p class='nsg-meta'>Related capability: <a href='#nsg-panel-capabilities' data-nsg-capability-target='$capabilityRef'>$relatedCapabilityTitle</a></p>"
        }

         # Prepare an optional source location for capability findings.
        $findingLocationMarkup = ''

        if ($finding.evidence.kind -eq 'capability') {

            $locationText = & $formatSourceLocation `
                -Location $finding.evidence.location

            if (-not [string]::IsNullOrWhiteSpace($locationText)) {

                $encodedLocation = & $h $locationText

                $findingLocationMarkup = "<small class=""nsg-finding-location"">$encodedLocation</small>"
            }
        }
        
        $findingCard = @"
<details class="nsg-item" data-nsg-finding-id="$id">
    <summary>
    <span>
      <strong>$title</strong>
      $findingLocationMarkup
    </span>
    <span class="finding-severity $severity">$severity</span>
  </summary>
  <div class="nsg-item-body">
    <p>$description</p>
    <p class="nsg-meta">Confidence: $confidence</p>
    $related
    <div class="finding-recommendation"><strong>Recommendation</strong><p>$recommendation</p></div>
  </div>
</details>
"@
        $findingCards.Add($findingCard)
    }
    if ($findingCards.Count -eq 0) {
        $findingCards.Add('<p class="result-muted">No security findings were reported for this assessment.</p>')
    }

    $behaviorCards = [System.Collections.Generic.List[string]]::new()
    
    foreach ($item in $behaviorItems) {
        $id = & $h $item.id
        $behaviorDefinition = & $getBehaviorDefinition ([string]$item.name)
        $name = & $h $behaviorDefinition.Title
        $description = & $h $behaviorDefinition.Description
        $e = $item.evidence
        # Resolve human-readable capability names.
        $source = & $h (
            & $getCapabilityLabel `
                ([string]$e.source.capability) `
                'Source operation'
        )
        
        $sink = & $h (
            & $getCapabilityLabel `
                ([string]$e.sink.capability) `
                'Destination operation'
        )
        $sourceId = & $h $e.source.capabilityId
        $sinkId = & $h $e.sink.capabilityId
        $sourceIcon = & $getCapabilityIcon ([string]$e.source.capability)
        $sinkIcon = & $getCapabilityIcon ([string]$e.sink.capability)
        $sourceDisplay = if ($sourceId) {
            "<a href='#nsg-panel-capabilities' data-nsg-capability-target='$sourceId'>$source</a>"
        } else {
            $source
        }
        
        $sinkDisplay = if ($sinkId) {
            "<a href='#nsg-panel-capabilities' data-nsg-capability-target='$sinkId'>$sink</a>"
        } else {
            $sink
        }
        $behaviorCard = @"
<details class="nsg-item" data-nsg-behavior-id="$id">
  <summary><span><strong>$name</strong></span></summary>
  <div class="nsg-item-body">
    <p>$description</p>
    <div class="nsg-behavior-capability">
      <strong>Source:</strong>
      $sourceIcon
      $sourceDisplay
    </div>
    <div class="nsg-behavior-capability">
      <strong>Destination:</strong>
      $sinkIcon
      $sinkDisplay
    </div>
  </div>
</details>
"@
        $behaviorCards.Add($behaviorCard)
    }
    if ($behaviorCards.Count -eq 0) {
        $behaviorCards.Add('<p class="result-muted">This response contains no individually identifiable behavior evidence.</p>')
    }

    $capabilityCards = [System.Collections.Generic.List[string]]::new()
    foreach ($item in $capabilityItems) {
        $id = & $h $item.id
        $name = & $h (& $getCapabilityLabel ([string]$item.name))
        $capabilityIcon = & $getCapabilityIcon ([string]$item.name)
        $role = & $h $(switch ([string]$item.role) {
            'source' { 'Source' }
            'sink'   { 'Destination' }
            'standalone' { 'Standalone' }
            default  { [string]$item.role }
        })
        # Prepare navigation links for all associated findings.
        $associatedFindingMarkup = ''

        if ($item.associatedFindings.Count -gt 0) {

            $associationLabel = if ($item.associatedFindings.Count -eq 1) {
                'Associated finding'
            }
            else {
                'Associated findings'
            }

            $associationLinks = [System.Collections.Generic.List[string]]::new()

            foreach ($association in $item.associatedFindings.GetEnumerator()) {

                $linked = & $h $association.Key
                $linkedTitle = & $h $association.Value

                $associationLinks.Add(
                    '<p><a href="#nsg-panel-findings" data-nsg-finding-target="{0}">{1}</a></p>' -f (
                        $linked, $linkedTitle
                    )
                )
            }

            $linksHtml = $associationLinks -join "`n"

            $associatedFindingMarkup = @"
    <p><strong>${associationLabel}:</strong></p>
    $linksHtml
"@
        }
        $capabilityCard = @"
<details class="nsg-item" data-nsg-capability-id="$id">
  <summary>
    <span class="nsg-capability-summary">
      $capabilityIcon
      <span class="nsg-capability-summary-text">
        <strong>$name</strong>
        <small>$role operation</small>
      </span>
    </span>
  </summary>
  <div class="nsg-item-body">
    <p><strong>Associated finding:</strong></p>
    $associatedFindingMarkup
    <p class="result-muted">A capability describes what the script can do; it is not automatically a security finding.</p>
  </div>
</details>
"@
        $capabilityCards.Add($capabilityCard)
    }
    if ($capabilityCards.Count -eq 0) {
        $capabilityCards.Add('<p class="result-muted">This response contains no individually identifiable capability evidence.</p>')
    }

    $findingCount = [int]$Assessment.assessment.uniqueFindingCount
    $behaviorCount = [int]$Assessment.assessment.behaviorCount
    $capabilityCount = [int]$Assessment.assessment.capabilityCount
    # Prepare findings summary presentation.
    $totalFindingCount = [int]$Assessment.assessment.findingCount

    $findingMetricLabel = 'Findings'
    $findingOccurrenceMarkup = ''
    $findingMetricTooltip = 'Security-relevant conclusions supported by evidence; findings contribute to risk scoring.'

    # Explain repeated findings when multiple occurrences exist.
    if ($totalFindingCount -gt $findingCount) {
        $findingMetricLabel = if ($findingCount -eq 1) {
            'Unique finding'
        }
        else {
            'Unique findings'
        }

        $findingOccurrenceMarkup = "<span>$totalFindingCount occurrences</span>"

        $findingMetricTooltip = 'Distinct security findings. Repeated occurrences may be excluded from risk scoring according to the Engine scoring policy.'
    }
    $missingBehaviors = [Math]::Max(0, $behaviorCount - $behaviorItems.Count)
    $missingCapabilities = [Math]::Max(0, $capabilityCount - $capabilityItems.Count)
    $behaviorNote = if ($missingBehaviors) {
        $label = if ($missingBehaviors -eq 1) { 'behavior is' } else { 'behaviors are' }
        "<p class='result-muted'>$missingBehaviors additional $label counted but not individually described in this response.</p>"
    } else { '' }
    $capabilityNote = if ($missingCapabilities) {
        $label = if ($missingCapabilities -eq 1) { 'capability is' } else { 'capabilities are' }
        "<p class='result-muted'>$missingCapabilities additional $label counted but not individually described in this response.</p>"
    } else { '' }

    $findingMarkup = $findingCards -join "`n"
    $behaviorMarkup = $behaviorCards -join "`n"
    $capabilityMarkup = $capabilityCards -join "`n"

    # Analysis coverage summary
    $coverageStatus = ([string]$Assessment.coverage.status).ToLowerInvariant()
    
    if ($coverageStatus -notin @('complete', 'partial', 'limited')) {
        $coverageStatus = 'unknown'
    }
    
    $coverageLabel = switch ($coverageStatus) {
        'complete' { 'Complete' }
        'partial'  { 'Partial' }
        'limited'  { 'Limited' }
        default    { 'Unknown' }
    }
    
    # Reuse existing CSS: green for complete, amber otherwise.
    $coverageClass = if ($coverageStatus -eq 'complete') {
        ''
    } else {
        'partial'
    }
    
    $limitationCount = $Assessment.coverage.limitationCount
    
    $limitationText = if ($null -eq $limitationCount) {
        'Limitations not reported'
    } elseif ([int]$limitationCount -eq 1) {
        '1 limitation'
    } else {
        "$([int]$limitationCount) limitations"
    }

    # Explain the implications of the reported analysis coverage.
    $coverageMessage = switch ($coverageStatus) {
        'complete' {
            'Complete coverage means complete within the supported analysis model, not proof of safety.'
        }
        'partial' {
            'Some parts of the script could not be fully analyzed. Review the reported limitations before relying on this assessment.'
        }
        'limited' {
            'Significant portions of the script may be outside the supported analysis model. Additional manual review is recommended.'
        }
        default {
            'Analysis coverage could not be determined. Additional manual review is recommended.'
        }
    }

    # Prepare expandable analysis coverage limitation details.
    $coverageDetailsMarkup = ''

    if ($coverageStatus -in @('partial', 'limited') -and
        $Assessment.coverage.limitations -is [System.Array]) {

        $limitationItems = [System.Collections.Generic.List[string]]::new()

        foreach ($limitation in $Assessment.coverage.limitations) {

            # Safely ignore malformed records in direct renderer calls.
            if ($null -eq $limitation -or
                $limitation.GetType() -ne [System.Management.Automation.PSCustomObject]) {
                continue
            }

            if ($limitation.description -isnot [string] -or
                [string]::IsNullOrWhiteSpace($limitation.description)) {
                continue
            }

            # Encode assessment-supplied descriptive text.
            $limitationDescription = & $h $limitation.description

            # Reuse the shared source location formatter.
            $limitationLocationMarkup = ''

            $locationText = & $formatSourceLocation `
                -Location $limitation.location

            if (-not [string]::IsNullOrWhiteSpace($locationText)) {

                $encodedLocation = & $h $locationText

                $limitationLocationMarkup = "<strong class=""nsg-limitation-location"">$encodedLocation</strong>"
            }

            # Prepare the individual limitation entry.
            $limitationItems.Add(@"
        <li class="nsg-limitation-item">
          $limitationLocationMarkup
          <p>$limitationDescription</p>
        </li>
"@)
        }

        # Display the expandable section only when details are available.
        if ($limitationItems.Count -gt 0) {

            $limitationsHtml = $limitationItems -join "`n"

            $coverageDetailsMarkup = @"
    <details class="nsg-coverage-details" id="nsg-coverage-limitations">
      <summary>View analysis limitations</summary>
      <ul class="nsg-limitation-list">
        $limitationsHtml
      </ul>
    </details>
"@
        }
    }
    
    # Prepare recorded evidence paths for graph visualization.
    $graphMarkup = ''
    $graphPaths = [System.Collections.Generic.List[string]]::new()
 
    
    foreach ($finding in @($Assessment.findings)) {
        if ($null -eq $finding -or
            $finding.evidence.kind -ne 'behavior') {
            continue
        }
    
        $path = $finding.evidence.path
        if ($null -eq $path -or $null -eq $path.nodes) {
            continue
        }
    
        $nodes = @(
            $path.nodes | Where-Object {
                -not [string]::IsNullOrWhiteSpace([string]$_)
            }
        )
    
        if ($nodes.Count -lt 2) { continue }
    
        $findingId = & $h $finding.id
        $findingTitle = & $h $finding.title

# Use the severity of the individual finding.
$graphSeverity = ([string]$finding.severity).ToLowerInvariant()

if ($graphSeverity -notin @(
    'low',
    'medium',
    'high',
    'critical'
)) {
    $graphSeverity = 'unknown'
}

if ([string]::IsNullOrWhiteSpace($findingTitle)) {
    $findingTitle = & $h $finding.finding
}

$findingSummary = & $h $finding.description

$sourceOp = [string]$finding.evidence.source.operationId
$sinkOp   = [string]$finding.evidence.sink.operationId

$flowKinds = @($path.flowKinds)

$segments = [System.Collections.Generic.List[string]]::new()

for ($i = 0; $i -lt $nodes.Count; $i++) {

    $rawNode = [string]$nodes[$i]
    $nodeId = & $h $rawNode

    # Determine the node's role using recorded evidence.
    $role = if ($rawNode -eq $sourceOp) {
        'source'
    }
    elseif ($rawNode -eq $sinkOp) {
        'sink'
    }
    elseif ($rawNode -like 'VAR_*') {
        'variable'
    }
    else {
        'operation'
    }

    # Create human-readable labels using recorded evidence.
$sourceCapability = [string]$finding.evidence.source.capability
$sinkCapability   = [string]$finding.evidence.sink.capability

$nodeLabel = switch ($role) {

    'source' {
        & $getCapabilityLabel `
            $sourceCapability `
            'Source operation'
    }

    'sink' {
        & $getCapabilityLabel `
            $sinkCapability `
            'Destination operation'
    }

    'variable' {
        'Pass value'
    }

    default {
        'Intermediate operation'
    }
}

$nodeLabel = & $h $nodeLabel

$iconCapability = switch ($role) {
    'source' { $sourceCapability }
    'sink'   { $sinkCapability }
    default  { '' }
}

$nodeIcon = & $getCapabilityIcon $iconCapability

$segments.Add(@"
<span class="nsg-graph-node nsg-graph-$role">
    $nodeIcon
    <span class="nsg-graph-node-label">$nodeLabel</span>
</span>
"@)

    # Add the recorded connection between adjacent path nodes.
    if ($i -lt ($nodes.Count - 1)) {

        $flowKind = if ($i -lt $flowKinds.Count) {
            & $h $flowKinds[$i]
        }
        else {
            ''
        }

        $segments.Add(
            "<span class='nsg-graph-arrow' title='$flowKind'>&rarr;</span>"
        )
    }
}

# Simplify the public visualization while preserving the
# complete evidence path in the original assessment.

$segmentsHtml = $segments -join "`n"

# Collapse only paths with confirmed source/sink endpoints.
if (
    $nodes.Count -ge 2 -and
    $nodes[0] -eq $sourceOp -and
    $nodes[$nodes.Count - 1] -eq $sinkOp
) {
    $displayParts = [System.Collections.Generic.List[string]]::new()

    # Keep the already generated human-readable source node.
    $displayParts.Add($segments[0])

    # Derive a readable relationship from the recorded flow.
$relationshipLabel = 'Flows into'

if (
    $flowKinds.Count -eq ($nodes.Count - 1)
) {
    $lastFlowKind = [string]$flowKinds[-1]

    $relationshipLabel = switch ($lastFlowKind) {
        'command-argument' {
            'Supplies input to'
        }
        'member-argument' {
            'Supplies input to'
        }
        'scriptblock-input' {
            'Supplies input to'
        }
        'pipeline' {
            'Passes data to'
        }
        'file-resource' {
            'Linked through a file'
        }
        default {
            'Flows into'
        }
    }
}

$relationshipLabel = & $h $relationshipLabel

$displayParts.Add(@"
<span class="nsg-graph-connector">
    <small class="nsg-graph-relationship">$relationshipLabel</small>
    <span class="nsg-graph-arrow" aria-hidden="true">&rarr;</span>
</span>
"@)
    $displayParts.Add($segments[$segments.Count - 1])

    $segmentsHtml = $displayParts -join "`n"
}

$graphPaths.Add(@"
<div class="nsg-graph-path"
     data-nsg-graph-finding="$findingId"
     data-nsg-graph-severity="$graphSeverity">
    <div class="nsg-graph-label">
    <h4>$findingTitle</h4>
    <p>$findingSummary</p>
</div>
    <div class="nsg-graph-sequence">
        $segmentsHtml
    </div>
</div>
"@)
    }

# Prepare standalone capability-based finding visualizations.
$standaloneGraphItems = [System.Collections.Generic.List[string]]::new()

foreach ($finding in @($Assessment.findings)) {
    if ($null -eq $finding) { continue }

    $e = $finding.evidence

    if ($null -eq $e -or $e.kind -ne 'capability') {
        continue
    }

    if ([string]::IsNullOrWhiteSpace([string]$e.capabilityId) -or
        [string]::IsNullOrWhiteSpace([string]$e.capability)) {
        continue
    }

    $standaloneFindingId = & $h $finding.id

    $standaloneTitle = & $h $finding.title

    if (-not $standaloneTitle) {
        $standaloneTitle = & $h $finding.finding
    }

    if (-not $standaloneTitle) {
        $standaloneTitle = 'Capability-based finding'
    }

    $standaloneSummary = & $h $finding.description

    $standaloneSeverity = ([string]$finding.severity).ToLowerInvariant()

    if ($standaloneSeverity -notin @(
        'low', 'medium', 'high', 'critical', 'unknown'
    )) {
        $standaloneSeverity = 'unknown'
    }

    $standaloneLabel = & $h (
        & $getCapabilityLabel ([string]$e.capability)
    )

    $standaloneIcon = & $getCapabilityIcon ([string]$e.capability)

    $standaloneGraphItems.Add(@"
<div class="nsg-graph-path"
     data-nsg-graph-kind="capability"
     data-nsg-graph-finding="$standaloneFindingId"
     data-nsg-graph-severity="$standaloneSeverity">
    <div class="nsg-graph-label">
        <h4>$standaloneTitle</h4>
        <p>$standaloneSummary</p>
    </div>
    <div class="nsg-graph-sequence">
        <span class="nsg-graph-node nsg-graph-standalone">
            $standaloneIcon
            <span class="nsg-graph-node-label">$standaloneLabel</span>
        </span>
    </div>
</div>
"@)
}

if ($graphPaths.Count -gt 0 -or $standaloneGraphItems.Count -gt 0) {
    $pathsHtml = $graphPaths -join "`n"
    $standaloneHtml = $standaloneGraphItems -join "`n"

    $pathCount = $graphPaths.Count
    $standaloneCount = $standaloneGraphItems.Count

    $graphSummaryParts = @(
        if ($pathCount -gt 0) {
            $pathLabel = if ($pathCount -eq 1) {
                'recorded evidence path'
            } else {
                'recorded evidence paths'
            }

            "$pathCount $pathLabel"
        }

        if ($standaloneCount -gt 0) {
            $standalonePathLabel = if ($standaloneCount -eq 1) {
                'standalone capability finding'
            } else {
                'standalone capability findings'
            }

            "$standaloneCount $standalonePathLabel"
        }
    )

    $graphSummary = $graphSummaryParts -join ' · '

    $graphMarkup = @"
<details class="nsg-item" id="nsg-evidence-graph">
  <summary>
    <span>
      <strong>Evidence graph</strong>
      <small>$graphSummary</small>
    </span>
  </summary>
  <div class="nsg-item-body">
    $pathsHtml
    $standaloneHtml
  </div>
</details>
"@
}
    
    return @"
<div class="result-header">
  <div><p class="result-label">Risk Score</p><h2 id="riskScore" class="risk-score">$score%</h2></div>
  <div class="risk-badge $risk" id="riskLevel">$risk</div>
</div>
<div class="result-stats" aria-label="Assessment categories">
    <button type="button"
          class="result-stat nsg-metric is-active"
          data-nsg-view="findings"
          aria-expanded="true"
          aria-controls="nsg-panel-findings"
          title="$findingMetricTooltip">
    <strong>$findingCount</strong>
    <span>$findingMetricLabel ⓘ</span>
    $findingOccurrenceMarkup
  </button>
  <button type="button" class="result-stat nsg-metric" data-nsg-view="behaviors" aria-expanded="false" aria-controls="nsg-panel-behaviors" title="Meaningful relationships between operations, such as remote content flowing into dynamic execution."><strong>$behaviorCount</strong><span>Behaviors ⓘ</span></button>
  <button type="button" class="result-stat nsg-metric" data-nsg-view="capabilities" aria-expanded="false" aria-controls="nsg-panel-capabilities" title="Actions the script can perform; not necessarily security issues."><strong>$capabilityCount</strong><span>Capabilities ⓘ</span></button>
</div>
<div class="analysis-status $coverageClass">
  <strong>Analysis coverage: $coverageLabel</strong>
  <p>
    $limitationText · $coverageMessage
  </p>
  $coverageDetailsMarkup
</div>
<div class="nsg-explorer">
  <section id="nsg-panel-findings" class="nsg-panel" data-nsg-panel="findings">
    <h3>Security findings</h3><p class="result-muted">Why the Engine considered this assessment security-relevant.</p>
    $findingMarkup
  </section>
  <section id="nsg-panel-behaviors" class="nsg-panel" data-nsg-panel="behaviors" hidden>
    <h3>Detected behaviors</h3><p class="result-muted">Relationships identifiable from finding evidence in this assessment.</p>
    $behaviorMarkup
    $behaviorNote
  </section>
  <section id="nsg-panel-capabilities" class="nsg-panel" data-nsg-panel="capabilities" hidden>
    <h3>Detected capabilities</h3><p class="result-muted">Operations identifiable from finding evidence in this assessment.</p>
    $capabilityMarkup
    $capabilityNote
  </section>
</div>
$graphMarkup
<p class="info-note">Free checks are limited. Need higher limits, report export or API access?</p>
<a class="early-access-link" href="https://mailchi.mp/bccc5d23d447/nsg-earlyaccess" target="_blank" rel="noopener noreferrer">Request Early Access</a>
"@
