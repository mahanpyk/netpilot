# Windows destination-routing acceptance

Record the installed NetPilot version and Windows build for each run. Use two
active physical adapters with distinguishable gateways/public IPs. Run on a
Windows 11 VM or laptop and a physical Windows 10 22H2 PC.

1. Install `NetPilotSetup.exe` from a clean machine. Approve UAC. Verify that
   NetPilot Service is running and Rules, Networks, and Settings load without
   Test Mode or a driver certificate.
2. Add IPv4, CIDR, hostname, and URL rules for the secondary adapter. Verify
   the exact route and gateway with `Get-NetRoute` and check an independent
   remote endpoint. Confirm URL dependency sub-rules use the same adapter.
3. Exercise duplicate and conflicting routes, DNS refresh, interface changes,
   and System Default / Custom mode. Check that the route table and Diagnostics
   report the actual state after each change.
4. Keep HTTP/2 and QUIC pages open in Chrome/Edge. Add, toggle, edit, and
   delete a destination rule. Verify the browser follows the new route without
   closing the whole browser. Check that unrelated apps retain the default
   route.
5. Export rules, import them on the other Windows machine, map source networks
   to its adapters, and verify duplicate skipping and paused-by-default import.
6. Upgrade from the last test-signed package. Confirm its old service, WFP
   filters, and driver are removed. Verify the new service and destination
   routes still work. Test repair, rollback after an induced install failure,
   and uninstall; managed routes and system state must be removed, while user
   rule files remain.
7. Repeat after sleep/resume and a network disconnect/reconnect. Inspect Event
   Viewer and `[NetPilot]` diagnostics for errors. Capture route snapshots and
   remote IP results; exclude private site names and secrets from public logs.

The live acceptance report must identify the tested package SHA-256 and record
pass/fail evidence for every step. CI package checks cover fresh service
installation and removal, while this checklist covers physical networks and upgrades.
