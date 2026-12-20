<#
.SYNOPSIS
  Real concurrency test of book_appointment: several parallel bookings of the same free
  slot through the public API must end with exactly one confirmation.

.DESCRIPTION
  1. Setup (SQL as the project owner): creates the active service "__concurrency test__"
     and, if that weekday has no hours, opening hours 09:00-12:00 for a date 29 days ahead.
  2. As anonymous (publishable key), asks get_available_slots for that date and sends
     -Requests parallel book_appointment calls for its first slot.
  3. Expects one HTTP 200 and every other answer HTTP 400 with message SLOT_TAKEN, and
     exactly one active appointment stored for the slot.
  4. Cleanup, always: deletes the test appointments, the test service and the hours it
     added. Real data is not touched, but the test service is visible on the public
     catalog for the few seconds the test runs.

  Writes to the hosted database: needs -Yes, used only with the owner's approval.
  The publishable key comes from -PublishableKey, SUPABASE_PUBLISHABLE_KEY or a prompt.
  Compatible with Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  ./scripts/test-concurrency.ps1 -Yes
#>
[CmdletBinding()]
param(
    [switch]$Yes,
    [ValidateRange(2, 20)][int]$Requests = 5,
    [string]$PublishableKey = $env:SUPABASE_PUBLISHABLE_KEY
)

$ErrorActionPreference = 'Stop'
$cli = 'supabase@3.7.0'
$url = 'https://xrdiyndeealwqtcrcfzx.supabase.co'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')

if (-not $Yes) {
    Write-Host 'This test writes to the hosted database (and cleans up). Re-run with -Yes once the owner approves.' -ForegroundColor Yellow
    exit 1
}
$key = $PublishableKey
if (-not $key) { $key = (Read-Host 'Supabase publishable key (sb_publishable_...)').Trim() }
if ($key -notmatch '^sb_publishable_') { Write-Host 'That is not a publishable key.' -ForegroundColor Red; exit 1 }

# Runs SQL as the project owner through the Supabase CLI and returns the result rows.
function Invoke-Sql([string]$sql) {
    $file = Join-Path ([System.IO.Path]::GetTempPath()) ('turnera-' + [guid]::NewGuid() + '.sql')
    [System.IO.File]::WriteAllText($file, $sql, (New-Object System.Text.UTF8Encoding $false))
    try {
        Push-Location $root
        # The CLI writes progress to stderr; with 'Stop', PowerShell 5.1 would turn that
        # first stderr line into a terminating error and lose the result of SQL that ran.
        $ErrorActionPreference = 'Continue'
        try { $out = (& npx -y $cli db query --remote --file $file --yes 2>&1 | Out-String) }
        finally { Pop-Location; $ErrorActionPreference = 'Stop' }
    } finally { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
    $start = $out.IndexOf('{')
    if ($start -lt 0) { throw "Unexpected CLI output:`n$out" }
    $json = $out.Substring($start) | ConvertFrom-Json
    if ($json._tag -eq 'Error' -or -not ($json.PSObject.Properties.Name -contains 'rows')) { throw "SQL failed:`n$out" }
    return @($json.rows | ForEach-Object { $_ })
}

Add-Type -AssemblyName System.Net.Http
$client = New-Object System.Net.Http.HttpClient
$client.DefaultRequestHeaders.Add('apikey', $key)

function New-RpcRequest([string]$name, [hashtable]$body) {
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, "$url/rest/v1/rpc/$name")
    $req.Content = New-Object System.Net.Http.StringContent(($body | ConvertTo-Json -Compress), [System.Text.Encoding]::UTF8, 'application/json')
    return $req
}

