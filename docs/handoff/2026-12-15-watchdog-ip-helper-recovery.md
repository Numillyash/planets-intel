# 2026-12-15 — Windows proxy bridge: IP Helper and watchdog

## Observed production incident

Operator logs: backend container healthy, private refresh scheduler running but transport down; repeated proxy ConnectError. Public health is not proof of private refresh. Windows ZeroTier address unchanged, two configured PortProxy entries existed but their listeners were absent. Tinyproxy itself was running and failed to connect to its Windows SOCKS5 upstream. Local Windows SOCKS5 on 10808 successfully reached Planets.nu; WSL upstream on 18089 failed with connection refused. Windows IP Helper (iphlpsvc) was Stopped.

Manual Start-Service iphlpsvc restored both listeners (18089 and ZeroTier 18088). A local full HTTP CONNECT probe through ZeroTier 18088 then succeeded. **Local bridge recovery observed; CentOS-to-bridge and targeted private sync still require operator acceptance.** No server redeploy, database mutation or Lab change is required for this Windows script change.

## Defect and PR #74

The existing scheduled watchdog was executing every two minutes but only emitted the initial check line. Manual -RunOnce reproduced NativeCommandError at the wsl.exe curl probe. Windows PowerShell 5.1 strict ErrorActionPreference turned the expected native stderr into premature failure. Even with exit-code handling fixed, the old order probed Tinyproxy before starting IP Helper; in this topology the upstream PortProxy itself depends on that service.

- Restore IP Helper before WSL/Tinyproxy probe. Only start when not running, wait for Running, and fail with explicit terminal diagnosis if unavailable.
- Use locally scoped native-command error preference and capture exit code; preserve strict preference for other cmdlets. Probe HTTP with curl -f; missing curl cannot be called healthy.
- Log probe/restart exit codes, unexpected exception type/error ID, and terminal diagnosis. Keep existing bridge repair behavior; no new firewall exposure or dynamic upstream rewrites.
- Add Windows PowerShell 5.1 regression test: real child process emits stderr and exits 7; success exit; caller preference preserved; mock stopped service must start before WSL probe, running service must not restart, failed probe must enter recovery, failed service startup must not probe. No actual network/service changes in CI test.
- CI additionally runs this test in Windows PowerShell. CI and installed-script acceptance pending at commit preparation.

## Operator acceptance

1. Set-Service -Name iphlpsvc -StartupType Automatic (operator decision; script does not silently change startup type).
2. After reviewing/merging PR #74, install updated watchdog from repository on Windows using elevated PowerShell. Use installer rather than executing an unreviewed download. Existing scheduled task and ProgramData installed copy are replaced by installer. No Linux Docker rebuild needed.
3. Run normal watchdog once; expect DIAGNOSIS=windows_proxy_bridge_healthy (or repaired). Inspect log with Get-Content and task with Get-ScheduledTaskInfo -TaskName 'Planets Intel Proxy Bridge Watchdog'.
4. On CentOS run existing scripts/maintenance/diagnose-private-refresh-bridge.sh with affected game ID; require proxy transport success and actual targeted refresh result. Verify canonical and observer turns and UI. Do not publish private output.
5. Controlled stopped-service regression on operator host only if explicitly desired; stopping IP Helper can disrupt unrelated port forwards. The automated test uses mocks instead.

## Deferred

Root reason Windows stopped/disabled IP Helper is not yet established. Dynamic WSL gateway/upstream rule recovery, distinguishing unavailable local SOCKS5 vs stale upstream, and Task Scheduler startup behavior are follow-up hardening; do not claim fixed here. Lab-first priority remains unchanged; this is a targeted maintenance exception for an operational blocker.
