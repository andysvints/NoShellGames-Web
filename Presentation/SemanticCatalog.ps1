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
