# RustDesk Free Citrix Alternative

Windows PowerShell 5 automation that installs and launches RustDesk as a free, no-account remote-support practice tool for NOC engineering workflows.

## What This Is

Citrix and RustDesk are not equivalent enterprise platforms. This project packages the practical free alternative that was selected for learning the remote-support side of Citrix-like work:

- attended remote desktop support
- reconnect and session troubleshooting
- file transfer practice
- permissions and user-consent awareness
- explaining actions while supporting a user

It does not replace Citrix administration topics such as Delivery Controllers, StoreFront, VDAs, machine catalogs, delivery groups, profiles, policy, licensing, or enterprise monitoring.

## Main Script

```powershell
C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Invoke-CitrixFreeLearningPlan.ps1
```

The script:

- verifies official RustDesk and GitHub release sources
- downloads the current Windows x86_64 RustDesk release from GitHub
- installs it to the current user's LocalAppData
- launches RustDesk
- verifies a live RustDesk process
- writes a ready report and JSON proof file

## Verification

```powershell
C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Test-RustDeskFreeCitrixAlternative.ps1
```

The verifier parses the main script with Windows PowerShell 5, runs it, checks the generated proof JSON, and confirms RustDesk is running.

## Packaged Artifacts

- `Invoke-CitrixFreeLearningPlan.ps1` is the runnable automation script.
- `artifacts/current-proof/` contains the most recent RustDesk readiness proof copied from the original workspace.
- `artifacts/previous-citrix-plan/` preserves the earlier Citrix learning-plan output for context.

## Notes

The original workspace files were copied here instead of moved so the previously shared script path remains valid.