$serviceId = $null
$addedWeekday = $null
$failed = $false
try {
    Write-Host '== Setup (owner SQL)' -ForegroundColor Cyan
    $setup = Invoke-Sql @"
with d as (select ((now() at time zone 'America/Argentina/Buenos_Aires')::date + 29) as day),
svc as (
  insert into public.services (name, duration_minutes, price, active)
  values ('__concurrency test__', 30, 0, true) returning id
),
hours as (
  insert into public.business_hours (weekday, opens_at, closes_at)
  select extract(dow from day)::smallint, '09:00', '12:00' from d
  on conflict (weekday) do nothing returning weekday
)
select (select id from svc) as service_id, (select day from d) as day,
       (select weekday from hours) as added_weekday;
"@
    $serviceId = [long]$setup[0].service_id
    $day = [string]$setup[0].day
    $addedWeekday = $setup[0].added_weekday
    Write-Host "service $serviceId, date $day, hours added for weekday: $(if ($null -ne $addedWeekday) { $addedWeekday } else { 'no (already set)' })"

    $slotsResp = $client.SendAsync((New-RpcRequest 'get_available_slots' @{ p_service_id = $serviceId; p_date = $day })).Result
    $slotsText = $slotsResp.Content.ReadAsStringAsync().Result
    if (-not $slotsResp.IsSuccessStatusCode) { throw "get_available_slots failed: $slotsText" }
    # ForEach-Object unrolls the array: in PS 5.1 ConvertFrom-Json emits it as a single object.
    $slots = @(($slotsText | ConvertFrom-Json) | ForEach-Object { $_ })
    if ($slots.Count -eq 0) { throw "No free slot on $day to test with." }
    $slot = [string]$slots[0].starts_at
    Write-Host "slot: $slot"

    Write-Host "== $Requests parallel bookings of the same slot (anon)" -ForegroundColor Cyan
    $tasks = @(1..$Requests | ForEach-Object {
        $client.SendAsync((New-RpcRequest 'book_appointment' @{
            p_service_id = $serviceId; p_starts_at = $slot
            p_customer_name = "Concurrency $_"; p_customer_phone = '1100000000'
            p_customer_email = 'concurrency@example.com'
        }))
    })
    [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$tasks)
    $ok = 0; $taken = 0; $other = 0
    foreach ($t in $tasks) {
        $status = [int]$t.Result.StatusCode
        $text = $t.Result.Content.ReadAsStringAsync().Result
        if ($status -eq 200) { $ok++ }
        elseif ($status -eq 400 -and $text -match '"message"\s*:\s*"SLOT_TAKEN"') { $taken++ }
        else { $other++; Write-Host "unexpected answer: $status $text" -ForegroundColor Red }
    }
    Write-Host "confirmed: $ok, SLOT_TAKEN: $taken, other: $other"

    $stored = Invoke-Sql "select count(*)::int as n from public.appointments where service_id = $serviceId and status = 'active';"
    $n = [int]$stored[0].n
    Write-Host "active appointments stored: $n"

    if ($ok -ne 1 -or $taken -ne ($Requests - 1) -or $other -ne 0 -or $n -ne 1) { $failed = $true }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    $failed = $true
} finally {
    if ($serviceId) {
        Write-Host '== Cleanup (owner SQL)' -ForegroundColor Cyan
        $hoursCleanup = if ($null -ne $addedWeekday) { "delete from public.business_hours where weekday = $addedWeekday;" } else { '' }
        try {
            $left = Invoke-Sql @"
delete from public.appointments where service_id = $serviceId;
delete from public.services where id = $serviceId;
$hoursCleanup
select (select count(*)::int from public.services where id = $serviceId) as services_left;
"@
            Write-Host "cleanup done (test service rows left: $($left[0].services_left))"
        } catch {
            Write-Host "CLEANUP FAILED, remove service $serviceId by hand: $($_.Exception.Message)" -ForegroundColor Red
            $failed = $true
        }
    }
    $client.Dispose()
}

if ($failed) { Write-Host 'Concurrency test FAILED.' -ForegroundColor Red; exit 1 }
Write-Host "Concurrency test passed: $Requests parallel requests, one booking." -ForegroundColor Green
exit 0
