# NetPilot Desktop — Handoff

Read this before changing architecture, persistence, native contracts, signing,
or packaging. Keep it focused on the current design, verified state, and next
acceptance gate. Historical decisions are in Git and `CHANGELOG.md`.

## Current state (2026-12-05)

- Version 1.1.0 adds named destination groups and retires the experimental
  per-app routing stack. The macOS package contains the signed destination
  helper, and Windows packages contain the destination service without a
  kernel driver or Test Mode dependency.
- The owner approved a normal 1.1.0 GitHub release for both platforms after
  build and package verification, with physical Windows acceptance to follow.
  The macOS DMG is signed with Apple Development and may need manual approval
  in Privacy & Security. The owner accepted this distribution setup.
- The preceding release was [v1.0.1-test.6](https://github.com/mahanpyk/netpilot/releases/tag/v1.0.1-test.6),
  a prerelease built by Actions run 42338038278.

## Scope and architecture

- macOS 14+ and Windows 10 22H2/11 x64. IPv4 only. Destinations are hostname,
  HTTP(S) URL **hostname only**, IPv4, or CIDR. There is no URL-path routing,
  TLS inspection, VPN, or per-application routing. Do not add a web target.
- Flutter: `lib/main.dart`, `lib/app/`, `lib/features/home/`,
  `lib/features/routing_rules/`, `lib/features/network_interfaces/`, and
  `lib/core/`. The constructor-injectable `NetPilotController` uses
  ChangeNotifier and owns destination rules and global mode.
  `RouteReconciler` deduplicates identical CIDR/interface requests and blocks
  exact CIDR conflicts between interfaces. One conflicting route is removed;
  unrelated routes still apply.
- macOS: `macos/Runner/NetPilotPlugin.swift` provides the network channels;
  `NetworkInventoryService.swift` resolves DNS on the chosen interface;
  `HelperXPCClient.swift` talks to the signed `NetPilotHelper` through XPC.
  The helper owns route and optional managed-hosts changes. The Runner has no
  Network Extension entitlement or System Extension target.
- Windows: `windows/runner/netpilot_plugin.*` and `windows_network.*` handle
  adapter inventory and DNS. The unelevated Runner talks to
  `NetPilotService.exe` (LocalSystem) over a bounded named pipe.
  `windows/native/service/route_manager.*` uses IP Helper
  `CreateIpForwardEntry2`/`DeleteIpForwardEntry2`. `NetPilotMaintenance.exe`
  installs/repairs/removes the service with UAC. No WFP driver is packaged;
  Test Mode and a driver certificate are unnecessary.
- Windows WiX v4 installer: `windows/installer/Package.wxs`, `Bundle.wxs`,
  `build.ps1`. The installer version is read from `pubspec.yaml`. A stale
  `driver` directory in the build output causes packaging to fail closed.
  An upgrade from the last test-signed package must be tested to confirm its
  driver, service, and WFP filters are removed before the new service starts.

## Data and behavior

- `NetworkInterfaceInfo.id` is a BSD name on macOS and an adapter LUID string
  on Windows. `nativeId` is the stable native identifier; `interfaceName` is a
  display/OS name. Rules reference `id`, with legacy name matching on load.
- `RoutingRule` stores the original destination, normalized hostname/IP/CIDR,
  interface, enabled state, resolved IPv4s, status, optional fixed `hostIpv4`,
  dependency scan state/error, and `RoutingSubRule` records. Missing JSON fields
  from old files default safely. Sub-rules inherit the parent interface and
  lifecycle; their enabled state survives a successful re-scan when the
  dependency hostname remains. Route tags begin `netpilot:`; child tags include
  parent and child IDs.
- A named destination group stores `kind: group` with its hostname and IPv4
  members in `subRules`. The group itself adds no route. Members inherit its
  interface and retain their individual toggles across edits. Existing hostname
  and IPv4 rules with sub-rules and without host mappings can be edited as
  groups. Writes are serialized and replace the JSON atomically.
- The current user's application-support directory contains
  `netpilot_rules.json` and `netpilot_routing_mode.json`. Routing mode is schema
  1, either `custom` or `systemDefault`; missing/malformed data defaults to
  Custom and writes use an atomic replacement. Old `netpilot_app_rules.json`
  files are **ignored** by current code, so previous app rules cannot activate.
  They are left on disk for user recovery/rollback and are not exported.
- `RulesTransfer` exports UTF-8 JSON with `format:
  netpilot-destination-rules`, `version: 1`, and a `rules` list. Each item has
  original destination, optional label and `hostIpv4`, source interface,
  enabled flag, and dependencies with enabled flags. Runtime IDs, DNS answers,
  and errors are excluded. Import validates the whole document (5 MiB, 1000
  parents, 256 dependencies per parent, 10000 dependencies total), requires
  explicit mapping to active local interfaces, skips duplicates, regenerates
  IDs, refreshes DNS, and defaults to paused. `DesktopRulesTransferFile` uses
  `file_selector_macos`/`file_selector_windows`. LAN pins require macOS.
- Backups containing groups use format version 2. A group has `group: true`,
  a label, and its members in `dependencies`. The importer accepts both formats
  and skips duplicate group names on the same target network. Version 1.0.x
  cannot load persisted groups. Preserve a pre-upgrade backup before downgrading.
- URL Save first persists and applies the parent route, then scans a public
  page. The scanner follows up to 5 redirects, inspects resource-bearing HTML,
  inline JavaScript, and up to 20 same-origin scripts. It has a 10-second
  per-request timeout, a 30-second overall bound, and a 10 MiB total limit.
  JavaScript is static analysis only; no browser cookies are supplied. Failure
  retains the parent route with a warning. DNS Refresh resolves existing
  parent/children without re-scanning.
- System Default removes managed destination routes and hosts mappings without
  changing individual rule toggles. Custom reapplies them. On macOS the
  menu bar mirrors the mode, keeps the process running after window close,
  supports reopen/full Quit, and offers Launch at login in Settings.

## Native contracts and privilege boundaries

- MethodChannel `com.netpilot.netpilotDesktop/network`: `listInterfaces`,
  `resolveHost({host, interfaceId?})`, `getHelperStatus`, `installHelper`,
  `reconcileRoutes({desired})`. macOS also provides
  `reconcileHostMappings`, `windowAction`, `getLaunchAtLoginStatus`,
  `setLaunchAtLogin`, `setRoutingModeStatus`, and `completeQuit`.
- EventChannel `com.netpilot.netpilotDesktop/networkEvents` emits
  `interfacesChanged`; macOS also emits `routingModeRequested` and
  `quitRequested`. Dart acknowledges menu Quit with `completeQuit` after
  pending mode changes. The former `appRouting` Method/Event channels are gone.
- macOS helper Mach service: `com.netpilot.netpilotDesktop.helper`. XPC
  methods are `ping`, `listManagedRoutes`, `reconcileDesired`, and
  `reconcileHostMappingsDesired`. It accepts the same-Team signed Runner only.
  Route requests validate IPv4 CIDR, gateway, BSD interface, and `netpilot:`
  tag, then use fixed `/sbin/route` arguments. Managed route inventory is
  `/Library/Application Support/NetPilot/managed_routes.json`.
- macOS hosts updates change only the owned markers in `/etc/hosts`, reject
  symlinks/conflicts/malformed content, and preserve all manual entries and
  metadata. An older helper may require Repair before the first hosts mapping.
  Scoped DNS uses `DNSServiceGetAddrInfo` with an interface index and a bounded
  worker queue. Route checks verify the effective kernel route, repairing
  stale inventory. Changed routes may restart only Safari/Chromium networking
  service processes whose active sockets match a changed CIDR, so open tabs
  reconnect without closing the browser.
- Windows pipe: `\\.\pipe\NetPilotService.v3`, protocol version 3, 12-byte
  magic/version/operation/length header, at most 4 MiB. Fixed operations:
  `ping`, `status`, `reconcileRoutes`, `diagnostics`, installer `cleanup`.
  The ACL allows LocalSystem, Administrators, and interactive users; the
  service additionally checks the client process path is the Runner or
  maintenance tool in its own canonical install directory. It validates CIDR,
  gateway, adapter LUID, and route tag; it never executes user commands.
  Managed route inventory is `%ProgramData%\NetPilot\managed_routes.json`.
  User rules in AppData survive uninstall. The service and Runner must upgrade
  together because v2 and v3 pipe contracts differ.

## Verification and release path

- The Flutter SDK baseline remains 3.47.4 / Dart 3.13.3. Run Flutter analysis,
  tests, and a macOS desktop build. The macOS packaging script signs the Runner
  and universal Helper with the same Apple Development identity and verifies
  the signatures. Local signing identities stay outside Git.
- Windows CI runs Flutter analysis and tests, compiles the Runner and service,
  runs native CTest, builds WiX MSI/Setup, verifies fresh service install/removal,
  and packages the portable ZIP. A driver or certificate must never be shipped.
  Physical destination routing and upgrade from the older test-signed Windows
  installer remain covered by [Windows acceptance](windows/IntegrationTests/DESTINATION_RULES.md).
- `.github/workflows/release.yml` builds macOS and Windows for release branches
  and version tags. Branch builds provide artifacts for verification. A plain
  version tag on main matching pubspec and the changelog publishes a normal
  GitHub release with SHA-256 checksums. Suffixed tags publish prereleases.
  The macOS build uses repository signing secrets and checks the package
  contains only the destination-routing application and helper.

## Telegram reports and error monitoring

- `.github/workflows/telegram-reports.yml` and
  `.github/scripts/telegram_reports.py` connect the owner's direct Telegram
  chat to public GitHub issues, CI status, and preview artifacts.
- `.github/workflows/repair-preview.yml` checks the base and proposed commits
  and uploads a macOS debug app, Windows packages, and check reports.
- `lib/core/error_reporting.dart` supports internal desktop builds configured
  with a GlitchTip-compatible DSN. The Actions poll can notify Telegram about
  new error groups. See [Telegram reports setup](docs/development/telegram-reports.md).

## Known limitations

- IPv4 destination routes are global to the OS. Sites sharing an IP cannot be
  split across interfaces; CDN changes and browser Secure DNS can produce a
  different address from the selected-interface lookup. IPv6 is not routed.
- Dependency discovery misses URLs computed at runtime, authenticated content,
  and obfuscated JavaScript. It never inspects TLS or routes by URL path.
- Browser network-service restart briefly reconnects other tabs in that
  service. Firefox and ordinary application processes are not forcibly closed.
  Windows QUIC reconnect and adapter behavior still need live verification.
- The macOS internal DMG is Apple Development signed but unnotarized; manual
  Privacy & Security approval may be needed on a second Mac.

## Changelog

- **2026-12-06 — Telegram reports.** Added owner-only issue intake, CI and
  artifact notices, and optional GlitchTip desktop error alerts.

- **2026-12-05 — NetPilot 1.1.0.** Versioned destination groups, retired
  App Routing, removed the Windows test-signed driver and macOS System
  Extension, and added a normal tagged release path.
- **2026-12-04 — Destination groups.** Added a bulk editor, expandable
  group rows, per-destination toggles, and group import and export.
