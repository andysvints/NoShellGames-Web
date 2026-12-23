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

            $rendererPath = Join-Path -Path $script:this.ModuleBase -ChildPath 'Presentation/ConvertTo-AssessmentHtml.ps1'
        
        return & $rendererPath -Assessment $apiResponse
         
        }
    }
    End { }
}
