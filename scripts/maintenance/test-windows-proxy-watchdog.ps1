# Windows PowerShell 5.1 regression test; no actual service/network mutations.
$ErrorActionPreference = "Stop"
$source = Join-Path $PSScriptRoot "install-windows-proxy-watchdog.ps1"
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$errors)
if ($errors.Count -ne 0) { throw "Watchdog parser errors" }
foreach ($name in @("Invoke-NativeExitCode", "Ensure-IpHelperRunning", "Run-WatchdogOnce")) {
    $def = $ast.Find({ param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $true)
    if (-not $def) { throw "Missing function $name" }
    . ([scriptblock]::Create($def.Extent.Text))
}

$rc = Invoke-NativeExitCode -Executable "$PSHOME\powershell.exe" -Arguments @(
    "-NoProfile", "-NonInteractive", "-Command", "[Console]::Error.WriteLine('probe failed'); exit 7"
)
if ($rc -ne 7) { throw "Native stderr must return exit 7, got $rc" }
if ($ErrorActionPreference -ne "Stop") { throw "Caller error preference changed" }
$rc = Invoke-NativeExitCode -Executable "$PSHOME\powershell.exe" -Arguments @(
    "-NoProfile", "-NonInteractive", "-Command", "exit 0"
)
if ($rc -ne 0) { throw "Expected success" }

$script:events = [System.Collections.Generic.List[string]]::new()
$script:serviceStatus = "Stopped"
$script:failStart = $false
$script:probeFailures = 0
$Port = 18088
function Log([string]$Message) { $script:events.Add("log:$Message") }
function Fail([string]$Diagnosis, [string]$Message, [int]$Code) { throw "DIAGNOSIS=$Diagnosis" }
function Is-Admin { return $true }
function Get-Command { return $true }
function Get-ZeroTierListenAddress { return "192.0.2.1" }
function Get-Service {
    param($Name, $ErrorAction)
    $obj = [pscustomobject]@{ Status = $script:serviceStatus }
    $obj | Add-Member ScriptMethod WaitForStatus {
        param($Status, $Timeout)
        if ($this.Status -ne $Status) { throw "service did not start" }
    }
    return $obj
}
function Start-Service {
    param($Name, $ErrorAction)
    $script:events.Add("start")
    if ($script:failStart) { throw "disabled service" }
    $script:serviceStatus = "Running"
}
function Invoke-WslProxyTest {
    $script:events.Add("probe")
    if ($script:serviceStatus -ne "Running") { throw "probe before IP Helper" }
    if ($script:probeFailures -gt 0) { $script:probeFailures--; return $false }
    return $true
}
function Restart-WslTinyproxy {
    $script:events.Add("restart")
    return (Invoke-WslProxyTest)
}
function Test-BridgeTcp { param($ListenAddress) return $true }
function Test-BridgeHttp { param($ListenAddress) return $true }
function Repair-Bridge { throw "unexpected repair" }

Run-WatchdogOnce
if ($script:events.IndexOf("start") -lt 0 -or $script:events.IndexOf("start") -ge $script:events.IndexOf("probe")) {
    throw "Stopped service must start before WSL probe"
}
if ($script:events -contains "restart") { throw "Unnecessary Tinyproxy restart" }
if ($script:events -notcontains "log:DIAGNOSIS=windows_proxy_bridge_healthy") { throw "Missing terminal diagnosis" }

$script:events.Clear()
$script:probeFailures = 1
Run-WatchdogOnce
if ($script:events -contains "start") { throw "Already-running IP Helper was started again" }
if ($script:events -notcontains "restart") { throw "Failed probe did not enter recovery" }

$script:events.Clear()
$script:serviceStatus = "Stopped"
$script:failStart = $true
$caught = $false
try { Run-WatchdogOnce } catch {
    if ($_ -notmatch "DIAGNOSIS=ip_helper_start_failed") { throw }
    $caught = $true
}
if (-not $caught -or $script:events -contains "probe") { throw "Service failure must stop before WSL probe" }
Write-Host "WATCHDOG REGRESSION PASS"
