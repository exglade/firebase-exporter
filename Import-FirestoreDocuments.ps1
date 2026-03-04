<#
.SYNOPSIS
Imports a Firestore export into a target Firebase/Google Cloud project database.

.DESCRIPTION
Accepts either a GCS export URI (`gs://...`) or a local Firestore export folder.
When a local folder is provided, the script uploads the export to Cloud Storage first,
then starts `gcloud firestore import` for the specified database.

.PARAMETER ProjectId
Google Cloud project ID that owns the destination Firestore database.

.PARAMETER Source
Source Firestore export location. Supports a `gs://` URI or a local folder path.

.PARAMETER Database
Target Firestore database ID (for example `(default)` or a named database).

.PARAMETER UploadUri
Cloud Storage URI used for staging when `Source` is a local folder.
Example: `gs://my-bucket/firestore-imports`

.PARAMETER CollectionIds
Optional list of collection IDs to import. If omitted, all collections are imported.

.PARAMETER Async
Runs the Firestore import command asynchronously.

.EXAMPLE
.\Import-FirestoreDocuments.ps1 -ProjectId my-project -Source .\firestore-export -Database "(default)" -UploadUri gs://my-bucket/firestore-imports

.EXAMPLE
.\Import-FirestoreDocuments.ps1 -ProjectId my-project -Source gs://my-bucket/exports/20260305 -Database "(default)" -Async
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectId,

    [Parameter(Mandatory = $true)]
    [string]$Source,

    [Parameter(Mandatory = $true)]
    [string]$Database,

    [string]$UploadUri,

    [string[]]$CollectionIds,

    [switch]$Async
)

$ErrorActionPreference = "Stop"

function Test-Command {
    <#
    .SYNOPSIS
    Checks whether a command is available on PATH.
    #>
    param([string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

if (-not (Test-Command "gcloud")) {
    throw "gcloud CLI is required but not found in PATH."
}

function Get-NormalizedGcsUri {
    <#
    .SYNOPSIS
    Trims trailing slashes from a GCS URI.
    #>
    param([string]$Uri)
    return $Uri.TrimEnd("/")
}

$importUri = $null

if ($Source -like "gs://*") {
    $importUri = Get-NormalizedGcsUri -Uri $Source
}
else {
    if (-not (Test-Path -LiteralPath $Source)) {
        throw "Local source path not found: $Source"
    }

    if (-not $UploadUri) {
        throw "UploadUri is required when Source is a local path. Example: -UploadUri gs://my-backup-bucket/firestore-imports"
    }

    $normalizedUploadUri = Get-NormalizedGcsUri -Uri $UploadUri
    if ($normalizedUploadUri -notlike "gs://*") {
        throw "Invalid UploadUri value: $UploadUri. It must start with gs://"
    }

    # Locate metadata file to ensure the provided local folder is a valid Firestore export
    # and to determine the source leaf name for constructing the import URI.

    $resolvedSource = (Resolve-Path -LiteralPath $Source).Path

    $sourceLeaf = Split-Path -Path $resolvedSource -Leaf
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $importUri = "$normalizedUploadUri/firestore-import-$timestamp/$sourceLeaf"

    $metadataCandidates = @(
        (Join-Path $resolvedSource "overall_export_metadata"),
        (Join-Path $resolvedSource "$sourceLeaf.overall_export_metadata")
    )

    $hasMetadata = $false
    foreach ($candidate in $metadataCandidates) {
        if (Test-Path -LiteralPath $candidate) {
            $hasMetadata = $true
            break
        }
    }

    if (-not $hasMetadata) {
        Write-Warning "No Firestore export metadata file found at the local export root. Expected either overall_export_metadata or $sourceLeaf.overall_export_metadata."
    }

    # Upload the local export to Cloud Storage for import.

    Write-Host "Uploading local export to $importUri ..."
    & gcloud storage cp --recursive "$resolvedSource\*" "$importUri/" --project $ProjectId
}

# Start the Firestore import using the determined import URI.

Write-Host "Starting Firestore import from $importUri ..."
$importArgs = @(
    "firestore",
    "import",
    $importUri,
    "--project",
    $ProjectId,
    "--database",
    $Database
)

if ($CollectionIds -and $CollectionIds.Count -gt 0) {
    $importArgs += "--collection-ids=$($CollectionIds -join ',')"
}

if ($Async) {
    $importArgs += "--async"
}

& gcloud @importArgs

Write-Host "Import command submitted successfully."
