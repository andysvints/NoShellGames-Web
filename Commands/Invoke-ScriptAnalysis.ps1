function Invoke-ScriptAnalysis
{
    [CmdletBinding(SupportsShouldProcess=$true,
                   ConfirmImpact='Medium')]
    [Alias()]
    [OutputType([String])]
    Param
    (
       $Text
    )
    Begin { }
    Process
    {
        if ($pscmdlet.ShouldProcess("script $($Text | select-object -First 5)"))
        {
            Import-Module Az.Accounts
            connect-AzAccount -Subscription "094200e5-c0b6-4890-aeec-5a21a93a690e" -Identity | Out-Null
            $KeyVaultName="NoShellGames-KV"
            $apiKey=Get-AzKeyVaultSecret -VaultName $KeyVaultName -Name "NoShellGamesAPIKey" -AsPlainText
            $apiUrl = "https://noshellgames.azure-api.net/noshellgames/Analyze-Script?subscription-key=$apiKey"
            $apiResponse = Invoke-RestMethod -Uri $apiUrl -Body $Text -Method POST
            if (-not $apiResponse) {
                return '<p class="result-muted">The analyzer did not return a result.</p>'
            }

    # Every assessment-supplied value must be encoded before insertion into HTML.
    $h = { param($value) [System.Net.WebUtility]::HtmlEncode([string]$value) }
    # Load shared semantic presentation definitions.
    $presentationCatalogPath = Join-Path `
        -Path $script:this.ModuleBase `
        -ChildPath 'Presentation/SemanticCatalog.ps1'
    
    if (-not (Test-Path -LiteralPath $presentationCatalogPath -PathType Leaf)) {
        throw 'Semantic presentation catalog was not found.'
    }
    
    . $presentationCatalogPath
    $risk = ([string]$apiResponse.assessment.risk).ToLowerInvariant()
    if ($risk -notin @('low', 'medium', 'high', 'critical', 'unknown')) { $risk = 'unknown' }
    $score = & $h $apiResponse.scoring.score

    # The public assessment includes complete findings, but only the behaviors
    # and capabilities referenced by finding evidence. Do not invent missing items.
    $behaviorItems = [System.Collections.Generic.List[object]]::new()
    $capabilityItems = [System.Collections.Generic.List[object]]::new()
    $seenBehaviors = @{}
    $seenCapabilities = @{}

    foreach ($finding in @($apiResponse.findings)) {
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
            $capabilityId = [string]$c.capabilityId
            if ($capabilityId -and -not $seenCapabilities.ContainsKey($capabilityId)) {
                $seenCapabilities[$capabilityId] = $true
                $capabilityItems.Add([pscustomobject]@{
                    id = $capabilityId
                    name = [string]$c.capability
                    role = $role
                    operationId = [string]$c.operationId
                    findingId = [string]$finding.id
                    findingTitle = $relatedFindingTitle
                })
            }
        }
    }
    # Human-readable behavior presentation definitions.
    # Based on Engine behaviors.json version 2026.10.9.
    $behaviorDefinitions = @{
        'powershell-remote-session-execution' = @{
            Title = 'Execute commands through a remote PowerShell session'
            Description = 'A PowerShell session created for a remote computer is supplied to an Invoke-Command execution operation.'
        }

        'powershell-interactive-remote-session' = @{
            Title = 'Enter an interactive remote PowerShell session'
            Description = 'A PowerShell session identified as targeting a remote computer is supplied to an interactive Enter-PSSession operation.'
        }

        'remote-content-dynamic-execution' = @{
            Title = 'Dynamically execute downloaded content'
            Description = 'Content downloaded into memory from a remote source flows into a dynamic execution operation.'
        }

        'parameter-controlled-dynamic-execution' = @{
            Title = 'Dynamically execute parameter-supplied content'
            Description = 'A value supplied through a PowerShell parameter flows into a dynamic execution operation.'
        }

        'remote-file-execution' = @{
            Title = 'Execute a downloaded file'
            Description = 'A file downloaded from a remote source is linked to an execution operation through the same file resource.'
        }

        'decoded-content-dynamic-execution' = @{
            Title = 'Dynamically execute Base64-decoded content'
            Description = 'Content produced by a Base64 decoding operation flows into dynamic execution.'
        }

        'remote-content-scriptblock-creation' = @{
            Title = 'Create a ScriptBlock from downloaded content'
            Description = 'Content downloaded into memory from a remote source is supplied to a ScriptBlock creation operation.'
        }

        'native-memory-thread-execution' = @{
            Title = 'Create a thread using allocated native memory'
            Description = 'Memory returned by a native allocation operation flows into a native thread creation operation.'
        }

        'native-memory-write' = @{
            Title = 'Write to allocated native memory'
            Description = 'Memory returned by a native allocation operation flows into a native memory-writing operation.'
        }

        'byte-backed-assembly-load' = @{
            Title = 'Load a .NET assembly from file bytes'
            Description = 'Bytes read from a file are supplied to a dynamic .NET assembly-loading operation.'
        }

        'scheduled-task-action-registration' = @{
            Title = 'Register a scheduled task action'
            Description = 'A scheduled task action object is supplied to a scheduled task registration operation.'
        }

        'scheduled-task-executable-registration' = @{
            Title = 'Register a scheduled task with an executable action'
            Description = 'An executable scheduled task action is supplied to a scheduled task registration operation.'
        }

        'base64-encoded-dynamic-execution' = @{
            Title = 'Dynamically execute Base64-encoded content'
            Description = 'Content produced by a Base64 encoding operation flows into dynamic PowerShell execution.'
        }

        'sensitive-information-network-send' = @{
            Title = 'Send sensitive information over HTTP'
            Description = 'Sensitive information obtained by the script flows into outbound HTTP data.'
        }

        'decoded-content-scriptblock-creation' = @{
            Title = 'Create a ScriptBlock from Base64-decoded content'
            Description = 'Content produced by a Base64 decoding operation is supplied to a ScriptBlock creation operation.'
        }
    }
        # Resolve a behavior identifier into its presentation definition.
    $getBehaviorDefinition = {
        param(
            [string]$Behavior
        )

        if ([string]::IsNullOrWhiteSpace($Behavior)) {
            return @{
                Title = 'Unidentified behavior'
                Description = 'No behavior identifier was supplied in the assessment evidence.'
            }
        }

        # Normalize semantic identifiers and Engine display names.
        $key = $Behavior.Trim().ToLowerInvariant()
        $key = $key -replace '[\s._-]+', '-'

        # Handle the Engine name that differs from its definition ID.
        if ($key -eq 'interactive-powershell-remote-session') {
            $key = 'powershell-interactive-remote-session'
        }

        if ($behaviorDefinitions.ContainsKey($key)) {
            return $behaviorDefinitions[$key]
        }

        # Preserve unfamiliar behavior names without inventing semantics.
        $label = $Behavior.Trim() -replace '[._-]+', ' '

        if ([string]::IsNullOrWhiteSpace($label)) {
            $label = 'Unidentified behavior'
        }

        $label = $label.Substring(0, 1).ToUpperInvariant() +
                 $label.Substring(1)

        return @{
            Title = $label
            Description = 'A dedicated description is not available for this behavior. Refer to the associated finding and evidence.'
        }
    }
    $findingCards = [System.Collections.Generic.List[string]]::new()
    foreach ($finding in @($apiResponse.findings)) {
        if ($null -eq $finding) { continue }
        $id = & $h $finding.id
        $title = & $h $finding.title
        if (-not $title) { $title = & $h $finding.finding }
        $description = & $h $finding.description
        $recommendation = & $h $finding.recommendation
        $category = & $h $finding.category
        $confidence = & $h $finding.confidence
        $severity = ([string]$finding.severity).ToLowerInvariant()
        if ($severity -notin @('low','medium','high','critical','unknown')) { $severity = 'unknown' }
        $scorePart = @($apiResponse.scoring.components | Where-Object { $_.findingId -eq $finding.id } | Select-Object -First 1)
        $contribution = if ($scorePart.Count) { & $h $scorePart[0].contribution } else { 'Not specified' }
        $related = ''
        if ($finding.evidence -and $finding.evidence.behaviorId) {
            $behaviorRef = & $h $finding.evidence.behaviorId
        
            $relatedBehaviorDefinition = & $getBehaviorDefinition `
                ([string]$finding.evidence.behavior)
        
            $relatedBehaviorTitle = & $h $relatedBehaviorDefinition.Title
        
            $related = "<p class='nsg-meta'>Related behavior: <a href='#nsg-panel-behaviors' data-nsg-behavior-target='$behaviorRef'>$relatedBehaviorTitle</a></p>"
        }
        $findingCard = @"
<details class="nsg-item" data-nsg-finding-id="$id">
  <summary><span><strong>$title</strong></span><span class="finding-severity $severity">$severity</span></summary>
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
           # Human-readable presentation labels for capability identifiers.
    # These labels do not participate in detection or risk scoring.
    
    $capabilityLabels = @{
        'network.download.memory'  = 'Download content into memory'
        'network.download.file'    = 'Download file'
        'network.http.send'        = 'Send HTTP data'
    
        'dynamic.execute'          = 'Dynamic PowerShell execution'
        'process.execute'          = 'Execute process'
        'scriptblock.create'       = 'Create ScriptBlock'
    
        'transform.base64.decode'  = 'Decode Base64'
        'transform.base64.encode'  = 'Encode Base64'
    
        'native.memory.allocate'   = 'Allocate native memory'
        'native.memory.write'      = 'Write to native memory'
        'native.thread.create'     = 'Create native thread'
    
        'input.parameter'          = 'Receive script input'
        'sensitive.secret.read'    = 'Read sensitive information'
    
        'file.read.bytes'          = 'Read raw file bytes'
        'assembly.load'            = 'Load .NET assembly'
    
        'task.action.create'       = 'Create scheduled task action'
        'task.action.executable'   = 'Define executable task action'
        'task.schedule.register'   = 'Register scheduled task'
    
        'remote.session.create'    = 'Create remote session'
        'remote.session.invoke'    = 'Execute through remote session'
        'remote.session.enter'     = 'Enter interactive remote session'
    }

    # Resolve a capability identifier to a presentation label.
    
    $getCapabilityLabel = {
        param(
            [string]$Capability,
            [string]$Fallback = 'Unspecified operation'
        )
    
        if ([string]::IsNullOrWhiteSpace($Capability)) {
            return $Fallback
        }
    
        if ($capabilityLabels.ContainsKey($Capability)) {
            return $capabilityLabels[$Capability]
        }
    
        # Preserve semantic information for unfamiliar capabilities.
        $label = $Capability -replace '[._-]+', ' '
    
        return (
            $label.Substring(0, 1).ToUpperInvariant() +
            $label.Substring(1)
        )
    }


# Resolve presentation icons from semantic capability identifiers.
# Icons do not participate in detection or scoring.

$getCapabilityIcon = {
    param([string]$Capability)

    if ([string]::IsNullOrWhiteSpace($Capability)) {
        return ''
    }

    $iconPath = switch -Regex ($Capability) {

        '^network\.download\.' {
            '<path d="M12 3v12m-5-5 5 5 5-5M5 16v4h14v-4"/>'
            break
        }

        '^network\.' {
            '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c5 5 5 13 0 18M12 3c-5 5-5 13 0 18"/>'
            break
        }

        '^native\.memory\.' {
            '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 3v3m6-3v3M9 18v3m6-3v3M3 9h3m-3 6h3m12-6h3m-3 6h3"/><rect x="9" y="9" width="6" height="6"/>'
            break
        }

        '^native\.thread\.' {
            '<circle cx="12" cy="5" r="2"/><circle cx="5" cy="19" r="2"/><circle cx="19" cy="19" r="2"/><path d="M12 7v5M5 17v-5h14v5"/>'
            break
        }

        '^transform\.' {
            '<path d="m8 6-6 6 6 6m8-12 6 6-6 6M14 4l-4 16"/>'
            break
        }

        '^input\.' {
            '<rect x="8" y="3" width="12" height="18" rx="2"/><path d="M2 12h12m-4-4 4 4-4 4"/>'
            break
        }

        '^sensitive\.' {
            '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4M12 15v2"/>'
            break
        }

        '^task\.' {
            '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'
            break
        }

        '^(file|filesystem)\.' {
            '<path d="M5 3h9l5 5v13H5zM14 3v5h5M8 13h8m-8 4h8"/>'
            break
        }

        '^(dynamic|process|scriptblock|assembly|code|remote|powershell)\.' {
            '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="m7 9 4 3-4 3m7 0h3"/>'
            break
        }

        default {
            '<circle cx="12" cy="12" r="8"/><path d="M12 8v8M8 12h8"/>'
        }
    }

    return @"
<svg class="nsg-capability-icon"
     xmlns="http://www.w3.org/2000/svg"
     width="26"
     height="26"
     viewBox="0 0 24 24"
     fill="none"
     stroke="currentColor"
     stroke-width="1.6"
     stroke-linecap="round"
     stroke-linejoin="round"
     aria-hidden="true"
     focusable="false">
    $iconPath
</svg>
"@
}
    
    foreach ($item in $behaviorItems) {
        $id = & $h $item.id
        $behaviorDefinition = & $getBehaviorDefinition ([string]$item.name)
        $name = & $h $behaviorDefinition.Title
        $description = & $h $behaviorDefinition.Description
        $linked = & $h $item.findingId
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
        $nodes = & $h ($e.path.nodes -join ' → ')
        $flows = & $h ($e.path.flowKinds -join ' → ')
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
            default  { [string]$item.role }
        })
        $operationId = & $h $item.operationId
        $linkedTitle = & $h $item.findingTitle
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
    <p><a href="#nsg-panel-findings" data-nsg-finding-target="$linked">$linkedTitle</a></p>
    <p class="result-muted">A capability describes what the script can do; it is not automatically a security finding.</p>
  </div>
</details>
"@
        $capabilityCards.Add($capabilityCard)
    }
    if ($capabilityCards.Count -eq 0) {
        $capabilityCards.Add('<p class="result-muted">This response contains no individually identifiable capability evidence.</p>')
    }

    $findingCount = [int]$apiResponse.assessment.uniqueFindingCount
    $behaviorCount = [int]$apiResponse.assessment.behaviorCount
    $capabilityCount = [int]$apiResponse.assessment.capabilityCount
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
    $coverageStatus = ([string]$apiResponse.coverage.status).ToLowerInvariant()
    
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
    
    $limitationCount = $apiResponse.coverage.limitationCount
    
    $limitationText = if ($null -eq $limitationCount) {
        'Limitations not reported'
    } elseif ([int]$limitationCount -eq 1) {
        '1 limitation'
    } else {
        "$([int]$limitationCount) limitations"
    }





    
    # Prepare recorded evidence paths for graph visualization.
    $graphMarkup = ''
    $graphPaths = [System.Collections.Generic.List[string]]::new()
 
    
    foreach ($finding in @($apiResponse.findings)) {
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

if ($graphPaths.Count -gt 0) {
    $pathsHtml = $graphPaths -join "`n"
    $pathCount = $graphPaths.Count
    $pathLabel = if ($pathCount -eq 1) {
        'recorded evidence path'
    } else {
        'recorded evidence paths'
    }
    $graphMarkup = @"
<details class="nsg-item" id="nsg-evidence-graph">
  <summary>
    <span>
      <strong>Evidence graph</strong>
      <small>$pathCount $pathLabel</small>
    </span>
  </summary>
  <div class="nsg-item-body">
    $pathsHtml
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
  <button type="button" class="result-stat nsg-metric is-active" data-nsg-view="findings" aria-expanded="true" aria-controls="nsg-panel-findings" title="Security-relevant conclusions supported by evidence; findings contribute to risk scoring."><strong>$findingCount</strong><span>Findings ⓘ</span></button>
  <button type="button" class="result-stat nsg-metric" data-nsg-view="behaviors" aria-expanded="false" aria-controls="nsg-panel-behaviors" title="Meaningful relationships between operations, such as remote content flowing into dynamic execution."><strong>$behaviorCount</strong><span>Behaviors ⓘ</span></button>
  <button type="button" class="result-stat nsg-metric" data-nsg-view="capabilities" aria-expanded="false" aria-controls="nsg-panel-capabilities" title="Actions the script can perform; not necessarily security issues."><strong>$capabilityCount</strong><span>Capabilities ⓘ</span></button>
</div>
<div class="analysis-status $coverageClass">
  <strong>Analysis coverage: $coverageLabel</strong>
  <p>
    $limitationText · Complete coverage means complete within
    the supported analysis model, not proof of safety.
  </p>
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
        }
    }
    End { }
}
