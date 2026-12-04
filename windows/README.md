# NetPilot for Windows

Target: Windows 10 22H2 and Windows 11 on x64. NetPilot routes destination
hostnames, URLs, IPv4 addresses, and CIDR ranges through a chosen physical
network adapter. The Flutter Runner stays unelevated. The LocalSystem
`NetPilotService.exe` owns route changes through the IP Helper API and accepts
only validated requests from the Runner over a versioned named pipe. There is
no kernel driver, WFP proxy, or per-application routing.

## Developer build

Install Visual Studio 2022 with Desktop C++, Windows SDK, CMake, Flutter
3.47.4+, and WiX v4. In PowerShell:

```powershell
.\windows\scripts\build_windows.ps1
.\windows\installer\build.ps1 -Configuration Debug
```

The installer requests administrator approval to install the routing service.
Windows Test Mode and a driver certificate are not required. The Runner and
service must be upgraded together because their named-pipe contract is version
3. Clean an older build directory before packaging so an obsolete WFP driver
is never copied into the installer.

## Release assets and acceptance

CI produces `NetPilotSetup.exe`, `NetPilot.msi`, and
`NetPilot-windows-x64-portable.zip`. The installer is the supported path for
routing because it installs the privileged service. A ZIP copy alone does not
install that service.

Complete [destination-routing acceptance](IntegrationTests/DESTINATION_RULES.md)
on Windows 11 and Windows 10 to validate real adapter and upgrade behavior. A successful CI
build proves compilation and tests, but not route behavior on physical networks.
