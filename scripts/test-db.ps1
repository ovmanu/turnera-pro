<#
.SYNOPSIS
  Runs the SQL tests in supabase/tests against the linked (remote) Supabase project.

.DESCRIPTION
  Each test file is a single DO block that always ends with an exception, so every change
  it makes is rolled back. A file passes only if the database reports
  "ERROR: P0001: DB_TESTS_PASSED";
  any other error (FAIL n, constraint missing, permission) is a failure.

  The Supabase CLI asks for confirmation before running SQL that can write on a hosted
  database. Without -Yes the script stops there; -Yes passes --yes to the CLI. Use it
  only with the owner's approval. Requires the project to be linked (supabase link).
  Compatible with Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  ./scripts/test-db.ps1 -Yes
#>
[CmdletBinding()]
param([switch]$Yes)

$ErrorActionPreference = 'Continue'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
$cli = 'supabase@3.7.0'
$files = Get-ChildItem -Path (Join-Path $root 'supabase\tests') -Filter *.sql | Sort-Object Name
if (-not $files) { Write-Host 'No SQL tests found.'; exit 0 }

Push-Location $root
$failed = 0
foreach ($file in $files) {
    $relative = 'supabase/tests/' + $file.Name
    $cliArgs = @('-y', $cli, 'db', 'query', '--remote', '--file', $relative)
    if ($Yes) { $cliArgs += '--yes' }
    $output = (& npx @cliArgs 2>&1 | Out-String)
    # Match the database error (SQLSTATE P0001), not any echo of the SQL text.
    if ($output -match 'ERROR:\s+P0001: DB_TESTS_PASSED') {
        Write-Host "[PASS] $($file.Name)" -ForegroundColor Green
    } else {
        Write-Host "[FAIL] $($file.Name)" -ForegroundColor Red
        Write-Host $output
        $failed++
    }
}
Pop-Location

if ($failed) { Write-Host "$failed SQL test file(s) failed." -ForegroundColor Red; exit 1 }
Write-Host 'All SQL tests passed (all test data rolled back).' -ForegroundColor Green
exit 0
