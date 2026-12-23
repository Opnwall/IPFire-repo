# Core 207 validation

Target: IPFire 2.29 Core Update 207, Linux x86_64. Thirteen community packages remain; `lang`, `reports` and `backup` have been retired from the current source tree, catalog and downloadable package set.

## Language compatibility

The native `/var/ipfire/lang.pl` on the Core 207 test device uses GNU gettext and exposes regional language identifiers such as `zh-CN` and `zh-TW`. The saved setting may include an encoding, such as `zh_CN.UTF-8`.

Plugin compatibility loaders normalize region, encoding and language aliases before selecting their own resources. The native gettext loader and system `ipfire.mo` catalogues are preserved. EasyTier and Captive Portal also normalize settings they read directly. DNS Firewall names and descriptions have plugin-owned Simplified/Traditional translations when the system catalogue does not provide them.

On the Core 207 device, 221 isolated checks passed: Perl syntax, translation resources and CGI output, including expected visible plugin labels and the native DDNS page. Language cases: `en_US`, `en_US.UTF-8`, `zh_CN`, `zh_CN.UTF-8`, `zh_TW`, `zh_TW.UTF-8`, `zh` and `tw`. The repeatable checker is `tools/check-core207-ui.py`; it operates on a private staging tree at `/root/core207-plugin-validation`.

The official Core 207 source was read from `https://git.ipfire.org/pub/git/ipfire-2.x.git`, branch `core207`, commit `6d60136aa2059622281cc313a4e4c027f66c7fb4`. Its native `dnsbl.cgi` and `update-rpzs` are unchanged from the Core 206 branch, so the extension's existing merge baseline remains applicable. The installer still refuses a restoration baseline from another Core version; a legacy marker is migrated only when both files exactly match the official Core 207 SHA256 digests. Four isolated baseline cases (206, 207, unmarked, and corrupted) passed.

## Programs

Official stable-release metadata and download provenance are recorded in `UPSTREAM-VERSIONS.json`. Updated downloads were checked against published GitHub asset SHA256 digests or the official Tailscale SHA256 file. Linux x86_64 ELF headers and executable version output were checked on the device.

| Program | Stable version |
| --- | --- |
| AdGuard Home | 1.0.3 |
| Lucky | 3.5.0 |
| Mihomo | 1.19.35 |
| sing-box | 1.14.10 |
| Syncthing | 2.2.0 |
| Tailscale / tailscaled | 1.106.6 |
| EasyTier core / CLI | 2.6.4 (already latest) |
| Speedtest Go | 1.8.3 (already latest) |
| ttyd | 1.7.7 (already latest) |
| ZeroTier daemon / CLI | 1.16.2 (already latest) |
| MetaCubeXD dashboard | 1.281.1 |

Mihomo and sing-box accepted their bundled configurations. AdGuard Home, Lucky and Syncthing successfully started and served HTTP in private network namespaces with only loopback enabled. These tests did not alter live routes, bind live service ports or replace existing service configurations. Lucky version reporting now uses `-info`; Speedtest's displayed engine version matches its bundled engine.

The DDNS patch was reversed and reapplied on private copies of the installed Core 207 Python files and passed Python compilation. No provider API writes were performed.

## Packaging and limits

Twenty-eight shell syntax checks and five repository-client test groups passed. Every one of the thirteen archives was checked for its named package root, version, SHA256 and all manifest entries. Repository-client tests cover Core 207 acceptance, rejection of other Core versions and architectures, and persistent custom repository URL selection.

A complete installation/uninstallation cycle, reboot, all possible form actions and long-running production traffic were not repeated for every plugin. Live Captive Portal authentication/coupon redemption and full RPZ batch transfers were not exercised. Existing installed copies of retired plugins are not automatically uninstalled, and their saved data is not deleted by this repository migration.
