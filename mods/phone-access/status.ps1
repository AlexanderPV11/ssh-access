# Prints what the mod shows, as JSON. Needs no administrator rights.
$sshd = Get-Service sshd -ErrorAction SilentlyContinue
$exe = "$env:ProgramFiles\Tailscale\tailscale.exe"
$ts = $null
if (Test-Path $exe) { try { $ts = & $exe status --json 2>$null | Out-String | ConvertFrom-Json } catch {} }
$names = @{}
if ($ts -and $ts.Peer) { foreach ($p in $ts.Peer.PSObject.Properties.Value) { foreach ($ip in $p.TailscaleIPs) { $names[$ip] = $p.HostName } } }
$from = @(Get-NetTCPConnection -LocalPort 22 -State Established -ErrorAction SilentlyContinue | ForEach-Object {
  $ip = $_.RemoteAddress
  if ($names.ContainsKey($ip)) { $names[$ip] } else { $ip }
} | Sort-Object -Unique)
[pscustomobject]@{
  installed = [bool]$sshd
  on        = [bool]($sshd -and $sshd.Status -eq "Running")
  user      = $env:USERNAME
  address   = $(if ($ts -and $ts.BackendState -eq "Running") { @($ts.Self.TailscaleIPs)[0] } else { $null })
  from      = $from
} | ConvertTo-Json -Compress
