# Firebase Export Scripts (Firestore + Auth)

This repository contains PowerShell scripts to export Firebase Authentication users, export Firestore data, and optionally generate `firebase-export-metadata.json` from a template.

The original goal is exporting data for local Firebase emulator use. So, the default values are based on the emulator.

## Prerequisites

- PowerShell 7+
- Firebase CLI (`firebase`) installed and authenticated
- Google Cloud CLI (`gcloud`) installed and authenticated
- Access permissions for:
  - Firebase Auth export
  - Firestore export
  - GCS read/write for export bucket

## Repository Structure

```text
.
├─ Export-FirebaseAuth.ps1
├─ Export-FirestoreDocuments.ps1
├─ Import-FirestoreDocuments.ps1
├─ Invoke-FirebaseExportFromConfig.ps1
├─ New-FirebaseExportMetadata.ps1
├─ firebase-export.config.example.json
└─ firebase-export-metadata.template.json
```

## Script Help

All scripts include PowerShell comment-based help. You can inspect docs directly with:

```powershell
Get-Help .\Export-FirebaseAuth.ps1 -Detailed
Get-Help .\Export-FirestoreDocuments.ps1 -Detailed
Get-Help .\Import-FirestoreDocuments.ps1 -Detailed
Get-Help .\Invoke-FirebaseExportFromConfig.ps1 -Detailed
Get-Help .\New-FirebaseExportMetadata.ps1 -Detailed
```

## Scripts

### `Invoke-FirebaseExportFromConfig.ps1`

Export Auth and Firestore in one command driven by a JSON config file.

```powershell
pwsh .\Invoke-FirebaseExportFromConfig.ps1 `
  -ConfigPath .\firebase-export.config.json
```

| Parameter | Required | Default | Description |
| --- | --- | --- | --- |
| `ConfigPath` | No | `.\firebase-export.config.json` | Path to the JSON config file. |

Important behaviors:

- Passes optional `AuthExport` and `FirestoreExport` fields through to child scripts.

### `Export-FirebaseAuth.ps1`

Export Firebase Authentication users into a local JSON file for backup or emulator seeding.

```powershell
pwsh .\Export-FirebaseAuth.ps1 `
  -ProjectId "your-project-id" `
  -OutputDir ".\auth_export" `
  -AccountsFileName "accounts.json"
```

| Parameter | Required | Default | Description |
| --- | --- | --- | --- |
| `ProjectId` | Yes | N/A | Firebase project ID to export users from. |
| `OutputDir` | No | `.` | Local folder where the accounts file is written. |
| `AccountsFileName` | No | `accounts.json` | Output file name for exported users. |

Important behaviors:

- Requires `firebase` CLI in `PATH`.
- Creates `OutputDir` if it does not exist.
- Fails when Firebase CLI returns a non-zero exit code.
- Passwords are hashed so password won't work if you are using another environment.

### `Export-FirestoreDocuments.ps1`

Run Firestore managed export to GCS, then download that export locally with recursive folder structure preserved.

```powershell
pwsh .\Export-FirestoreDocuments.ps1 `
  -ProjectId "your-project-id" `
  -Bucket "your-backup-bucket" `
  -ExportPrefix "firestore-nightly" `
  -OutputDir ".\firestore_export"
```

| Parameter | Required | Default | Description |
| --- | --- | --- | --- |
| `ProjectId` | Yes | N/A | Firebase/GCP project ID. |
| `Bucket` | Yes | N/A | GCS bucket name or `gs://...` bucket URI. |
| `ExportPrefix` | No | `firestore-export-<timestamp>` | Export folder prefix under the bucket. |
| `OutputDir` | No | `.\firestore-backups` | Local base folder for downloaded export data. |
| `CollectionIds` | No | N/A | Optional collection ID list to export specified collections. Leave it blank to export all. |
| `Database` | No | `(default)` | Firestore database name. |

Important behaviors:

- Requires `gcloud` CLI in `PATH`.
- If `Bucket` is plain name, it is normalized to `gs://<bucket>`.

### `Import-FirestoreDocuments.ps1`

Import Firestore export data into a target Firestore database.

```powershell
pwsh .\Import-FirestoreDocuments.ps1 `
  -ProjectId "your-project-id" `
  -Source ".\firestore_export\firestore-export-20260305-003850" `
  -Database "(default)" `
  -UploadUri "gs://your-backup-bucket/firestore-imports"
```

| Parameter | Required | Default | Description |
| --- | --- | --- | --- |
| `ProjectId` | Yes | N/A | Firebase/GCP project ID. |
| `Source` | Yes | N/A | Firestore export location (`gs://...` URI or local folder path). |
| `Database` | Yes | N/A | Target Firestore database ID. |
| `UploadUri` | No* | N/A | Staging GCS URI used when `Source` is a local path. |
| `CollectionIds` | No | N/A | Optional collection IDs to import. |
| `Async` | No | `false` | Submit import asynchronously. |

- \* UploadUri is required when Source is a local folder path.

### `New-FirebaseExportMetadata.ps1`

Generate `firebase-export-metadata.json` from template for local Firebase emulator import.

```powershell
pwsh .\New-FirebaseExportMetadata.ps1 `
  -FirestoreExportPath "firestore_export" `
  -AuthExportPath "auth_export"
```

| Parameter | Required | Default | Description |
| --- | --- | --- | --- |
| `FirestoreExportPath` | No | N/A | Relative path to Firestore export folder. |
| `AuthExportPath` | No | N/A | Relative path to Auth export folder. |
| `TemplatePath` | No | `firebase-export-metadata.template.json` | Input template JSON file. |
| `OutputPath` | No | `firebase-export-metadata.json` | Generated metadata output file. |

Important behaviors:

- Paths are treated as relative to the script directory and normalized without `.\`.
- If `FirestoreExportPath` is provided, script finds exactly one `*.overall_export_metadata` recursively under that path.
- If `FirestoreExportPath` or `AuthExportPath` is omitted, that corresponding template property is left unchanged.

## Troubleshooting

- `Required command 'firebase' not found in PATH.`
  - Install Firebase CLI and restart shell.
- `Required command 'gcloud' not found in PATH.`
  - Install gcloud CLI and restart shell.
- Firestore export failures:
  - Confirm project ID, bucket, IAM permissions, and authenticated account.
- Metadata generation failures:
  - Ensure `FirestoreExportPath` exists relative to script directory.
  - Ensure exactly one `*.overall_export_metadata` exists under that path.

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE) for details.
