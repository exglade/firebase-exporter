<#
.SYNOPSIS
Generates Firebase emulator metadata JSON from a template.

.DESCRIPTION
Loads `firebase-export-metadata.template.json`, updates Firestore/Auth export
paths when provided, resolves the Firestore `*.overall_export_metadata` file,
and writes the resulting metadata JSON file.

.PARAMETER FirestoreExportPath
Relative path (from script directory) to the Firestore export root folder.

.PARAMETER AuthExportPath
Relative path (from script directory) to the auth export folder.

.PARAMETER TemplatePath
Template metadata file path. Defaults to
`firebase-export-metadata.template.json`.

.PARAMETER OutputPath
Generated metadata output path. Defaults to `firebase-export-metadata.json`.

.EXAMPLE
.\New-FirebaseExportMetadata.ps1 -FirestoreExportPath firestore_export -AuthExportPath auth_export
#>
[CmdletBinding()]
param(
    [string]$FirestoreExportPath,
    [string]$AuthExportPath,
    [string]$TemplatePath = "firebase-export-metadata.template.json",
    [string]$OutputPath = "firebase-export-metadata.json"
)

$ErrorActionPreference = "Stop"

function Get-ResolvedPathFromScriptDirectory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [string]$ScriptDirectory
    )

    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }

    return [System.IO.Path]::GetFullPath((Join-Path -Path $ScriptDirectory -ChildPath $Path))
}

function Get-NormalizedRelativeExportPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if ([System.IO.Path]::IsPathRooted($Path)) {
        throw "Path must be relative to the script directory: $Path"
    }

    $normalized = $Path.Trim()
    $normalized = $normalized -replace "^[.][\\/]+", ""
    $normalized = $normalized -replace "\\", "/"
    $normalized = $normalized.Trim("/")

    if ([string]::IsNullOrWhiteSpace($normalized)) {
        throw "Path '$Path' resolves to an empty relative path."
    }

    return $normalized
}

function Get-TemplateObject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$TemplateFullPath
    )

    if (-not (Test-Path -LiteralPath $TemplateFullPath -PathType Leaf)) {
        throw "Template file not found: $TemplateFullPath"
    }

    try {
        return (Get-Content -LiteralPath $TemplateFullPath -Raw | ConvertFrom-Json -ErrorAction Stop)
    }
    catch {
        throw "Failed to parse template JSON '$TemplateFullPath'. $($_.Exception.Message)"
    }
}

function Get-FirestoreOverallMetadataRelativePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$NormalizedFirestoreExportPath,
        [Parameter(Mandatory = $true)]
        [string]$ScriptDirectory
    )

    $firestoreDirectory = Join-Path -Path $ScriptDirectory -ChildPath $NormalizedFirestoreExportPath
    if (-not (Test-Path -LiteralPath $firestoreDirectory -PathType Container)) {
        throw "Firestore export folder not found: $firestoreDirectory"
    }

    $overallMetadataFiles = @(Get-ChildItem -LiteralPath $firestoreDirectory -File -Filter "*.overall_export_metadata" -Recurse)
    if ($overallMetadataFiles.Count -eq 0) {
        throw "No '.overall_export_metadata' file found in: $firestoreDirectory"
    }
    if ($overallMetadataFiles.Count -gt 1) {
        $fileNames = ($overallMetadataFiles | ForEach-Object { $_.FullName }) -join ", "
        throw "Multiple '.overall_export_metadata' files found in '$firestoreDirectory': $fileNames"
    }

    $relativePath = [System.IO.Path]::GetRelativePath($ScriptDirectory, $overallMetadataFiles[0].FullName)
    $relativePath = $relativePath -replace "\\", "/"
    $relativePath = $relativePath -replace "^[.]/+", ""

    return $relativePath
}

function New-FirebaseExportMetadataFile {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = "Low")]
    param(
        [string]$FirestoreExportPath,
        [string]$AuthExportPath,
        [Parameter(Mandatory = $true)]
        [string]$TemplatePath,
        [Parameter(Mandatory = $true)]
        [string]$OutputPath
    )

    $scriptDirectory = $PSScriptRoot
    if ([string]::IsNullOrWhiteSpace($scriptDirectory)) {
        $scriptDirectory = (Get-Location).Path
    }

    $templateFullPath = Get-ResolvedPathFromScriptDirectory -Path $TemplatePath -ScriptDirectory $scriptDirectory
    $outputFullPath = Get-ResolvedPathFromScriptDirectory -Path $OutputPath -ScriptDirectory $scriptDirectory
    $metadataObject = Get-TemplateObject -TemplateFullPath $templateFullPath

    if (-not [string]::IsNullOrWhiteSpace($FirestoreExportPath)) {
        $normalizedFirestorePath = Get-NormalizedRelativeExportPath -Path $FirestoreExportPath
        $overallMetadataRelativePath = Get-FirestoreOverallMetadataRelativePath `
            -NormalizedFirestoreExportPath $normalizedFirestorePath `
            -ScriptDirectory $scriptDirectory

        $metadataObject.firestore.path = $normalizedFirestorePath
        $metadataObject.firestore.metadata_file = $overallMetadataRelativePath
    }

    if (-not [string]::IsNullOrWhiteSpace($AuthExportPath)) {
        $normalizedAuthPath = Get-NormalizedRelativeExportPath -Path $AuthExportPath
        $metadataObject.auth.path = $normalizedAuthPath
    }

    $metadataJson = $metadataObject | ConvertTo-Json -Depth 20

    if ($PSCmdlet.ShouldProcess($outputFullPath, "Write firebase export metadata")) {
        Set-Content -LiteralPath $outputFullPath -Value $metadataJson -Encoding UTF8
        Write-Output "Generated metadata file: $outputFullPath"
    }
}

function Invoke-NewFirebaseExportMetadataMain {
    [CmdletBinding()]
    param(
        [string]$FirestoreExportPath,
        [string]$AuthExportPath,
        [string]$TemplatePath = "firebase-export-metadata.template.json",
        [string]$OutputPath = "firebase-export-metadata.json"
    )

    try {
        New-FirebaseExportMetadataFile `
            -FirestoreExportPath $FirestoreExportPath `
            -AuthExportPath $AuthExportPath `
            -TemplatePath $TemplatePath `
            -OutputPath $OutputPath
    }
    catch {
        Write-Error $_.Exception.Message
        exit 1
    }
}

if ($MyInvocation.InvocationName -ne ".") {
    Invoke-NewFirebaseExportMetadataMain `
        -FirestoreExportPath $FirestoreExportPath `
        -AuthExportPath $AuthExportPath `
        -TemplatePath $TemplatePath `
        -OutputPath $OutputPath
}
