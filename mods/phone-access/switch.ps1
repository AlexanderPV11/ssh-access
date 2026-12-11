# Turns the SSH server on or off. Asks for administrator rights (the Windows prompt) when needed.
#   switch.ps1 -Action on -Hours 8 -State <file>     Hours 0: stays on until turned off or restart
#   switch.ps1 -Action off -State <file>
param(
  [ValidateSet("on", "off", "expire")][string]$Action,
  [double]$Hours = 0,
  [string]$State,
  [string]$Token = ""
)
$ErrorActionPreference = "Stop"

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole("Administrators")
if (-not $admin) {
  try {
    $p = Start-Process powershell -Verb RunAs -Wait -PassThru -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Action $Action -Hours $Hours -State `"$State`""
    exit $p.ExitCode
  } catch {
    [Console]::Error.WriteLine("No se concedio el permiso de administrador.")
    exit 2
  }
}

function Stop-Access {
  Stop-Service sshd -Force
  # Stopping the service leaves open sessions running: end them too.
  Get-Process sshd, sshd-session, sshd-auth -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}

if ($Action -eq "expire") {
  # Waits for the deadline, unless the switch was used again meanwhile.
  while ($true) {
    Start-Sleep -Seconds 30
    try { $now = Get-Content -Raw $State | ConvertFrom-Json } catch { exit 0 }
    if ($now.token -ne $Token) { exit 0 }
    if ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() -ge $now.until) { Stop-Access; exit 0 }
  }
}

try {
  $id = [guid]::NewGuid().ToString("N")
  $until = 0
  if ($Action -eq "on" -and $Hours -gt 0) { $until = [DateTimeOffset]::UtcNow.AddHours($Hours).ToUnixTimeMilliseconds() }
  New-Item -ItemType Directory -Force (Split-Path $State) | Out-Null
  @{ token = $id; until = $until } | ConvertTo-Json -Compress | Set-Content -Path $State -Encoding ascii
  if ($Action -eq "off") { Stop-Access; exit 0 }
  Start-Service sshd
  if ($until -gt 0) {
    Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Action expire -State `"$State`" -Token $id"
  }
  exit 0
} catch {
  [Console]::Error.WriteLine($_.Exception.Message)
  exit 1
}
