# SAT titlebar and PIN release — 28 November 2026

Mac **4.0.1 build 52** and Windows **3.0.1 build 13** replace the earlier 4.0.0/3.0.0 builds. Navigation is integrated directly into the top bar, the second row/drawer and Quick connect action are removed, and the smaller Mac PIN prompt verifies automatically on the sixth digit with clear checking/retry feedback.

- Mac CI: https://github.com/Charlielivsey/HorizonNetwork/actions/runs/46178960951
- Windows CI: https://github.com/Charlielivsey/HorizonNetwork/actions/runs/46178960863
- Mac: https://downloads.hngroup.org.uk/download/secure-network-mac
- Windows: https://downloads.hngroup.org.uk/download/secure-network-windows

Native Mac checks compile both Intel and Apple Silicon, verify codesign/plist, use actual mouse events against measured native titlebar controls at 880px, and verify automatic sixth-digit submission from both PIN entry points. The geometry probes are test-only, non-interactive views; production has none. All native screenshots pass and the actual titlebar/PIN images were inspected. The ZIP bundle identity, architectures and resources are independently validated before publication.

The Windows build includes the native PE SSH helper. Isolated real Windows and Linux desktop journeys pass topbar navigation, 900px layout, absent Quick connect, PIN retry/automatic verification, SSH, updates and sign-out. The Windows installer is extracted without execution to verify source content (normal CRLF conversion), version/build and bundled SSH helper.

Exactly six runtime/source release files are backed up at `/var/backups/hn-sat-toolbar-release-20261128T190704Z`: two Downloads records in source/runtime and the two Mac ZIP aliases, including the authenticated SAT updater. No service restart, production sign-in, key/device/role/account change or other app release change is required. The public feed cache refreshes naturally; complete HTTPS downloads and 16-byte range requests are verified against release digests. Reports and snapshots are under `/tmp/hn-sat-toolbar-release`.

The broader unit suite’s two pre-existing Browser/SAT byte-parity failures remain unrelated; those shared files were not overwritten.
