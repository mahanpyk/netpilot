# NetPilot Desktop — Handoff

> **Keep this file current.** Any agent or developer that changes architecture, file layout, native contracts, models, or capabilities must update this document in the same change. See [`AGENTS.md`](AGENTS.md).

This is an operational handoff, not a commit log. Keep contracts, decisions,
verified state, remaining gates, and the shortest path to reproduce a failure
here. Consolidate routine fixes into milestones; use Git history for details.
The original `AGENTS.md` says Windows is deferred, but the user's later
explicit Windows parity request superseded that scope note for this branch.

## Current state and next gate (2026-12-04)

- Rules can contain a named group of domains and IPv4 addresses with one
  selected network. Use **Add group** to paste or edit a list, then expand the
  group to view each destination and its own toggle. The Apps tab is deferred
  and the Flutter app does not load or apply per-app rules. Its previous
  implementation remains in source for future work.
- Destination-rule Import / Export is published in `v1.0.1-test.6`
  (app `1.0.1+5`). Settings → Site transfer
  has native JSON open/save dialogs, an import preview with explicit
  mapping from each source network to a local active interface, duplicate
  skipping, and an opt-in to enable imported rules (paused by default).
  Local verification: 86 Flutter tests, analyzer, and unsigned macOS Debug
  Xcode build pass. Real transfer between two devices and Windows native
  dialogs have not been exercised. See Persistence for the portable contract.
