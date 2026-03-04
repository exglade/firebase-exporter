<#
.SYNOPSIS
Exports Firebase Authentication users to a local JSON file.

.DESCRIPTION
Runs `firebase auth:export` for a target Firebase project and writes the output
to a local folder. The script creates the output folder when it does not exist.

.PARAMETER ProjectId
Firebase project ID to export users from.

.PARAMETER OutputDir
Local directory where the auth export file is written.

.PARAMETER AccountsFileName
Output file name for exported user accounts.

.EXAMPLE
.\Export-FirebaseAuth.ps1 -ProjectId my-project -OutputDir .\auth_export -AccountsFileName accounts.json
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectId,

    [string]$OutputDir = ".",

    [string]$AccountsFileName = "accounts.json"
)

$ErrorActionPreference = "Stop"

function Test-CommandAvailable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return [bool](Get-Command -Name $Name -ErrorAction SilentlyContinue)
}

function Initialize-OutputDirectory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }

    return (Resolve-Path -LiteralPath $Path).Path
}

function Export-FirebaseAuthAccount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath
    )

    $firebaseCliArgs = @(
        "auth:export",
        $OutputPath,
        "--project", $ProjectId,
        "--format", "json"
    )

    & firebase @firebaseCliArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to export Firebase Auth accounts. firebase exit code: $LASTEXITCODE"
    }
}

function Export-FirebaseAuth {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [string]$OutputDir = ".",
        [string]$AccountsFileName = "accounts.json"
    )

    if (-not (Test-CommandAvailable -Name "firebase")) {
        throw "Required command 'firebase' not found in PATH."
    }

    $outputRoot = Initialize-OutputDirectory -Path $OutputDir
    $accountsPath = Join-Path -Path $outputRoot -ChildPath $AccountsFileName

    Write-Output "Exporting Firebase Auth users..."
    Write-Output "Project       : $ProjectId"
    Write-Output "Accounts file : $accountsPath"
    Export-FirebaseAuthAccount -ProjectId $ProjectId -OutputPath $accountsPath

    Write-Output ""
    Write-Output "Export completed."
    Write-Output "accounts.json : $accountsPath"
}

function Invoke-ExportFirebaseAuthMain {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [string]$OutputDir = ".",
        [string]$AccountsFileName = "accounts.json"
    )

    try {
        Export-FirebaseAuth `
            -ProjectId $ProjectId `
            -OutputDir $OutputDir `
            -AccountsFileName $AccountsFileName
    }
    catch {
        Write-Error $_.Exception.Message
        exit 1
    }
}

if ($MyInvocation.InvocationName -ne ".") {
    Invoke-ExportFirebaseAuthMain `
        -ProjectId $ProjectId `
        -OutputDir $OutputDir `
        -AccountsFileName $AccountsFileName
}
