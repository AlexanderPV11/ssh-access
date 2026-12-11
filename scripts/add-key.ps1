# Authorizes the phone's PUBLIC key for an administrator account.
#   .\scripts\add-key.ps1 -Key "ssh-ed25519 AAAA... herdr-mobile"
param([Parameter(Mandatory = $true)][string]$Key)
$ErrorActionPreference = "Stop"

# The key ends up on an elevated command line: accept only the exact shape of a public key.
$Key = $Key.Trim()
if ($Key -notmatch '\A(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)) [A-Za-z0-9+/]+={0,3}( [A-Za-z0-9_.@ -]*)?\z') {
  throw "Eso no es una clave publica SSH. Debe empezar con ssh-ed25519 o ssh-rsa, en una sola linea."
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole("Administrators")
if (-not $admin) {
  $p = Start-Process powershell -Verb RunAs -Wait -PassThru -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Key `"$Key`""
  if ($p.ExitCode -eq 0) { Write-Host "Clave autorizada." } else { Write-Warning "No se pudo autorizar la clave." }
  exit $p.ExitCode
}

try {
  $file = "$env:ProgramData\ssh\administrators_authorized_keys"
  if (@(Get-Content $file -ErrorAction SilentlyContinue) -notcontains $Key) { Add-Content -Path $file -Value $Key -Encoding ascii }
  # sshd ignores the file unless only Administrators and SYSTEM can touch it.
  icacls $file /inheritance:r /grant "*S-1-5-32-544:F" /grant "*S-1-5-18:F" | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "icacls fallo" }
  exit 0
} catch {
  Write-Error $_
  exit 1
}
