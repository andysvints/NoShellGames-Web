# Render an existing NoShellGames assessment as HTML.
# Detection, scoring and assessment generation remain in the Engine.

[CmdletBinding()]
[OutputType([string])]
param(
    [Parameter(Mandatory)]
    [ValidateNotNull()]
    [object]$Assessment
)
