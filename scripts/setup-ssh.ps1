# Installs and locks down the Windows OpenSSH server, and installs Tailscale.
# Safe to run again (for example after the restart Windows may ask for).
#   .\scripts\setup-ssh.ps1                  reachable from the local network and Tailscale
#   .\scripts\setup-ssh.ps1 -SoloTailscale   reachable from Tailscale only
param(
  [switch]$SoloTailscale,
  [string]$Log = "$env:TEMP\setup-ssh.log"
)
$ErrorActionPreference = "Stop"

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole("Administrators")
if (-not $admin) {
  $extra = $(if ($SoloTailscale) { "-SoloTailscale" } else { "" })
  Write-Host "Pidiendo permiso de administrador (la instalacion puede tardar varios minutos)..."
  Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Log `"$Log`" $extra"
  Get-Content $Log -ErrorAction SilentlyContinue | Where-Object { $_ -match "^(PASO|ERROR|REINICIA|FIN OK)" }
  exit
}

Start-Transcript -Path $Log -Force | Out-Null
try {
  $cap = Get-WindowsCapability -Online -Name "OpenSSH.Server*" | Select-Object -First 1
  if ($cap.State -ne "Installed") { Add-WindowsCapability -Online -Name $cap.Name | Out-Null }
  Write-Output "PASO OpenSSH Server instalado"

  # Close the firewall before the first start.
  $from = @("100.64.0.0/10")
  if (-not $SoloTailscale) { $from += "LocalSubnet" }
  if (Get-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -ErrorAction SilentlyContinue) {
    Set-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -RemoteAddress $from -Profile Any -Enabled True
  } else {
    New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH Server (sshd)" -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -RemoteAddress $from | Out-Null
  }
  Write-Output "PASO firewall limitado a: $($from -join ', ')"

  if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
    Write-Output "REINICIA Windows y vuelve a ejecutar este script para terminar."
    return
  }

  # The first start writes the default config and host keys.
  Start-Service sshd
  Stop-Service sshd
  $file = "$env:ProgramData\ssh\sshd_config"
  if (-not (Test-Path "$file.original")) { Copy-Item $file "$file.original" }
  $lines = Get-Content $file | Where-Object { $_ -notmatch '^\s*#?\s*(PasswordAuthentication|KbdInteractiveAuthentication)\b' }
  @("PasswordAuthentication no", "KbdInteractiveAuthentication no") + $lines | Set-Content -Path $file -Encoding ascii
  & "$env:SystemRoot\System32\OpenSSH\sshd.exe" -t
  if ($LASTEXITCODE -ne 0) { throw "sshd_config no es valido" }
  Set-Service sshd -StartupType Manual
  Write-Output "PASO solo claves (sin contrasena), arranque manual, servicio apagado"

  if (-not (Get-Service Tailscale -ErrorAction SilentlyContinue)) {
    winget install --id Tailscale.Tailscale -e --silent --accept-source-agreements --accept-package-agreements
    if ($LASTEXITCODE -ne 0) { throw "winget no pudo instalar Tailscale (codigo $LASTEXITCODE)" }
  }
  Write-Output "PASO Tailscale instalado"
  Write-Output "FIN OK"
} catch {
  Write-Output "ERROR: $($_.Exception.Message)"
} finally {
  Stop-Transcript | Out-Null
}
