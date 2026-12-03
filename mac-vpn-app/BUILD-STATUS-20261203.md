# SAT desktop polish — 3 December 2026

Mac 4.0.2 and Windows 3.0.2 replace the oversized connection canvas with a compact status/control panel, visible device/network details, persistent traffic/session cards and account email. Controls stay in place during transitions, become disabled while an operation runs and respect Reduce Motion. The minimum Windows connection window fits without scrolling. Mac navigation labels stay on one line.

SAT now discards delayed account/profile/avatar/PIN results after identity changes. Connection diagnostics cannot overwrite a subsequent disconnect. Refreshes coalesce, rejected PIN IPC allows a clear retry, and sign-out no longer silently ignores configuration-removal errors. Mac setup rolls back a newly created registration if installation is cancelled; existing registration/key data survives reconfiguration, and helper errors remain visible.

Local checks: Windows and Linux isolated real Electron journeys, device authorisation, rejected-PIN/stale-renderer scenarios and eight targeted session/traffic checks pass. Full unit command: 17 passing; the same two pre-existing Browser/SAT byte-parity checks fail. Browser shared files were not overwritten.

Native Mac 4.0.2 build 57 passed universal Intel/Apple Silicon compilation, signature/plist checks, actual titlebar clicks, lifecycle, automatic PIN and every screenshot on macos-15-intel. Windows 3.0.2 build 15 passed its native installer/PE helper build and packaged-source verification. The previous Intel screenshot run exposed a Metal Canvas assertion; the released traffic graph uses a native vector Shape and the full screenshot suite now passes. Tests use synthetic accounts, in-memory tunnels and a loopback SSH fixture; no live account login, VPN connection, device/role changes or Discord actions.


- Mac CI: https://github.com/Charlielivsey/HorizonNetwork/actions/runs/47144311251
- Windows CI: https://github.com/Charlielivsey/HorizonNetwork/actions/runs/47140481774
- Mac ZIP SHA-256: `4385345e10e379076d1dbf0504cbc77fb3b3ad250e28d54d5aceeef0e1a814f7`
- Windows installer SHA-256: `fc8b4ede9c2ca02c932e57c5cb3a1d3eb48b330d3c7b5b7721ed3aa97bff83b6`

Publication updates only the two Downloads records in source/runtime and both Mac updater ZIP aliases. Windows backup: `/var/backups/hn-sat-windows-polish-20261203T155552Z`; Mac backup: `/var/backups/hn-sat-polish-release-20261203T160248Z`. Guarded scripts refuse prior-version mismatches and retain preimages. Reports, binary/source verification, previews and source snapshot: `/tmp/hn-sat-polish-release`. No service restart or backend/data changes.

The Windows CI release itself succeeded, but its record commit conflicted with another build's record during rebase. The verified build-15 manifest is explicitly retained in the release branch/publication. Build 55 on the original ARM runner remained queued; do not replace build 57 with that older result if it subsequently finishes.

Public HTTPS feed versions, full downloads and 206 byte-range responses were verified against both release digests. Other app/browser feed records match the pre-release capture. Both Mac updater aliases exactly match the verified ZIP.
