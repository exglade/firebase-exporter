<#
.SYNOPSIS
Runs Firebase Auth and Firestore export scripts from a JSON config file.

.DESCRIPTION
Loads a config file, validates required fields, and invokes
`Export-FirebaseAuth.ps1` plus `Export-FirestoreDocuments.ps1` with mapped
parameters.

.PARAMETER ConfigPath
Path to the JSON config file. Defaults to `./firebase-export.config.json`.

.EXAMPLE
.\Invoke-FirebaseExportFromConfig.ps1 -ConfigPath .\firebase-export.config.json
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = ".\firebase-export.config.json"
)

$ErrorActionPreference = "Stop"

function Get-ConfigObject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Config file not found: $Path"
    }

    try {
        return (Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -ErrorAction Stop)
    }
    catch {
        throw "Failed to parse config JSON file '$Path'. $($_.Exception.Message)"
    }
}

function Get-ScriptPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FileName
    )

    $path = Join-Path -Path $PSScriptRoot -ChildPath $FileName
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Required script not found: $path"
    }

    return $path
}

function Test-ObjectProperty {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$InputObject,
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    foreach ($property in $InputObject.PSObject.Properties) {
        if ($property.Name -eq $Name) {
            return $true
        }
    }

    return $false
}

function Invoke-AuthExportFromConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [Parameter(Mandatory = $true)]
        [string]$ScriptPath
    )

    $params = @{
        ProjectId = $ProjectId
    }

    if ((Test-ObjectProperty -InputObject $Config -Name "AuthExport") -and $Config.AuthExport) {
        if ((Test-ObjectProperty -InputObject $Config.AuthExport -Name "OutputDir") -and $Config.AuthExport.OutputDir) {
            $params.OutputDir = [string]$Config.AuthExport.OutputDir
        }
        if ((Test-ObjectProperty -InputObject $Config.AuthExport -Name "AccountsFileName") -and $Config.AuthExport.AccountsFileName) {
            $params.AccountsFileName = [string]$Config.AuthExport.AccountsFileName
        }
    }

    Write-Output "Running Auth export..."
    & $ScriptPath @params
    if ($LASTEXITCODE -ne 0) {
        throw "Auth export script failed. Exit code: $LASTEXITCODE"
    }
}

function Invoke-FirestoreExportFromConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Config,
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [Parameter(Mandatory = $true)]
        [string]$ScriptPath
    )

    if ((-not (Test-ObjectProperty -InputObject $Config -Name "FirestoreExport")) -or (-not $Config.FirestoreExport)) {
        throw "Missing 'FirestoreExport' section in config."
    }

    if ((-not (Test-ObjectProperty -InputObject $Config.FirestoreExport -Name "Bucket")) -or (-not $Config.FirestoreExport.Bucket)) {
        throw "Missing 'FirestoreExport.Bucket' in config."
    }

    $params = @{
        ProjectId = $ProjectId
        Bucket    = [string]$Config.FirestoreExport.Bucket
    }

    if ((Test-ObjectProperty -InputObject $Config.FirestoreExport -Name "ExportPrefix") -and $Config.FirestoreExport.ExportPrefix) {
        $params.ExportPrefix = [string]$Config.FirestoreExport.ExportPrefix
    }
    if ((Test-ObjectProperty -InputObject $Config.FirestoreExport -Name "OutputDir") -and $Config.FirestoreExport.OutputDir) {
        $params.OutputDir = [string]$Config.FirestoreExport.OutputDir
    }
    if ((Test-ObjectProperty -InputObject $Config.FirestoreExport -Name "Database") -and $Config.FirestoreExport.Database) {
        $params.Database = [string]$Config.FirestoreExport.Database
    }
    if ((Test-ObjectProperty -InputObject $Config.FirestoreExport -Name "CollectionIds") -and $Config.FirestoreExport.CollectionIds) {
        $params.CollectionIds = @($Config.FirestoreExport.CollectionIds)
    }

    Write-Output "Running Firestore export..."
    & $ScriptPath @params
    if ($LASTEXITCODE -ne 0) {
        throw "Firestore export script failed. Exit code: $LASTEXITCODE"
    }
}

function Invoke-FirebaseExportFromConfig {
    [CmdletBinding()]
    param(
        [string]$ConfigPath = ".\firebase-export.config.json"
    )

    $config = Get-ConfigObject -Path $ConfigPath

    if ((-not (Test-ObjectProperty -InputObject $config -Name "ProjectId")) -or (-not $config.ProjectId)) {
        throw "Missing 'ProjectId' in config."
    }

    $projectId = [string]$config.ProjectId

    $authScriptPath = Get-ScriptPath -FileName "Export-FirebaseAuth.ps1"
    $firestoreScriptPath = Get-ScriptPath -FileName "Export-FirestoreDocuments.ps1"

    Invoke-AuthExportFromConfig -Config $config -ProjectId $projectId -ScriptPath $authScriptPath
    Invoke-FirestoreExportFromConfig -Config $config -ProjectId $projectId -ScriptPath $firestoreScriptPath

    Write-Output ""
    Write-Output "All exports completed."
}

function Invoke-FirebaseExportFromConfigMain {
    [CmdletBinding()]
    param(
        [string]$ConfigPath = ".\firebase-export.config.json"
    )

    try {
        Invoke-FirebaseExportFromConfig -ConfigPath $ConfigPath
    }
    catch {
        Write-Error $_.Exception.Message
        exit 1
    }
}

if ($MyInvocation.InvocationName -ne ".") {
    Invoke-FirebaseExportFromConfigMain -ConfigPath $ConfigPath
}
