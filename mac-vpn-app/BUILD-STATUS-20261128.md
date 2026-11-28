# SAT native releases — 28 November 2026

Published Mac **4.0.0 build 50** and Windows **3.0.0 build 11** to the live Downloads feed. Existing Mac installations also receive the same verified ZIP through SAT’s original authenticated updater endpoint.

- Mac CI: https://github.com/Charlielivsey/HorizonNetwork/actions/runs/46177199420
- Windows CI: https://github.com/Charlielivsey/HorizonNetwork/actions/runs/46176591044
- Mac download: https://downloads.hngroup.org.uk/download/secure-network-mac
- Windows download: https://downloads.hngroup.org.uk/download/secure-network-windows

Mac compiled for Apple Silicon and Intel, passed codesign/Info.plist checks, real AppKit lifecycle/navigation/PIN/traffic checks and every required native screenshot. Native validation caught a leftover setup-artwork reference and a real drawer-close race; the setup uses the new shield and navigation now closes the drawer synchronously with the selected action. The release ZIP’s bundle identity/version/build, both CPU architectures and bundled helper/font/product icon/current wordmarks were independently verified.

Windows built on the native Windows runner with Node 24, including the standalone password-only SSH executable and NSIS installer. The complete installer SHA-256 matches the release record. Its archive was extracted without running the installer: eleven UI/main-process files match tested source after standard Windows CRLF normalization, version/build match the feed and the bundled SSH helper is a native PE executable.

Existing isolated Windows/Linux desktop journeys, device approval and ten targeted traffic/SSH/update tests pass. The broader unit command still has two pre-existing Browser/SAT byte-parity failures; those shared files match their original HEAD bytes and were not overwritten.

The six-file runtime/source publication is backed up at `/var/backups/hn-sat-native-release-20261128T184518Z`. Only the two Downloads release records and Mac updater ZIP aliases were replaced. Other app releases, local configuration formats, devices, keys, Auth protocols, permissions and updater routes remain intact. No application restart or production sign-in was used. Public feed records, complete download hashes and 16-byte range requests are checked after publication. Local release/check reports are under `/tmp/hn-sat-native-release`.
