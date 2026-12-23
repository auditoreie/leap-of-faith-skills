# Diagnóstico somente leitura: DNS e HTTPS, IPv4 e IPv6. Não altera nada.
# Uso: powershell -File diagnostico.ps1 exemplo.com.br
# HTTPS usa curl.exe, não Invoke-WebRequest.

param(
  [Parameter(Mandatory = $true)]
  [string]$Apex
)

$ErrorActionPreference = "Continue"
$Apex = $Apex -replace '^https://', '' -replace '^http://', ''
$Apex = ($Apex -split '/')[0]
if ($Apex.StartsWith("www.")) { $Apex = $Apex.Substring(4) }

if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) {
  Write-Output "faltando: curl.exe"
  Write-Output "Instale o curl do Windows e rode de novo. Nada foi alterado."
  exit 1
}
if (-not (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue)) {
  Write-Output "faltando: Resolve-DnsName"
  Write-Output "Nada foi alterado."
  exit 1
}

Write-Output "== ipv6 global =="
try {
  Get-NetIPAddress -AddressFamily IPv6 -ErrorAction Stop |
    Where-Object { $_.IPAddress -match '^[23]' } |
    ForEach-Object { $_.IPAddress }
  Write-Output "IPv6 global: endereço que começa com 2 ou 3. Sem essa linha, o aparelho não mostrou IPv6 global."
} catch {
  Write-Output "não verificado: Get-NetIPAddress falhou"
}

function Show-Dns([string]$HostName, [string]$Tipo, [string]$Server) {
  $label = if ($Server) { $Server } else { "sistema" }
  Write-Output "-- $HostName $Tipo $label --"
  try {
    if ($Server) {
      Resolve-DnsName -Name $HostName -Type $Tipo -Server $Server -ErrorAction Stop |
        ForEach-Object {
          if ($_.IPAddress) { $_.IPAddress }
          elseif ($_.NameHost) { $_.NameHost }
          elseif ($_.Strings) { $_.Strings -join "" }
          else { $_.ToString() }
        }
    } else {
      Resolve-DnsName -Name $HostName -Type $Tipo -ErrorAction Stop |
        ForEach-Object {
          if ($_.IPAddress) { $_.IPAddress }
          elseif ($_.NameHost) { $_.NameHost }
          elseif ($_.Strings) { $_.Strings -join "" }
          else { $_.ToString() }
        }
    }
  } catch {
    Write-Output "sem resposta"
  }
}

function Show-Http([string]$HostName, [string]$Mode) {
  $curlArgs = @("-sS", "-o", "NUL", "--max-time", "15",
    "-w", "http_code=%{http_code} remote_ip=%{remote_ip} ssl_verify_result=%{ssl_verify_result} time=%{time_total}")
  if ($Mode -eq "ipv4") { $curlArgs = @("-4") + $curlArgs }
  if ($Mode -eq "ipv6") { $curlArgs = @("-6") + $curlArgs }
  $curlArgs += "https://$HostName/"
  $out = & curl.exe @curlArgs 2>&1 | Out-String
  Write-Output ("curl $Mode ${HostName}: " + $out.Trim())
}

Write-Output "== ns $Apex =="
Show-Dns $Apex "NS" ""
Show-Dns $Apex "NS" "1.1.1.1"

foreach ($HostName in @($Apex, "www.$Apex")) {
  Write-Output "== host $HostName =="
  foreach ($Tipo in @("A", "AAAA", "CNAME", "TXT")) {
    Show-Dns $HostName $Tipo ""
    Show-Dns $HostName $Tipo "1.1.1.1"
  }
  Show-Http $HostName "auto"
  Show-Http $HostName "ipv4"
  Show-Http $HostName "ipv6"
}
