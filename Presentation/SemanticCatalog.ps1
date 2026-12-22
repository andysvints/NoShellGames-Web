# NoShellGames semantic presentation catalog.
# Presentation definitions do not participate in detection or scoring.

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
