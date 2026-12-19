<#
.SYNOPSIS
  Runs the SQL tests in supabase/tests against the linked (remote) Supabase project.

.DESCRIPTION
  Each test file is a single DO block that always ends with an exception, so every change
  it makes is rolled back. Assertions raise 'FAIL <id>: <text>'; the last statement raises
  'DB_TESTS_PASSED'. Each file ends as:
    PASS   the database raised exactly DB_TESTS_PASSED (SQLSTATE P0001)
    FAIL   an assertion raised FAIL <id>
    ERROR  anything else: SQL error, missing object, CLI/network problem, no marker
  Exit code is 1 if any file is not PASS or if there are no test files.

  The hosted database needs consent for SQL that can write. Without -Yes the script stops
  before contacting the database; -Yes passes --yes to the CLI. Use it only with the
  owner's approval. Requires the project to be linked (supabase link).
  -SelfTest checks the output classifier against sample outputs without touching any
  database. Compatible with Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  ./scripts/test-db.ps1 -Yes
  ./scripts/test-db.ps1 -SelfTest
#>
[CmdletBinding()]
param([switch]$Yes, [switch]$SelfTest)

$ErrorActionPreference = 'Continue'
$cli = 'supabase@3.7.0'

# Classifies the CLI output of one test file. The CLI reports the database error inside a
# JSON string, e.g. ...ERROR:  P0001: DB_TESTS_PASSED\nCONTEXT: ... (newline escaped once
# or twice), so the marker must be followed by an escape, a quote, whitespace or the end.
function Get-TestOutcome([string]$output) {
    $end = '(?=\\|"|\s|$)'
    if ($output -match ('ERROR:\s+P0001: DB_TESTS_PASSED' + $end)) {
        return [pscustomobject]@{ Status = 'PASS'; Detail = '' }
    }
    if ($output -match 'ERROR:\s+P0001: (FAIL [^\\"\r\n]+)') {
        return [pscustomobject]@{ Status = 'FAIL'; Detail = $Matches[1] }
    }
    if ($output -match 'HostedMutationConsentRequiredError') {
        return [pscustomobject]@{ Status = 'ERROR'; Detail = 'consent required (run with -Yes)' }
    }
    if ($output -match 'ERROR:\s+([0-9A-Z]{5}): ([^\\"\r\n]+)') {
        return [pscustomobject]@{ Status = 'ERROR'; Detail = "SQL error $($Matches[1]): $($Matches[2])" }
    }
    return [pscustomobject]@{ Status = 'ERROR'; Detail = 'no test marker in the output (CLI, network or project link problem)' }
}

if ($SelfTest) {
    $cases = @(
        @{ Expect = 'PASS'; Text = '{"message":"Failed to run sql query: ERROR:  P0001: DB_TESTS_PASSED\nCONTEXT:  PL/pgSQL"}' },
        @{ Expect = 'PASS'; Text = '\"Failed to run sql query: ERROR:  P0001: DB_TESTS_PASSED\\nCONTEXT:  PL/pgSQL' },
        @{ Expect = 'PASS'; Text = 'ERROR: P0001: DB_TESTS_PASSED' },
        @{ Expect = 'ERROR'; Text = 'ERROR:  P0001: DB_TESTS_PASSED_NOT\nCONTEXT' },
        @{ Expect = 'ERROR'; Text = 'raise exception ''DB_TESTS_PASSED'';' },
        @{ Expect = 'FAIL'; Text = '"Failed to run sql query: ERROR:  P0001: FAIL 3a: stranger reads services\nCONTEXT' },
        @{ Expect = 'ERROR'; Text = '"Failed to run sql query: ERROR:  42P01: relation \"public.nope\" does not exist\n' },
        @{ Expect = 'ERROR'; Text = '{"_tag":"Error","error":{"code":"HostedMutationConsentRequiredError"}}' },
        @{ Expect = 'ERROR'; Text = 'getaddrinfo ENOTFOUND api.supabase.com' },
        @{ Expect = 'ERROR'; Text = '' }
    )
    $bad = 0
    foreach ($c in $cases) {
        $got = Get-TestOutcome $c.Text
        $ok = $got.Status -eq $c.Expect
        if (-not $ok) { $bad++ }
        Write-Host ("[{0}] expect {1,-5} got {2,-5} {3}" -f $(if ($ok) { 'ok' } else { 'BAD' }), $c.Expect, $got.Status, $got.Detail)
    }
    if ($bad) { Write-Host "$bad classifier case(s) wrong." -ForegroundColor Red; exit 1 }
    Write-Host 'Classifier self-test passed (no database used).' -ForegroundColor Green
    exit 0
}

$root = Resolve-Path (Join-Path $PSScriptRoot '..')
$files = @(Get-ChildItem -Path (Join-Path $root 'supabase\tests') -Filter *.sql -File -ErrorAction SilentlyContinue | Sort-Object Name)
if ($files.Count -eq 0) { Write-Host 'No SQL tests found in supabase/tests: nothing was verified.' -ForegroundColor Red; exit 1 }

if (-not $Yes) {
    Write-Host 'The tests run on the hosted database (changes are rolled back). Re-run with -Yes once the owner approves.' -ForegroundColor Yellow
    exit 1
}

$notPassed = 0
Push-Location $root
try {
    foreach ($file in $files) {
        $relative = 'supabase/tests/' + $file.Name
        $cliArgs = @('-y', $cli, 'db', 'query', '--remote', '--file', $relative, '--yes')
        $output = (& npx @cliArgs 2>&1 | Out-String)
        $result = Get-TestOutcome $output
        $color = @{ PASS = 'Green'; FAIL = 'Red'; ERROR = 'Magenta' }[$result.Status]
        Write-Host ("[{0}] {1} {2}" -f $result.Status, $file.Name, $result.Detail) -ForegroundColor $color
        if ($result.Status -ne 'PASS') {
            $notPassed++
            if ($result.Status -eq 'ERROR') { Write-Host $output }
        }
    }
} finally {
    Pop-Location
}

if ($notPassed) { Write-Host "$notPassed of $($files.Count) SQL test file(s) did not pass." -ForegroundColor Red; exit 1 }
Write-Host "All $($files.Count) SQL test file(s) passed (all test data rolled back)." -ForegroundColor Green
exit 0