- **Stable-release decision:** The owner chose to defer a stable GitHub Release
  until Windows has passed live testing. Do not create a stable tag from the
  current source. The latest published prerelease is
  [`v1.0.1-test.6`](https://github.com/mahanpyk/netpilot/releases/tag/v1.0.1-test.6)
  (app `1.0.1+5`), built by successful CI run `42338038278` from tag commit
  `2b600ef`. It adds Settings site-rule transfer to the macOS menu bar and
  routing-mode work. All six assets and package checksums were verified;
  the downloaded DMG app passed strict code-signature verification and
  reports the expected app version. The current
  tag workflow always publishes a prerelease, and Windows CI embeds an
  ephemeral test-signed WFP driver. Before a stable tag: complete
  `windows/IntegrationTests/WFP_GATE.md` on Windows 11 and Windows 10, cover
  installer upgrade/repair/rollback/uninstall, choose a Microsoft-signed driver
  distribution path for ordinary Windows installations, add a stable branch to
  the release workflow that rejects test-signed assets, finalize version and
  changelog, run both platform gates, then commit on `develop`, merge into
  `main`, tag the `main` commit, push, and verify published assets. Keep the
  accepted macOS Rules-only/Apple Development signing limitation explicit in
  release notes unless distribution signing changes.
- macOS menu-bar lifecycle, Launch at login, and persisted System Default /
  Custom Routing are implemented and tested in a locally signed Rules-only
  build installed at `/Applications/NetPilot.app`. Closing the window leaves
  the process running; full Quit exits it. The login switch registered and
  unregistered the main app, then was left **off**. The mode was left **Custom**.
  A saved rule for `185.24.138.10` used `en8` in Custom, fell back to the
  default `en0` in System Default, and returned to `en8` after restoring
  Custom. The helper was repaired from the final installed build and reports
  enabled. Live menu-item selection itself was not accessible through the UI
  automation surface; the native event path and controller have tests.
- A user reported that the status icon was absent even after expanding Hidden
  Bar on this Mac. A launched-app XCTest reproduced it: `NSApp.delegate` was
  `AppDelegate`, but `statusItem` was nil. The old launch callback called
  `super.applicationDidFinishLaunching`, although the current FlutterAppDelegate
  does not implement this optional callback, causing an Objective-C
  `NSInvalidArgumentException` before status-item setup. Setup now runs from
  `awakeFromNib` and idempotently from the launch callback; the invalid `super`
  call is removed. The status item loads the bundled NetPilot
  `AppIcon.icns` at 18×18, uses a stable autosave name, explicitly sets visible,
  and logs `[NetPilot] Menu bar item installed: visible=…, icon=…` or button
  creation failure. The launched-app and item-configuration native tests pass.
  A signed DMG run from its mounted volume showed the green icon in the actual
  menu bar, confirmed by a user screenshot. The final no-exception build was
  installed at `/Applications/NetPilot.app`, launched from that path, passed
  strict code-signature verification, and the user confirmed its green menu bar
  icon remained visible.
- System Default attempts hosts and route cleanup independently and reports
  either failure. A paused app proxy resumes automatically only when its
  configuration had no unapplied edits; otherwise it remains pending for
  explicit Apply & Restart. Corrupt mode preferences default to Custom; writes
  replace the JSON atomically. Quit waits for in-flight mode changes with a
  bounded native timeout.
- `flutter analyze --no-pub`, all **72 Flutter tests**, **35 Xcode tests**,
  signed Rules-only packaging, strict signature verification, and on-device
  route switching pass. Build a local Rules-only DMG with
  `NETPILOT_SIGNING_IDENTITY=<local-Apple-Development-identity> macos/scripts/package_routes_test.sh`.
  The local delivered DMG is in `dist/`; it is Apple Development signed and
  unnotarized. `flutter build macos --debug` still needs a provisioning profile
  for Runner / Transparent Proxy entitlements; the Rules-only packaging script
  removes the unavailable extension. The released `v1.0.1-test.4` assets have
  not changed; commit/tag/CI publication remain separate work.

- Release `v1.0.1-test.4` fixes macOS DNS/save hangs and adds optional managed LAN
  hostname mappings. DNS uses the selected interface asynchronously with a
  six-second deadline; helper waits run off the main thread. The rule editor
  can snapshot one private LAN answer or accept an explicit IPv4, then
  reconcile it through the signed helper before scanning. App version `1.0.1+3`
  is published in the [test.4 prerelease](https://github.com/mahanpyk/netpilot/releases/tag/v1.0.1-test.4)
  from `935d5c9`. Both platform builds and publication passed in
  [run 39022163155](https://github.com/mahanpyk/netpilot/actions/runs/39022163155).
  Upgrade/repair the macOS helper for the new hostname-mapping API; end-to-end
  browser access with the upgraded helper remains a live acceptance step.

- Previous prerelease [`v1.0.1-test.3`](https://github.com/mahanpyk/netpilot/releases/tag/v1.0.1-test.3)
  published macOS and Windows test assets from `75a5665`. Later documentation
  and release-workflow commits can advance `develop`/`main` without changing
  the tagged assets. The repository's former
  `mahanpyk/netpilot_desktop` URL redirects to `mahanpyk/netpilot`.
  The previous Rules-only DMG was exercised on a company Mac; this release
  contains the route verification and browser reconnect work prompted by
  that test.

- Previous release [run 36190902897](https://github.com/mahanpyk/netpilot/actions/runs/36190902897)
  passed macOS analyze/tests and signed Rules-only DMG packaging, plus Windows
  Flutter analyze/tests, Release app and native service build, CTest, WDK
  driver build, Inf2Cat, test signing, WiX MSI/Burn, portable ZIP, and asset
  publication. This is a **build gate**, not evidence that
  driver installation or routing works on a live Windows machine.
- The release and `NetPilot-windows-x64-test` Actions artifact contain
  `NetPilotSetup.exe`, `NetPilot.msi`, the portable ZIP, and
  `NetPilotDriverTest.cer`. The Actions artifact expires after 14 days;
  release assets do not. Each CI run creates a new signing certificate; use
  the `.cer`
  from the same artifact as its installer. See `windows/README.md` for Test Mode
  and certificate trust steps. Use a disposable Windows VM or test machine;
  this is not a production release.
- **Next:** run `windows/IntegrationTests/WFP_GATE.md` on a snapshot-backed
  Windows 11 x64 VM with two real/bridged adapters. Begin with install, service
  and driver status, exact App ID, and TCP/UDP egress. Continue to QUIC,
  block/fallback, coexistence with destination rules, restart, and lifecycle
  tests. Repeat acceptance on physical Windows 10/11. Fix failures before
  calling Windows parity complete.
- Windows destination reconciliation now returns the same route-check and
  browser-reconnect fields as macOS. The LocalSystem service checks the exact
  CIDR in the kernel table and the effective adapter/gateway, repairs a stale
  inventory entry, and reports a failed check instead of claiming Applied.
  On changed destinations it restarts only a session-local Chromium network
  service identified by a known browser executable and WMI command-line
  marker. TCP peers are matched to changed CIDRs; Windows does not expose
  remote UDP peers through GetExtendedUdpTable, so an active Chromium
  network service with a UDP socket is restarted on any destination change to
  refresh QUIC. The modified Windows C++ files pass cross-target syntax
  checks but still need the live VM gate, including browser HTTP/2 and QUIC
  switch tests.
- macOS per-app System Extension still needs a Team/profile with Network
  Extension entitlement and signed live testing. Unsigned build/unit tests are
  not a substitute for that gate.

### macOS on-device check (2026-09-21)

- Two local Debug bundles were launched: the older `build/macos/Build/Products/Debug`
  app (Rules/Networks/Settings) reports the route helper enabled; the newer
  Xcode DerivedData Debug app (with Apps tab) reports **Helper not registered**,
  **System Extension setup required**, and **Proxy: unconfigured**. Their
  shared app-rule JSON currently contains zero rules, so no app flow was
  available to exercise. The old helper is running under launchd, but its
  registration does not make the newer app's helper registered.
- `systemextensionsctl list` contains no NetPilot extension. Both local bundles
  and the newer embedded Transparent Proxy have ad-hoc signatures with no Team
  ID; strict signature verification of the newer bundle/extension fails. An
  older Apple Development certificate expired on 2026-08-22, but two valid
  signing identities are now present. The new identity `9F0BA42C…` expires on
  2027-09-21 and passed a local `codesign --verify --strict` check, including
  import from an isolated P12. None of the installed
  provisioning profiles is for NetPilot or carries the required Network
  Extension/System Extension entitlements. Rebuild and sign Runner, helper, and
  extension with the same Team and the required approved profile before trying
  activation. Do not interpret an unsigned Debug build as a per-app test build.
- Wi-Fi `en0` was subsequently connected alongside Ethernet `en8` and VPN
  `utun6`. The per-app feature intentionally accepts physical Wi-Fi/Ethernet,
  not VPN interfaces. After a signed install, confirm extension and proxy
  status first, then add a signed test app and verify TCP/UDP/QUIC egress.
- A clean build after connecting Wi-Fi found both physical interfaces. Xcode
  could not sign the Runner or extension: Xcode reports `No Account for Team`
  and no development provisioning profiles for either NetPilot bundle ID.
  The two old Debug `.app` bundles were removed; one newly compiled unsigned
  app remains at `build/macos/Build/Products/Debug/netpilot_desktop.app` and
  runs. In this app's UI, Rules has no saved rules, Settings reports `Helper
  not registered`, and Networks lists both `en0` and `en8`. Unsigned builds
  now return `extensionStatus=signingRequired` with an
  actionable message and cannot attempt activation or Apply & Restart. `flutter
  analyze`, all 33 Flutter tests, and an unsigned Xcode Debug build pass.
- Live checks of `ip.sheltertm.com` through `en8`, `en0`, and default VPN
  return three distinct public addresses; the page's inline and same-origin
  JavaScript fetch this shared hostname. `HttpDependencyScanner` discovers
  `ip.sheltertm.com` and `user.sheltertm.com` from the panel3 page. Browser IP
  display will follow the route for `ip.sheltertm.com`, not merely the route for
  `panel3.sheltertm.com`. Because panel2 uses the same IP endpoint, its IP
  display cannot differ from panel3 in the same browser on a single global
  destination-route table. Per-app routing could differentiate *separate apps*
  once the signed extension is operational.
- `macos/scripts/package_routes_test.sh` produces an internal, universal
  Rules-only DMG. It removes the Transparent Proxy system extension, signs the
  Runner and universal route helper with the same local Apple Development
  identity, and verifies the bundle before packaging. The helper now restricts
  XPC clients to `com.netpilot.netpilotDesktop` signed by its own Team ID.
  This package is intentionally not a public release. The owner has installed
  a previous Rules-only DMG on a second Mac after approving it in Privacy &
  Security, and accepts that manual approval for internal tests. Developer ID
  Application signing and notarization remain future distribution improvements,
  not a prerequisite for the accepted internal workflow. The Rules-only UI
  reports App Routing unavailable.
- `.github/workflows/release.yml` is the tag-triggered test-release gate.
  `vMAJOR.MINOR.PATCH[-suffix]` tags run the existing Windows build as a reusable
  workflow plus macOS analyze/tests and a signed Rules-only DMG build. Only
  after both jobs succeed does it publish a GitHub prerelease with both
  platforms' assets and SHA-256 checksums. The macOS job needs repository
  secrets `MACOS_CERT_P12_BASE64` and `MACOS_CERT_P12_PASSWORD`; without them
  it fails closed. Both repository secrets were added on 2026-09-21 using a
  P12 containing only the verified `9F0BA42C…` identity; an isolated keychain
  import and test signature passed before upload. The temporary local P12 and
  password were deleted. The workflow successfully published
  `v1.0.1-test.3`. Its publish job checks out full tag history and runs
  `.github/scripts/generate_release_notes.py` to include the matching curated
  `CHANGELOG.md` version section and group commits since the preceding reachable
  version tag into release notes; a rerun also updates
  the existing prerelease body. The Windows driver remains ephemeral
  test-signed, with its matching public certificate included in each prerelease.
  Root `CHANGELOG.md` is the curated per-version summary, including release
  availability. Keep its Unreleased section current for user-visible changes;
  GitHub release notes use that section at tag time, followed by commit links.

## Product goal

NetPilot helps developers who are connected to **Wi‑Fi (internet)** and **company LAN (intranet)** at the same time. Default macOS service order may send all traffic via Wi‑Fi, so intranet hosts become unreachable. NetPilot lets the user:

1. See currently active network interfaces.
2. Define destination rules (hostname / URL / IP / CIDR) or named groups of
   domains and IPv4 addresses.
3. Force those destinations out the chosen LAN interface via specific routes — without flipping service order.

## Scope (MVP / v1)

| In scope | Out of scope (for now) |
|---|---|
| macOS 14+, Windows 10 22H2/11 x64 | Linux, Windows ARM64 |
| IPv4 | IPv6 |
| Hostname, URL (hostname only), IPv4, CIDR | URL path-based routing |
| Route reconcile via privileged helper | TLS MITM / HTTPS path inspection |
| Local destination rule and group persistence | Cloud sync / accounts |
| Hostname and IPv4 groups | Per-app routing, ICMP, raw IP, TLS inspection |
| Desktop UI and macOS menu bar controls | Menu-bar-only UI |

## Architecture overview

```text
Flutter UI
  → NetPilotController / DestinationParser / DependencyScanner / RouteReconciler
  → MethodChannel + EventChannel
       → NetworkInventoryService (SystemConfiguration)
       → HelperXPCClient → NetPilotHelper (SMAppService / NSXPC)
            → /sbin/route (fixed argv only)
```

```text
Deferred App Routing implementation → AppRoutingController → appRouting Method/Event channels
  → AppInspector (code-signing integration gate)
  → OSSystemExtensionManager + NETransparentProxyManager
  → NetPilotTransparentProxy.systemextension
       → exact signing identifier + Team ID match
       → NWConnection with requiredInterface (TCP/UDP opaque relay)
```

```text
Windows Flutter Runner (unelevated)
  → Method/Event channels
  → GetAdaptersAddresses / DnsQueryEx / NotifyIpInterfaceChange
  → versioned length-prefixed named pipe (strict ACL + client path check)
  → NetPilotService.exe (LocalSystem)
       → CreateIpForwardEntry2 / DeleteIpForwardEntry2
       → transactional WFP policy at ALE_CONNECT_REDIRECT_V4
       → TCP/UDP loopback relay using IP_UNICAST_IF
  → NetPilotWfp.sys callout driver (test-signed during development)
```

```mermaid
flowchart LR
    FlutterUI[Flutter UI] --> RuleController[NetPilotController]
    RuleController --> DestinationResolver[DestinationParser + resolveHost]
    RuleController --> DependencyScanner[Static HTML + JavaScript dependency scan]
    RuleController --> PlatformBridge[NetworkPlatform]
    PlatformBridge --> NetworkInventory[NetworkInventoryService]
    PlatformBridge --> XPCClient[HelperXPCClient]
    XPCClient --> PrivilegedHelper[NetPilotHelper]
    PrivilegedHelper --> RouteTable[macOS route table]
```

## Repository map

```text
netpilot_desktop/
├── .github/
│   ├── scripts/generate_release_notes.py
│   └── workflows/release.yml
├── AGENTS.md
├── HANDOFF.md
├── CHANGELOG.md
├── LICENSE
├── README.md
├── pubspec.yaml
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── netpilot_app.dart
│   │   └── theme.dart
│   ├── core/
│   │   ├── models/
│   │   │   ├── app_routing_rule.dart
│   │   │   ├── network_interface_info.dart
│   │   │   └── routing_rule.dart
│   │   ├── platform/
│   │   │   ├── app_routing_platform.dart
│   │   │   └── network_platform.dart
│   │   └── utils/
│   │       ├── destination_parser.dart
│   │       ├── dependency_scanner.dart
│   │       └── route_reconciler.dart
│   └── features/
│       ├── home/
│       │   └── home_page.dart
│       ├── app_routing/
│       │   ├── data/app_rules_repository.dart
│       │   ├── domain/app_routing_controller.dart
│       │   └── presentation/apps_view.dart
│       ├── network_interfaces/
│       │   └── presentation/interface_card.dart
│       └── routing_rules/
│           ├── data/
│           │   ├── rules_repository.dart
│           │   ├── rules_transfer.dart
│           │   ├── rules_transfer_file.dart
│           │   └── routing_mode_repository.dart
│           ├── domain/netpilot_controller.dart
│           ├── domain/routing_mode.dart
│           └── presentation/
│               ├── rule_editor_sheet.dart
│               ├── rule_tile.dart
│               └── rules_transfer_actions.dart
├── test/
│   ├── destination_parser_test.dart
│   ├── dependency_scanner_test.dart
│   ├── route_reconciler_test.dart
│   ├── routing_rule_test.dart
│   ├── netpilot_controller_test.dart
│   ├── host_mappings_test.dart
│   ├── routing_mode_test.dart
│   ├── rule_editor_sheet_test.dart
│   ├── rules_transfer_test.dart
│   ├── rules_transfer_file_test.dart
│   ├── rules_transfer_actions_test.dart
│   └── widget_test.dart
└── macos/
    ├── Runner/Assets.xcassets/AppIcon.appiconset/  # NetPilot routing icon
    ├── scripts/
    │   ├── embed_helper.sh          # Build-phase: compile + embed helper
    │   └── patch_pbxproj.py         # Sanity check for native file refs
    ├── NetPilotHelper/
    │   ├── main.swift
    │   ├── HelperDelegate.swift
    │   ├── Info.plist
    │   ├── NetPilotHelper.entitlements
    │   └── com.netpilot.netpilotDesktop.helper.plist
    ├── NetPilotTransparentProxy/   # System Extension target
    │   ├── TransparentProxyProvider.swift
    │   ├── FlowRelay.swift
    │   ├── AppIdentityResolver.swift
    │   ├── InterfaceResolver.swift
    │   ├── AppRoutingConfig.swift
    │   ├── main.swift
    │   ├── Info.plist
    │   └── NetPilotTransparentProxy.entitlements
    ├── IntegrationTests/APP_ROUTING.md  # signed real-Mac acceptance gate
    ├── Runner/
    │   ├── MainFlutterWindow.swift  # Registers NetPilotPlugin
    │   ├── NetPilotPlugin.swift
    │   ├── NetworkInventoryService.swift
    │   ├── HelperXPCClient.swift
    │   ├── AppInspector.swift
    │   ├── AppRoutingManager.swift
    │   ├── AppRoutingPlugin.swift
    │   ├── NetPilotShared/
    │   │   ├── NetPilotXPCProtocol.swift
    │   │   ├── RouteSpec.swift
    │   │   ├── ManagedHosts.swift   # validated owned block in /etc/hosts
    │   │   └── RouteManager.swift
    │   └── *entitlements            # App Sandbox OFF for MVP networking/helper
    └── RunnerTests/
        ├── AppRoutingConfigTests.swift
        ├── RunnerTests.swift
        ├── ManagedHostsTests.swift
        └── RouteManagerTests.swift
└── windows/
    ├── runner/                    # Flutter host + four native channels
    │   ├── netpilot_plugin.*
    │   ├── windows_network.*
    │   ├── windows_app_inspector.*
    │   └── service_client.*
    ├── native/
    │   ├── common/                # framed protocol, validation, WFP GUID/context
    │   ├── service/               # LocalSystem route/WFP/relay owner
    │   ├── driver/                # WFP callout source, INF, WDK project
    │   ├── maintenance/           # fixed install/repair/remove operations
    │   └── tests/                 # protocol/validation CTest
    ├── installer/                 # WiX v4 Burn bundle + MSI
    ├── scripts/                   # Test Mode, signing, build automation
    └── IntegrationTests/WFP_GATE.md
```

## Data models

### NetworkInterfaceInfo

| Field | Type | Notes |
|---|---|---|
| id | String | BSD name on macOS; adapter LUID string on Windows |
| nativeId | String | Stable BSD name or Windows adapter LUID |
| name | String | SC user-defined name |
| interfaceName | String | BSD name |
| kind | `wifi` \| `ethernet` \| `other` | Heuristic |
| ipv4Addresses | `List<String>` | |
| gateway | `String?` | |
| dnsServers | `List<String>` | |
| isDefaultRoute | bool | Primary IPv4 default |
| isActive | bool | Has IPv4 |

### DestinationKind

`hostname` | `url` | `ipv4` | `cidr`

URL → hostname only (path/query discarded). Parser checks URL scheme **before** CIDR slash.

### RoutingRule / DesiredRoute

See `lib/core/models/routing_rule.dart`. URL rules can own persisted
`RoutingSubRule` records containing a discovered hostname/IP, stable id,
enabled state, resolved IPv4 addresses, and route status. Sub-rules inherit the
parent interface and lifecycle. Desired routes carry `tag = netpilot:<ruleId>`;
sub-rule tags use `netpilot:<parentId>:sub:<subRuleId>`.

An optional `hostIpv4` stores a fixed hostname-to-IPv4 mapping for macOS;
legacy JSON defaults to null. The editor's LAN-hostname switch can populate
it from a single RFC1918 DNS answer, or accept an explicit override for missing
or incorrect DNS. Public DNS answers are not automatically pinned. Fixed
mappings survive DNS Refresh; edit the IP or clear it and save to resolve again.
Enabled private single-IP child hostnames inherit their mapped parent's hosts
lifecycle. Disabling/deleting a rule removes only NetPilot-owned entries;
matching manual hosts entries remain user-owned.

### AppRoutingRule

`AppRoutingRule` persistence is schema version 2 and includes `platform`.
macOS keeps app name/icon/path, bundle identifier, exact main/helper signing
identifiers and Team ID. Windows keeps canonical EXE path, exact WFP App ID,
optional Authenticode publisher diagnostics, signed state, and up to 200 reviewed
helper EXEs. Unsigned Win32 apps are intentionally path-only. Both platforms
store the stable native interface id, `block`/`fallback`, status, and last error.
Runtime flow/byte/error metrics are returned separately by the provider.

## Persistence

- App support dir / `netpilot_rules.json` via `path_provider`
- App support dir / `netpilot_app_rules.json` stores version 2 application
  routing state (`masterEnabled` plus platform identities and rules). Version 1
  macOS objects and a legacy bare rule list still load without manual migration.
- App support dir / `netpilot_routing_mode.json` stores schema version 1 and
  `routingMode` (`custom` or `systemDefault`). Missing or unknown values default
  to `custom` so old installs retain their routing behavior. Malformed JSON
  also defaults to `custom`; saves write a flushed temporary file in the same
  directory and rename it into place. This setting does not modify each rule's
  `enabled` state.
- The pending configuration hash is SHA-256 over canonical provider-relevant
  fields. The applied hash is mirrored in
  `NETransparentProxyManager.protocolConfiguration.providerConfiguration`.
- `FileRulesRepository` / `MemoryRulesRepository` (tests)
- Rule JSON now includes `subRules`, `dependencyScanStatus`, and
  `dependencyScanError`. Missing fields default to an empty/not-applicable scan,
  so existing rule files load without migration.
- A destination group uses `kind: group`, a rule label, and `subRules` for all
  members. It contributes no parent route. Domains use the selected network's
  DNS, literal IPv4 addresses produce `/32` routes, and both share the
  existing reconciliation and conflict checks. A group can contain up to 256
  distinct destinations. Editing retains member IDs and toggles for matching
  entries. Existing hostname or IPv4 rules with sub-rules and no LAN mapping
  can be edited as groups, with the original destination included in the edit
  list. URL dependency scans retain their existing behavior. Rule saves are
  serialized and replace the on-disk JSON atomically.
- `path_provider_foundation` 2.6.0 uses Dart native assets/FFI on macOS;
  it no longer registers a Flutter plugin or installs a CocoaPod. Flutter
  generates the native asset build integration; the JSON persistence format
  and NetPilot's MethodChannel/XPC contracts are unchanged.

### Portable destination-rule backups

- `RulesTransfer` writes UTF-8 JSON with `format`:
  `netpilot-destination-rules`, `version`: `1`, and `rules`: a list of objects
  containing `destination` (original input), `label` (nullable), `interface`
  (source identifier), `enabled`, `hostIpv4` (nullable), and `dependencies`
  (`destination` plus `enabled`). The destination parser derives kinds and
  normalized hosts; runtime IDs, resolved DNS answers, errors, and applied
  status are excluded. Application rules and global settings are outside
  this backup format.
- Backups containing groups use version `2`. Group objects use `group: true`
  and a required `label`, and carry their destinations in `dependencies`.
  Ordinary rules retain their version `1` fields. The importer accepts both
  versions and skips a group if its name already exists on the target network,
  ignoring case. Backups without groups still export as version `1`.
- Import validates the entire document before any persistence or route change:
  maximum 5 MiB, 1000 parent rules, 256 dependencies per rule, 10000 total
  dependencies, and 4096 characters per input/name. Unsupported versions,
  malformed values, invalid pins/destinations, and duplicate dependencies fail.
- Each source interface must be explicitly mapped to an active local interface.
  Existing destinations on that same target interface win (including hostname /
  URL matches); repeats within the backup are skipped. All imported IDs are
  regenerated, DNS is refreshed without re-scanning web pages, and existing
  rules are kept. Import defaults to paused. With the enable option selected,
  saved parent/child enabled flags are respected. Apply uses the existing
  controller/reconciler/signed-helper path and respects System Default.
- Explicit LAN IPv4 pins remain configuration. Importing pinned rules on a
  platform without hostname mapping support fails as a whole; currently that
  capability requires macOS. Dynamic child DNS snapshots are refreshed.
- `DesktopRulesTransferFile` uses Flutter's `file_selector_platform_interface`
  and the directly declared `file_selector_macos` / `file_selector_windows`
  plugins (native registration generated by Flutter). Both open and save
  cancellation are no-ops. The existing non-sandboxed macOS entitlement model
  is unchanged. CocoaPods embeds the new macOS plugin framework; no new
  NetPilot MethodChannel, EventChannel, XPC, or privilege contract is added.
- TDD and verification evidence: `docs/testing/rules-transfer.md`.

## Platform contracts

### MethodChannel: `com.netpilot.netpilotDesktop/network`

| Method | Args | Result |
|---|---|---|
| `listInterfaces` | — | `List<Map>` |
| `resolveHost` | `{ host, interfaceId? }` | `{ ips: List<String> }` |
| `reconcileHostMappings` (macOS) | `{ desired: [{ host, ipv4 }] }` | `{ ok, changed, errors: List<String> }` |
| `getHelperStatus` | — | `{ installed, enabled, status, message? }` |
| `installHelper` | — | status map (+ `ok` when possible) |
| `reconcileRoutes` | `{ desired: List<RouteSpec> }` | `{ ok, added, removed, errors, routeChecks, connectionResetDestinations, restartedProcesses }` |
| `windowAction` | `{ action: close, minimize, or zoom }` | — |
| `getLaunchAtLoginStatus` | — | `{ enabled, status, message? }` from macOS `SMAppService.mainApp` |
| `setLaunchAtLogin` | `{ enabled: bool }` | updated login-item status map |
| `setRoutingModeStatus` | `{ mode: 'custom' or 'systemDefault' }` | updates macOS menu checkmark |
| `completeQuit` | — | ends the app after a menu Quit request |

### EventChannel: `com.netpilot.netpilotDesktop/networkEvents`

Emits `{ type: 'interfacesChanged' }` on SCDynamicStore changes. On macOS it
also emits `{ type: 'routingModeRequested', mode: 'custom'|'systemDefault' }`
when the menu changes global mode and `{ type: 'quitRequested' }` when the
menu requests full Quit. Dart acknowledges Quit with `completeQuit`; quitting
does not silently change the saved routing mode.

### MethodChannel: `com.netpilot.netpilotDesktop/appRouting`

| Method | Args | Result |
|---|---|---|
| `selectApplication` | — | app descriptor with signing/team/helper identities and icon, or null |
| `getStatus` | — | platform, routing engine/service/driver/proxy status, reboot/Test Mode, applied hash, global and per-rule metrics |
| `requestExtensionActivation` | — | status; may require approval in System Settings |
| `applyAndRestart` | `{ masterEnabled, rules, configurationHash }` | updated status |
| `getDiagnostics` | — | bounded `[NetPilot App Routing]` log lines |

### EventChannel: `com.netpilot.netpilotDesktop/appRoutingEvents`

Emits `reconnecting`, `extensionStatusChanged`, and `proxyStatusChanged`
events. Dart refreshes the native status and runtime metrics after each event.
While Apps is listening, Runner polls provider status every two seconds; bounded
provider flow logs are forwarded once into the Runner/Flutter terminal.

### XPC (app ↔ helper)

- Mach service: `com.netpilot.netpilotDesktop.helper`
- Protocol methods: `ping`, `listManagedRoutes`, `reconcileDesired`,
  `reconcileHostMappingsDesired(_:deadline:withReply:)`
- Launchd plist name: `com.netpilot.netpilotDesktop.helper.plist`
- Helper binary path in app: `Contents/MacOS/NetPilotHelper`
- Plist embedded at: `Contents/Library/LaunchDaemons/`

**Security:** Destination must be IPv4 CIDR; gateway optional IPv4; interface BSD-like name; tag must start with `netpilot:`. Fixed `/sbin/route` argv only. Managed inventory persisted under `/Library/Application Support/NetPilot/managed_routes.json`.

Hosts reconciliation accepts exact `{host, ipv4}` mappings plus an XPC-only
absolute deadline (Unix seconds) supplied by the client. The helper validates
canonical IPv4 and ASCII hostnames, rejects conflicting manual aliases or
malformed markers, and changes only the block bounded by
`# BEGIN NETPILOT MANAGED HOSTS v1` / `# END NETPILOT MANAGED HOSTS v1` in the
fixed `/etc/hosts` path. Empty desired removes that block. It refuses symlinks
and nonregular files, caps requests at 1024 mappings and files at 1 MB, and
checks concurrent changes/expiry before atomic replacement. Unmanaged text,
ownership, mode, ACLs and xattrs are preserved. DNS cache refresh uses only
bounded fixed `dscacheutil -flushcache` and `killall -HUP mDNSResponder` commands.
The existing same-Team signed-client XPC requirement protects this method.
Old installed helpers require Repair for nonempty mappings; an empty sync
with no owned markers succeeds locally without calling an unknown selector.

macOS resolves IPv4 through `DNSServiceGetAddrInfo` using the selected
interface index, preserving `/etc/hosts` precedence. DNS work/cancellation
shares a private serial queue with a six-second deadline; invalid interface
ids fail rather than falling back to the default VPN resolver. Inventory and
synchronous helper operations run on another worker queue, with Flutter
results returned on the main queue. Window actions remain on the main queue.

`routeChecks` contains the destination, expected interface/gateway, actual
interface/gateway returned by `/sbin/route -n get`, verification state, and an
optional message. The helper verifies every desired route after reconciliation.
If the persisted inventory claims a route that disappeared from the kernel
(notably after reboot), it re-adds and re-checks it instead of treating the
JSON inventory as proof that routing is active.

After a verified add/repair or successful removal, the helper enumerates active
TCP and UDP sockets with fixed `/usr/sbin/lsof` arguments and matches their
remote IPv4 address against only the changed CIDRs. It reads each candidate's
command with fixed `/bin/ps` arguments and sends `SIGTERM` only when the process
is Safari's `com.apple.WebKit.Networking` or a Chromium
`network.mojom.NetworkService`. This closes reused HTTP/2 and QUIC sockets while
the browser and its tabs stay open; the browser recreates its network service
and connects through the new route. Ordinary app processes are never signaled.
The XPC result reports the reset destinations and restarted PID/name pairs.

### Windows service protocol

- Pipe: `\\.\pipe\NetPilotService.v2`; protocol version 2. The 12-byte
  magic/version/operation/length header precedes a bounded binary payload
  (4 MB maximum).
- Fixed operations: `ping`, `status`, `reconcileRoutes`, `applyAppRouting`,
  `restartProxy`, `diagnostics`, and installer-only `cleanup`.
- Pipe ACL permits LocalSystem, Administrators, and interactive users. The
  service additionally resolves the client PID and accepts only
  `netpilot_desktop.exe` or `NetPilotMaintenance.exe` in the service's own
  canonical installation directory.
- The service revalidates CIDR, gateway, route tag, adapter LUID, canonical EXE
  path, and WFP App ID. It never accepts commands or arbitrary shell text.
- Managed route state is `%ProgramData%\NetPilot\managed_routes.json`; stale
  entries are removed at service startup and all system state is deleted on
  uninstall. User JSON in Application Support/AppData is preserved.

Route argv: gateway routes use `-net <CIDR> <gateway> -ifp <BSD-name>:`;
the trailing colon encodes the interface name for macOS `link_addr`. Direct
routes without a gateway use `-net <CIDR> -interface <BSD-name>`. Add and delete
use the same selectors. Routes remain unscoped so ordinary app traffic can
match them regardless of the default interface. Do not combine a gateway with
`-iface`: macOS parses the following interface name as another IP address.

## Privileged helper build

Runner build phase **Embed NetPilot Helper** runs `macos/scripts/embed_helper.sh`, which `swiftc`-compiles helper sources into the app bundle and copies the launchd plist. Install at runtime via `SMAppService.daemon(plistName:)`.

Requires matching Team ID signatures on app + helper for real privileged install.
The build script embeds the helper Info.plist and signs the binary with its
entitlements whenever Xcode provides a signing identity; signing failures stop
the build. Without an Apple Development identity, macOS rejects the daemon with
`OS_REASON_CODESIGNING`; inventory + UI still work but routes cannot be applied.

Native helper changes require a full app rebuild. Helper status includes a live
XPC ping, so a registered but unreachable daemon is reported as `unreachable`
instead of `enabled`. Settings exposes Install / Repair, which unregisters a
stale enabled service, registers the helper from the current app bundle, and
reapplies rules after a successful ping. Repair waits for the asynchronous
`SMAppService.unregister(completionHandler:)` callback before re-registering;
the synchronous unregister returns before the daemon stops. A single bounded
retry handles a transient registration failure just after unregister. The
first local upgrade hit `Operation not permitted` after synchronous removal;
the final build repaired the helper on the first click.

## Signing & entitlements

- App: `com.netpilot.netpilotDesktop`
- Helper: `com.netpilot.netpilotDesktop.helper`
- Transparent Proxy System Extension:
  `com.netpilot.netpilotDesktop.TransparentProxy`
- Deployment target: **macOS 14.0**
- App Sandbox disabled in Debug/Release entitlements for MVP (network inventory + helper install)
- Runner has `com.apple.developer.system-extension.install` and the
  `app-proxy-provider-systemextension` Network Extension entitlement. The
  sandboxed System Extension has the same Network Extension entitlement plus
  network client/server access. A real Apple Developer Team and provisioning
  profiles containing this entitlement are mandatory for signed install/run;
  no Team ID or machine-local signing identity is committed.
- The native title bar and traffic-light controls are hidden. Flutter renders
  working Close / Minimize / Zoom controls through `windowAction`. The controls
  use a compact Liquid Glass-inspired capsule with adaptive light/dark material,
  gloss, depth, and hover/press feedback.
- A macOS `NSStatusItem` is installed while the app runs. Closing the Flutter
  window keeps its controller alive and switches to accessory activation policy
  (no Dock icon); left-clicking the status icon reopens it and restores regular
  activation,
  and its menu offers Open, Custom Routing / System Default, and Quit.
  Its icon uses the bundled `AppIcon.icns` with a SF Symbol fallback. The
  autosave name preserves its macOS menu bar identity; third-party menu bar
  managers such as Hidden Bar can still conceal it.
  `SMAppService.mainApp` registers/unregisters login launch without adding
  a second privileged helper or changing helper entitlements.
- Windows x64 development uses Test Mode plus a local test code-signing
  certificate for `NetPilotWfp.sys` and its CAT. The Flutter Runner stays
  unelevated; WiX Setup/Maintenance is the only UAC entry point. Public packages
  require Microsoft Hardware Dashboard driver signing. No certificate or
  thumbprint is committed.

## UI map

- Home: 1180×760 initial desktop window (980×640 minimum) with Rules / Apps / Networks / Settings tabs;
  each tab owns its scrollable content. Rules includes a collapsible Diagnostics
  panel; Settings contains the light/dark theme switch, macOS global routing
  mode, and Launch at login switch. Dark mode is default
  with green primary actions on neutral graphite surfaces.
- Add/Edit sheet: destination, label, interface, resolve preview, save & apply;
  saving a URL applies the parent first and then displays dependency scan progress
- URL rule cards expose an expandable discovered-dependencies list with an
  independent toggle, resolved IPs, and status for every sub-rule
- Helper banner with Install when not enabled
- Route reconciliation writes desired routes, result counts, errors, and thrown
  exceptions to the `flutter run` terminal with the `[NetPilot]` prefix. Rules
  are marked Applied only after native route verification, and the Rules
  Diagnostics panel shows expected versus actual interface/gateway so packaged
  builds can be diagnosed without a Flutter terminal. It also reports which
  Safari/Chromium network service was restarted after a route mutation.
- Dependency discovery writes scanned URLs, discovered hosts, failures, and
  route conflicts to the terminal with the same prefix.
- Apps shows extension/proxy state, master switch, signed `.app` picker,
  physical interface and block/fallback editors, helper count, per-rule flow and
  byte metrics, errors, Pending Changes, and manual **Apply & Restart Proxy**.
- The global routing mode is loaded before first reconciliation and shared by
  Settings and the macOS status menu. System Default also pauses an active
  per-app proxy without persisting a change to its master switch; restoring
  Custom resumes a previously active proxy only when there are no pending app
  edits. Pending edits require explicit Apply & Restart Proxy. Menu Quit waits
  for current mode reconciliation and preserves the saved mode and the helper's
  existing route state.
- On Windows, Apps selects `.exe`, displays Authenticode/publisher or a visible
  unsigned path-only warning, and asks the user to review discovered helper
  candidates. Settings reports Windows Service, WFP Driver, Test Mode, reboot,
  and Repair. Windows retains its native title bar and taskbar controls.

## Per-app transparent proxy

`AppInspector` is the first integration gate: it uses Security.framework to
extract an app's exact signing identifier and Team ID and discovers signed
`.app`/`.xpc` helpers under standard bundle locations. A rule is not created if
this metadata is unavailable. PID matching and privileged shell fallbacks are
forbidden.

The System Extension receives outbound IPv4 TCP and UDP flows. Unselected flows
return `false` to macOS. Selected flows are relayed without payload inspection
through `NWConnection`; `NWParameters.requiredInterface` pins each connection
to the chosen active Wi-Fi or Ethernet interface. TCP streams and UDP datagrams
(including QUIC transport) are opaque. If an interface is unavailable, `block`
closes the flow with a network-unavailable error and `fallback` returns `false`.
App matching takes precedence over destination routes because selected relay
connections explicitly require their interface; other apps continue to use the
normal routing table.

Edits persist immediately but do not change live traffic. Apply validates
signing identifiers and physical interfaces, blocks one signing identifier from
targeting different interfaces, mirrors the configuration into Network
Extension preferences, and restarts the proxy. Existing proxy flows can reconnect.
Logs contain identity/interface/protocol/decision/errors but never payload data.

## URL dependency discovery

Saving an HTTP(S) URL first persists and applies its parent hostname/mapping
so the scan uses the selected route. Unresolved or unapplied parents skip the
scan and retain an actionable error. `HttpDependencyScanner` follows up to 5 redirects,
parses resource-bearing HTML elements and inline JavaScript request expressions,
and downloads up to 20 same-origin JavaScript files. Each request has a 10-second
deadline including the full response body. The HTTP scan has a 30-second total
deadline that closes outstanding requests. Redirect/error bodies also count
toward the 10 MB total. Child DNS runs four lookups at once with a separate
30-second total deadline; Dart lookups have a 10-second fallback bound.
Ordinary page links are ignored.
JavaScript is analyzed statically and never executed; authenticated pages do not
share browser cookies.

All valid discovered HTTP(S) hostname/IP dependencies are enabled automatically.
A successful edit replaces the previous discovery set while retaining enabled
state and stable ids for destinations that remain. A failed scan persists and
applies only the parent rule. DNS Refresh resolves existing parents and children
without rescanning page content.

Before native reconciliation, equivalent routes to the same CIDR/interface are
de-duplicated. An exact CIDR requested through different interfaces is excluded,
removed if previously managed, and reported on every affected parent/sub-rule;
other non-conflicting routes still apply.

## Testing

Toolchain baseline: **Flutter 3.47.4 stable / Dart 3.13.3**, pinned for this
project in `.fvmrc`. Run `fvm use v3.47.4` after cloning and use
`fvm flutter` for project commands; the global FVM SDK is independent.
The generated `.fvm/` cache and SDK links are ignored. Minimum SDK
constraints are declared in `pubspec.yaml`. `pubspec.lock` is currently ignored
and not tracked, so CI resolves dependencies on each run. CocoaPods and Runner
both target macOS 14.0.

```bash
PUB_HOSTED_URL=https://pub.dev fvm flutter pub get   # if corporate mirror fails
fvm flutter analyze
fvm flutter test
fvm flutter build macos --debug
```

XCTest: `RouteSpec` validation + `RouteManager` reconcile argv and per-app exact
identity/helper matching (`AppRoutingConfigTests`). To compile before a Team and
profile are configured, use
`xcodebuild ... CODE_SIGNING_ALLOWED=NO build`; this does not exercise install.
The route parser regression uses `/sbin/route -n -d -v get` (read-only debug
mode) to check gateway flags and interface encoding without mutating routes.

Windows CI is `.github/workflows/windows-build.yml` on `windows-2022` and runs
on pushes to `codex/windows-parity`. It builds the Release Flutter app/native
service, runs Flutter/CTest, builds the WDK driver, generates the catalog,
test-signs SYS/CAT, and packages MSI/Burn plus a portable ZIP. The CI signing
certificate is deliberately *not* trusted on the headless runner; an
`UnknownError` Authenticode status alongside the expected signer thumbprint is
normal there. The public `.cer` is exported; its private key is not. WiX CLI
and Bal extension are both pinned to 4.0.6; `windows/installer/build.ps1`
generates per-file WiX components into ignored `windows/installer/out/`.

The mandatory **live** gate is `windows/IntegrationTests/WFP_GATE.md`: exact
App ID, TCP/UDP/QUIC egress, block/fallback, two adapters, restart,
sleep/resume, Driver Verifier, stress, and install/repair/uninstall on a Windows
11 VM and physical Windows 10/11. The macOS host cannot run this gate. A green
CI build must not be reported as successful split-tunneling integration.

## Known limitations

- Hostname → IP: CDN/shared IPs may mis-route unrelated hosts.
- Dependency discovery is static: computed runtime URLs, browser-only requests,
  authenticated content, and URLs hidden by obfuscated JavaScript may be missed.
- Safari and Chromium are forced to rebuild their networking service when an
  active socket matches a changed destination. This briefly reconnects all
  sessions owned by that browser network service. Firefox and applications
  whose sockets live in their main process are not terminated automatically,
  because doing so would close the application. Browser Secure DNS can resolve
  a different CDN address than system DNS. IPv6 browser traffic remains outside
  the IPv4-only MVP and will not match these routes.
- Windows browser reconnect uses a WMI-confirmed Chromium network-service
  subprocess in the requesting user's session. Since the documented UDP owner
  table has no remote IP, changing any destination may briefly reconnect all
  HTTP/2/QUIC sessions in a Chromium browser with an active UDP endpoint.
  Windows Firefox is not automatically restarted. Live behavior still needs
  validation on Windows 10/11.
- macOS and Windows request DNS on the selected interface. macOS scoped LAN
  lookup was verified locally with an active VPN; Windows split-adapter
  validation remains pending. Browser DNS remains system-wide: macOS mappings
  cover managed names; multiple private A records require choosing an explicit
  address. Manual hosts conflicts are reported, not overwritten. Mappings
  do not bypass TLS certificate errors.
- Helper install needs code signing + user Login Items approval.
- System Extension activation and end-to-end TCP/UDP/QUIC egress verification
  require an Apple Development/Developer ID certificate and provisioning
  profiles with Network Extension approval. An Apple Development identity is
  present on this Mac, but no NetPilot profile with these entitlements was
  found as of 2026-09-21; only unsigned compile/unit gates have run.
- Per-app DNS is best effort because system-daemon DNS cannot always be
  attributed to the originating app. ICMP/raw IP, IPv6, standalone scripts and
  executables, and VPN/`utun` stacking are outside this phase.
- No path-level URL routing.
- Windows supports Win32 EXEs only. Unsigned EXEs remain matched after the file
  at the same canonical path is replaced; the UI documents this path-only risk.
- Windows driver/service/installer and relay source are implemented but cannot
  be accepted until the mandatory signed VM gate verifies UDP/QUIC redirect
  context behavior on Windows 10/11. No PID matching, injection, or third-party
  driver fallback is permitted if that gate fails.

## Architecture decisions

| Decision | Choice | Why |
|---|---|---|
| Routing key | IP / CIDR after resolve | OS routes are L3 |
| Privilege | Helper + XPC + SMAppService | Persistent, least privilege |
| Service order | Unchanged | Specific routes override default |
| URL handling | Hostname only | No TLS MITM |
| URL dependencies | Static HTML/JS scan on Save | Finds related hosts without intercepting browser traffic |
| Route conflicts | Block exact CIDR across interfaces | macOS cannot install one destination through two gateways |
| Browser reconnect | Restart matching WebKit/Chromium network service | Rebuilds TCP/HTTP2 and UDP/QUIC sockets without closing browser windows |
| Helper embed | Build-phase `swiftc` | Avoid fragile extra Xcode target with Flutter/Pods |
| Per-app routing | `NETransparentProxyProvider` System Extension | Supports unmanaged personal Macs; App Proxy configuration otherwise requires MDM |
| App identity | Exact signing identifier + Team ID | Stable identity without unsafe PID-only matching |
| Per-app egress | `NWConnection.requiredInterface` | Pins TCP/UDP relay connections to physical Wi-Fi/Ethernet |
| App changes | Explicit Apply & Restart | Keeps edits pending and makes flow reevaluation visible |
| Windows privilege | LocalSystem service + WFP callout | Keeps Flutter unelevated and constrains mutations |
| Windows app identity | Canonical EXE path + exact WFP App ID | Matches ALE identity; signed publisher is discovery-only |
| Windows installer | WiX v4 Burn + MSI + fixed maintenance executable | UAC, repair, rollback, driver/service lifecycle |

## Feature status

| Feature | Status |
|---|---|
| Handoff / agent docs | Done |
| Flutter feature layout | Done |
| Interface inventory (macOS) | Done |
| Rule CRUD + persistence | Done |
| Destination parser + resolve | Done |
| Privileged helper + XPC + embed | Done (signing TBD per machine) |
| Route reconcile | Done |
| URL dependency discovery + sub-rules | Done |
| Per-app UI, persistence, native bridge, System Extension | Done (signed integration pending Team/profile) |
| Desktop UI | Done |
| Windows Flutter models/UI/native bridge | Done |
| Windows inventory/DNS/destination routes | Route check/repair and browser reconnect source added; live routing/integration pending |
| Windows WFP driver/service/TCP-UDP relay | Implemented, including secured service-PID registration and TCP/UDP redirect-record propagation; signed integration gate pending |
| Windows WiX installer and test-sign scripts | MSI/Burn and portable ZIP build in CI; install/repair/upgrade/uninstall pending on VM |
| IPv6 | Not started |

## Changelog

- **2026-12-04 — Destination groups.** Added editable, expandable hostname
  and IPv4 groups in Rules, including grouped backup and restore. Deferred the
  Apps tab and disconnected its controller from app startup. Added tests for
  a 182-address group, route changes, legacy rules, and the editor flow. The
  group tests first failed because the controller and group kind were absent.
  The full Flutter suite then passed 93 tests with 81.6% line coverage. Flutter
  3.50.1 analysis reported the same 13 informational diagnostics as the base
  branch, and an isolated unsigned macOS Debug Xcode build passed.

- **2026-11-07 — Published v1.0.1-test.6.** Source `d6c4aa2` was committed
  on develop and merged to main as tagged commit `2b600ef`. CI run
  `42338038278` passed macOS, Windows, and publish jobs. Verified all release
  assets against the downloaded CI artifacts and SHA256SUMS; the DMG's app
  passed strict signature verification and reports `1.0.1+5`. No installed
  app/helper was replaced. Live two-device and Windows runtime tests remain
  separate acceptance gates.

- **2026-11-07 — Prepare v1.0.1-test.6.** Version `1.0.1+5` includes portable
  site-rule Import / Export under Settings. Prepared the curated changelog
  and version tag for the existing dual-platform prerelease workflow.

- **2026-11-06 — Transfer controls in Settings.** Moved Import / Export
  from Rules into Settings → Site transfer. Updated the navigation widget
  test and user guide; backup format and transfer behavior are unchanged.

- **2026-11-06 — Portable site rules.** Added JSON export/import in Rules,
  native file dialogs, source-to-local network mapping, whole-file validation,
  duplicate skipping, fresh IDs/DNS, and opt-in activation. Preserves labels,
  dependency switches, and explicit LAN pins. Analyzer, all 86 Flutter tests,
  and an unsigned macOS Debug build pass; no release or installation performed.

- **2026-11-05 — Published test release v1.0.1-test.5.** CI run
  `42038065720` passed macOS and Windows build gates and published the
  Rules-only macOS DMG, Windows Setup/MSI/portable ZIP, driver test
  certificate, SHA-256 checksums, and the curated per-version release notes.
  Windows live installation and routing acceptance remain pending.

- **2026-11-05 — Curated test-release notes.** Tagged prerelease notes now
  include the matching `CHANGELOG.md` version section before commit links, so
  the published summary describes user-visible changes and package scope.

- **2026-11-05 — macOS menu bar icon startup fix.** Reproduced a missing
  status item in a launched-app test and found an invalid `super` call to an
  unimplemented FlutterAppDelegate launch method. Removed the call and installed
  the item during nib awakening, with an idempotent launch fallback. Use the
  bundled NetPilot icon, a stable menu bar identity, and `[NetPilot]`
  creation/visibility logs. Native regression tests pass, and a user screenshot
  confirmed the icon from a signed mounted DMG and final installed build.

- **2026-11-05 — macOS menu bar and routing mode.** Added a
  persistent System Default / Custom Routing choice, menu-bar window controls,
  and a login-item setting. System Default removes owned routes and hosts
  mappings without changing individual rule toggles; Custom reapplies them.
  Hosts and route cleanup are independent, pending app edits remain pending
  across pause/resume, and helper Repair waits for unregister completion and
  retries a transient registration failure. Flutter analysis, 72 Flutter
  tests, 33 Xcode tests, signed Rules-only packaging, and live route switching
  on a locally installed build pass. Published test assets are unchanged.

- **2026-10-17 — Published test release v1.0.1-test.4.** Commit `935d5c9`
  and the annotated tag were pushed to GitHub. Release run `39022163155`
  passed both platforms and published the signed macOS DMG, Windows MSI/Setup,
  portable ZIP, matching driver test certificate, and SHA-256 checksums.

- **2026-10-17 — Prepare test release v1.0.1-test.4.** Incremented the app
  build to `1.0.1+3` and recorded the LAN DNS/hosts and responsive-save changes
  in the versioned changelog. The tag-triggered workflow remains responsible
  for building, signing, and publishing both platforms' packages.

- **2026-10-17 — LAN hostname mappings and responsive saves.** Added optional
  persisted `hostIpv4`, editor controls, structured macOS hosts reconciliation
  through the signed helper, owned-block safety tests, and selected-interface
  asynchronous DNS. Removed DNS/XPC waits from the main thread, bounded HTTP
  and child DNS work, skipped scans for unresolved/unapplied parents, and
  guarded editor dismissal and late save/scan results after delete/newer edits.
  Clearing a saved pin temporarily removes only its owned mappings for a fresh
  LAN query, then restores current state until normal apply. Flutter analysis,
  all 59 Flutter tests, 5 DNS/route XCTest cases, and 12 temporary-file hosts
  safety tests pass. A local signed universal Rules-only DMG builds; installing
  the new helper and checking browser access is still a live acceptance step.
  Existing published assets and this machine's installed app/helper are unchanged.

- **2026-10-17 — Project-local FVM setup.** Pinned this project to the newest
  locally installed Flutter SDK, `v3.47.4` (Dart 3.13.3), in `.fvmrc` and
  ignored generated `.fvm/` files. The global SDK selection is unchanged.
  `fvm flutter pub get` and `fvm flutter analyze --no-pub` pass.

- **2026-09-26 — MIT license.** Added a root MIT `LICENSE` with copyright
  holder `mahanpyk` and updated README and the Unreleased changelog section.

- **2026-09-26 — Curated version history.** Added root `CHANGELOG.md` for
  each test tag and its actual publication status; linked it from README.

- **2026-09-26 — Per-tag release changelogs.** Test prereleases now list
  grouped commit changes and a comparison link for their own tag range;
  workflow reruns refresh the notes as well as the assets.

- **2026-09-26 — Test release v1.0.1-test.3.** Both platform build jobs and
  prerelease publication passed; live Windows route and WFP acceptance remains
  the next gate.

- **2026-09-26 — Windows destination-route parity source.** The Windows
  service checks kernel routes, repairs missing managed entries, reports
  expected/actual routing through the version-2 pipe and Flutter bridge, and
  refreshes verified Chromium network-service subprocesses after destination
  changes. Windows live testing remains required before declaring parity.

- **2026-09-25 — Immediate Safari/Chromium route switching.** Successful
  destination-route add, remove, toggle, and interface changes now locate
  active TCP/UDP sockets for the changed IPv4 CIDRs and restart only matching
  WebKit or Chromium network-service subprocesses. This forces HTTP/2 and QUIC
  to reconnect through the new route without closing browser windows. XPC,
  Dart diagnostics, README, and native tests cover reset destinations, safe
  process validation, and restarted PID/name reporting.

- **2026-09-25 — Kernel route verification and self-repair.** macOS route
  reconciliation now checks every desired CIDR with `/sbin/route -n get`,
  reports actual interface/gateway through XPC and in the Rules Diagnostics
  panel, and marks only verified rules Applied. Persisted entries missing after
  reboot are re-added and checked. Flutter tests cover surfaced verification
  failures; XCTest covers stale-inventory repair and fixed route argv.

- **2026-09-21 — First tag CI packaging fix.** The `v1.0.1-test.1` release
  run built Windows and passed Flutter checks, but macOS packaging stopped at
  `Flutter Assemble` because clean runners lacked `macos/Flutter/ephemeral/FlutterInputs.xcfilelist`
  and `FlutterOutputs.xcfilelist`. The Rules-only packaging script now runs
  `flutter build macos --release --config-only` before direct `xcodebuild`.
  Reproduce release packaging from a clean clone, since an existing local
  `ephemeral` directory can hide this failure. The signing secrets imported
  successfully and were not the cause.

- **2026-09-21 — macOS release secrets configured.** Added
  `MACOS_CERT_P12_BASE64` and `MACOS_CERT_P12_PASSWORD` to GitHub Actions
  repository secrets after explicit approval. GitHub lists both names. The P12
  has exactly one current Apple Development identity and passed import/signing
  checks. Local export files and password were deleted; no live tag run yet.

- **2026-09-21 — New development certificate verified.** The new local
  `9F0BA42C…` identity is valid through 2027-09-21, has a private key, and
  signs successfully after an isolated PKCS#12 import. The previous expiry
  diagnosis missed an additional valid identity; the older expired certificate
  was included first in the earlier aggregate export. Internal deployment with
  manual Privacy & Security approval is acceptable to the owner.

- **2026-09-21 — Release signing gate checked.** GitHub repository Actions
  initially had no secrets. An initial aggregate P12 inspection selected an
  expired certificate and no signing key was uploaded. That temporary export
  and password were removed; a subsequent fingerprint check found valid local
  identities (see the newer entries above).

- **2026-09-21 — Tag-driven test prereleases.** Added a GitHub Actions release
  workflow that reuses Windows CI, signs and packages the macOS Rules-only app
  from a temporary keychain, validates both asset sets, and publishes only a
  complete prerelease. README documents the two required macOS signing secrets
  and tag-only trigger.
- **2026-09-21 — Internal Rules-only DMG packaging.** Added a universal macOS
  package path that omits the entitlement-gated Transparent Proxy, signs the
  app and route helper together, verifies their code signatures, and creates a
  compressed DMG. Restricted privileged-helper XPC access to the matching
  NetPilot application identity and signing team. Developer ID/notarization is
  still required before the DMG can be carried to an unrelated Mac reliably.
- **2026-09-21 — macOS signing preflight and browser-path diagnosis.** Unsigned
  builds now explain why App Routing cannot activate. The panel3 test page
  loads its displayed IP from `ip.sheltertm.com`, which is also used by panel2;
  the scanner discovers this dependency, but one IP cannot be routed to two
  physical interfaces at once. Live signed egress testing still needs Xcode
  account/profiles.
- **2026-09-21 — macOS on-device diagnosis.** Launched both local Debug builds:
  the newer Apps build is unsigned for System Extension purposes, has no active
  NetPilot extension/proxy, and cannot yet run a real per-app egress test.
- **2026-09-20 — Windows test package builds in CI.** The Release Runner,
  service, CTest, WDK driver/CAT, per-run test signatures, WiX MSI/Burn, and
  portable ZIP all pass and upload in Actions run #18. The installer now
  harvests the published bundle through generated WiX components. Live install,
  driver load, route mutation, and per-app TCP/UDP/QUIC egress remain unverified.
- **2026-09-18 — Windows parity implementation.** Added Windows UI/native bridge,
  inventory and DNS, destination routes, EXE identity discovery, LocalSystem
  service and bounded pipe, WFP callout and relay, maintenance tool, installer,
  and test plans. Subsequent CI fixes made these sources compile and package;
  read Git history for individual compiler and WDK corrections.
- **2026-09-17 — macOS per-app routing and URL dependencies.** Added persisted
  app rules, signed app/helper inspection, transparent proxy target and opaque
  TCP/UDP relay; added bounded static URL dependency discovery, sub-rules,
  route deduplication/conflict handling, UI, and tests. Signed macOS integration
  remains gated on Apple entitlements and provisioning.
- **2026-09-17 — macOS MVP and desktop polish.** Upgraded Flutter, implemented
  network inventory and privileged route helper, corrected macOS gateway route
  arguments, added terminal diagnostics, dark/light theme, custom icon/window
  controls, and tabbed Rules/Apps/Networks/Settings UI.
