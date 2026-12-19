<#
.SYNOPSIS
  Manual smoke test of the Supabase REST API as anonymous user and as the owner.

.DESCRIPTION
  1. As anonymous: reading services must be denied.
  2. Logs in as the owner (email and password are asked in the terminal, never stored).
  3. As owner: creates a sample service and Monday hours if missing, lists services and hours.
  4. As owner: tries to insert an appointment directly, which must be denied
     (appointments are created only through book_appointment, B6).
  The sample data is kept on purpose: later items (B5-B7) need a service and hours.
  The publishable key is public by design (it ships in the frontend); access is controlled
  by RLS and grants. It is read from -PublishableKey, the SUPABASE_PUBLISHABLE_KEY
  environment variable, the git-ignored .env file (see .env.example) or a prompt, so no key
  literal lives in the repository. Note: verify.ps1 scans the whole working tree, so a
  local .env makes its gitleaks step fail; prefer the variable or the prompt. Compatible with Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  ./scripts/try-api.ps1
#>
[CmdletBinding()]
param([string]$PublishableKey = $env:SUPABASE_PUBLISHABLE_KEY)

$ErrorActionPreference = 'Stop'
$url = 'https://xrdiyndeealwqtcrcfzx.supabase.co'
$key = $PublishableKey
$envFile = Join-Path $PSScriptRoot '..\.env'
if (-not $key -and (Test-Path $envFile)) {
    $line = Get-Content $envFile | Where-Object { $_ -match '^\s*SUPABASE_PUBLISHABLE_KEY\s*=' } | Select-Object -First 1
    if ($line) { $key = ($line -split '=', 2)[1].Trim().Trim('"') }
}
if (-not $key) {
    # Public value: Supabase dashboard > Project Settings > API Keys > Publishable key.
    $key = (Read-Host 'Supabase publishable key (sb_publishable_...)').Trim()
}
if ($key -notmatch '^sb_publishable_') {
    Write-Host 'That is not a publishable key. Never use the secret/service role key here.' -ForegroundColor Red
    exit 1
}

function Invoke-Api($method, $path, $token, $body) {
    $headers = @{ apikey = $key; Prefer = 'return=representation' }
    if ($token) { $headers.Authorization = "Bearer $token" }
    $params = @{ Method = $method; Uri = "$url$path"; Headers = $headers; ContentType = 'application/json' }
    if ($body) { $params.Body = ($body | ConvertTo-Json -Compress) }
    try {
        $result = Invoke-RestMethod @params
        return [pscustomobject]@{ Ok = $true; Data = $result; Error = $null }
    } catch {
        $detail = if ($_.ErrorDetails) { $_.ErrorDetails.Message } else { $_.Exception.Message }
        return [pscustomobject]@{ Ok = $false; Data = $null; Error = $detail }
    }
}

function Write-Check($label, $passed, $detail) {
    $status = if ($passed) { 'OK  ' } else { 'FAIL' }
    $color = if ($passed) { 'Green' } else { 'Red' }
    Write-Host "[$status] $label" -ForegroundColor $color
    if ($detail) { Write-Host "       $detail" -ForegroundColor DarkGray }
}

Write-Host "`n1. Anonymous user (public page)" -ForegroundColor Cyan
$r = Invoke-Api GET '/rest/v1/services?select=*'
Write-Check 'Anonymous cannot read services' (-not $r.Ok) $r.Error

Write-Host "`n2. Owner login" -ForegroundColor Cyan
$email = Read-Host 'Owner email'
$secure = Read-Host 'Owner password' -AsSecureString
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try { $password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
$login = Invoke-Api POST '/auth/v1/token?grant_type=password' $null @{ email = $email; password = $password }
$password = $null
if (-not $login.Ok) { Write-Check 'Login' $false $login.Error; exit 1 }
$token = $login.Data.access_token
Write-Check 'Login' $true "Session for $($login.Data.user.email)"

Write-Host "`n3. Owner manages services and hours" -ForegroundColor Cyan
$existing = Invoke-Api GET '/rest/v1/services?select=id&name=eq.Corte%20de%20pelo' $token
if ($existing.Ok -and @($existing.Data).Count -eq 0) {
    $r = Invoke-Api POST '/rest/v1/services' $token @{ name = 'Corte de pelo'; duration_minutes = 30; price = 5000 }
    Write-Check 'Create service "Corte de pelo" (30 min, 5000)' $r.Ok $r.Error
}
$hours = Invoke-Api GET '/rest/v1/business_hours?select=*&weekday=eq.1' $token
if ($hours.Ok -and @($hours.Data).Count -eq 0) {
    $r = Invoke-Api POST '/rest/v1/business_hours' $token @{ weekday = 1; opens_at = '09:00'; closes_at = '18:00' }
    Write-Check 'Create Monday hours 09:00-18:00' $r.Ok $r.Error
}
$r = Invoke-Api GET '/rest/v1/services?select=id,name,duration_minutes,price,active&order=id' $token
Write-Check 'Owner reads services' $r.Ok $r.Error
if ($r.Ok) { $r.Data | Format-Table -AutoSize | Out-String | Write-Host }
$r = Invoke-Api GET '/rest/v1/business_hours?select=*&order=weekday' $token
Write-Check 'Owner reads business hours (weekday 1 = Monday)' $r.Ok $r.Error
if ($r.Ok) { $r.Data | Format-Table -AutoSize | Out-String | Write-Host }

Write-Host "4. Owner cannot bypass the booking rules" -ForegroundColor Cyan
$r = Invoke-Api POST '/rest/v1/appointments' $token @{
    service_id = 1; service_name = 'x'; service_duration_minutes = 30; service_price = 0
    customer_name = 'Test'; customer_phone = '1100000000'
    starts_at = '2030-01-07T10:00:00-03:00'; ends_at = '2030-01-07T10:30:00-03:00'
}
Write-Check 'Owner cannot insert appointments directly' (-not $r.Ok) $r.Error

Write-Host "`nDone. The sample service and Monday hours stay in the database for B5-B7." -ForegroundColor Cyan
