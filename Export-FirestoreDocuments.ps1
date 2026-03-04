<#
.SYNOPSIS
Exports Firestore documents to Cloud Storage and downloads them locally.

.DESCRIPTION
Starts a managed Firestore export using `gcloud firestore export` and then
downloads the resulting export folder to the specified local output directory.

.PARAMETER ProjectId
Firebase/Google Cloud project ID that owns the Firestore database.

.PARAMETER Bucket
Cloud Storage bucket name or `gs://` URI used to store export files.

.PARAMETER ExportPrefix
Optional export folder prefix under the bucket. If omitted, a timestamped
prefix is generated.

.PARAMETER OutputDir
Local base folder where the downloaded export is stored.

.PARAMETER CollectionIds
Optional collection IDs to export. If omitted, all collections are exported.

.PARAMETER Database
Firestore database ID. Default is `(default)`.

.EXAMPLE
.\Export-FirestoreDocuments.ps1 -ProjectId my-project -Bucket my-backup-bucket -OutputDir .\firestore_export
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectId,
    [Parameter(Mandatory = $true)]
    [string]$Bucket,
    [string]$ExportPrefix,
    [string]$OutputDir = ".\firestore-backups",
    [string[]]$CollectionIds,
    [string]$Database = "(default)"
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

function Initialize-BackupSetting {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [Parameter(Mandatory = $true)]
        [string]$Bucket,
        [string]$ExportPrefix,
        [string]$OutputDir,
        [string[]]$CollectionIds,
        [string]$Database
    )

    return @{
        ProjectId           = $ProjectId
        Bucket              = $Bucket
        ExportPrefix        = $ExportPrefix
        OutputDir           = $OutputDir
        CollectionIds       = $CollectionIds
        Database            = $Database
    }
}

function Invoke-FirestoreBackup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Settings
    )

    if (-not (Test-CommandAvailable -Name "gcloud")) {
        throw "Required command 'gcloud' not found in PATH."
    }

    $bucketUri = if ($Settings.Bucket.StartsWith("gs://")) {
        $Settings.Bucket.TrimEnd("/")
    }
    else {
        "gs://$($Settings.Bucket.Trim('/'))"
    }

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $exportPrefix = if ([string]::IsNullOrWhiteSpace($Settings.ExportPrefix)) {
        "firestore-export-$timestamp"
    }
    else {
        $Settings.ExportPrefix.Trim("/")
    }

    $exportUri = "$bucketUri/$exportPrefix"

    Write-Output "Starting Firestore export..."
    Write-Output "Project      : $($Settings.ProjectId)"
    Write-Output "Database     : $($Settings.Database)"
    Write-Output "GCS Export   : $exportUri"

    $exportArgs = @(
        "firestore", "export", $exportUri,
        "--project=$($Settings.ProjectId)",
        "--database=$($Settings.Database)"
    )

    if ($Settings.CollectionIds -and $Settings.CollectionIds.Count -gt 0) {
        $exportArgs += "--collection-ids=$($Settings.CollectionIds -join ',')"
        Write-Output "Collections  : $($Settings.CollectionIds -join ', ')"
    }

    & gcloud @exportArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Firestore export failed. gcloud exit code: $LASTEXITCODE"
    }

    $outputRoot = Resolve-Path -Path $Settings.OutputDir -ErrorAction SilentlyContinue
    if (-not $outputRoot) {
        New-Item -Path $Settings.OutputDir -ItemType Directory -Force | Out-Null
        $outputRoot = Resolve-Path -Path $Settings.OutputDir
    }

    $outputRootPath = $outputRoot.Path
    $localFolderName = ($exportPrefix -replace "[\\/]", "_")
    $localExportDir = Join-Path -Path $outputRootPath -ChildPath $localFolderName
    New-Item -Path $localExportDir -ItemType Directory -Force | Out-Null

    Write-Output "Downloading export files..."
    & gcloud storage rsync --recursive $exportUri $localExportDir
    if ($LASTEXITCODE -ne 0) {
        throw "Download failed. gcloud exit code: $LASTEXITCODE"
    }

    Write-Output ""
    Write-Output "Backup completed."
    Write-Output "Downloaded folder: $localExportDir"
}

function Export-FirestoreBackup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [Parameter(Mandatory = $true)]
        [string]$Bucket,
        [string]$ExportPrefix,
        [string]$OutputDir = ".\firestore-backups",
        [string[]]$CollectionIds,
        [string]$Database = "(default)"
    )

    $settings = Initialize-BackupSetting `
        -ProjectId $ProjectId `
        -Bucket $Bucket `
        -ExportPrefix $ExportPrefix `
        -OutputDir $OutputDir `
        -CollectionIds $CollectionIds `
        -Database $Database

    Invoke-FirestoreBackup -Settings $settings
}

function Invoke-ExportFirestoreBackupMain {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectId,
        [Parameter(Mandatory = $true)]
        [string]$Bucket,
        [string]$ExportPrefix,
        [string]$OutputDir = ".\firestore-backups",
        [string[]]$CollectionIds,
        [string]$Database = "(default)"
    )

    try {
        Export-FirestoreBackup `
            -ProjectId $ProjectId `
            -Bucket $Bucket `
            -ExportPrefix $ExportPrefix `
            -OutputDir $OutputDir `
            -CollectionIds $CollectionIds `
            -Database $Database
    }
    catch {
        Write-Error $_.Exception.Message
        exit 1
    }
}

if ($MyInvocation.InvocationName -ne ".") {
    Invoke-ExportFirestoreBackupMain `
        -ProjectId $ProjectId `
        -Bucket $Bucket `
        -ExportPrefix $ExportPrefix `
        -OutputDir $OutputDir `
        -CollectionIds $CollectionIds `
        -Database $Database
}
