<#
.SYNOPSIS
  Full verification for a product. Run before reporting any task as done.

.DESCRIPTION
  Auto-detects what the repo contains and runs the matching checks:
    .NET     : build (warnings as errors), test, CSharpier format check, vulnerable packages
    Node     : build, test, lint (only scripts that exist in package.json), npm audit (prod, high+)
    Secrets  : gitleaks on the working tree
  Every step ends as PASS, FAIL or SKIP (with reason). SKIP is not a pass:
  it means the check did not run. Exit code is 1 if any step failed.

.EXAMPLE
  ./scripts/verify.ps1
  ./scripts/verify.ps1 -Offline     # skips checks that need network (vulnerability audits)
#>
[CmdletBinding()]
param([switch]$Offline)

$ErrorActionPreference = 'Continue'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Set-Location $root
$results = New-Object System.Collections.Generic.List[object]

function Add-Result($name, $status, $detail = '') {
    $results.Add([pscustomobject]@{ Step = $name; Status = $status; Detail = $detail })
    $color = @{ PASS = 'Green'; FAIL = 'Red'; SKIP = 'Yellow' }[$status]
    Write-Host ("[{0}] {1} {2}" -f $status, $name, $detail) -ForegroundColor $color
}

# Runs one native command. PASS only if the process started and exited with 0.
# $LASTEXITCODE is cleared first: if the program cannot start (not found, access
# denied, invalid image), PowerShell does not update it and a stale 0 from the
# previous step would otherwise be read as success.
function Invoke-Step($name, [scriptblock]$cmd) {
    Write-Host "`n=== $name ===" -ForegroundColor Cyan
    $global:LASTEXITCODE = $null
    try {
        $ErrorActionPreference = 'Stop'
        & $cmd
    } catch {
        Add-Result $name 'FAIL' ("could not run: " + $_.Exception.Message)
        return
    } finally {
        $ErrorActionPreference = 'Continue'
    }
    $code = $global:LASTEXITCODE
    if ($null -eq $code) { Add-Result $name 'FAIL' 'no exit code: the program did not run' }
    elseif ($code -eq 0) { Add-Result $name 'PASS' }
    else { Add-Result $name 'FAIL' "exit code $code" }
}

function Test-Tool($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

$exclude = '\\(node_modules|bin|obj|dist|\.angular|\.git)\\'

# ---------- .NET ----------
$sln = Get-ChildItem -Recurse -Depth 2 -Include *.sln, *.slnx -File | Where-Object { $_.FullName -notmatch $exclude } | Select-Object -First 1
if ($sln) {
    if (Test-Tool dotnet) {
        Invoke-Step 'dotnet build' { dotnet build $sln.FullName -nologo -warnaserror --verbosity minimal }
        Invoke-Step 'dotnet test' { dotnet test $sln.FullName -nologo --no-build --verbosity minimal }
        if (Test-Tool csharpier) { Invoke-Step 'csharpier check' { csharpier check . } }
        else { Add-Result 'csharpier check' 'SKIP' 'csharpier not installed (dotnet tool install -g csharpier)' }
        if ($Offline) { Add-Result 'dotnet vulnerable packages' 'SKIP' '-Offline' }
        else {
            Write-Host "`n=== dotnet vulnerable packages ===" -ForegroundColor Cyan
            $out = dotnet list $sln.FullName package --vulnerable --include-transitive 2>&1 | Out-String
            Write-Host $out
            if ($LASTEXITCODE -ne 0) { Add-Result 'dotnet vulnerable packages' 'FAIL' 'command failed (network or restore?)' }
            elseif ($out -match 'has the following vulnerable packages|tiene los siguientes paquetes vulnerables') { Add-Result 'dotnet vulnerable packages' 'FAIL' 'vulnerable packages found' }
            else { Add-Result 'dotnet vulnerable packages' 'PASS' }
        }
    } else { Add-Result '.NET checks' 'SKIP' 'solution found but dotnet is not installed' }
} else { Add-Result '.NET checks' 'SKIP' 'no .sln/.slnx found' }

# ---------- Node ----------
$pkgs = Get-ChildItem -Recurse -Depth 2 -Filter package.json -File | Where-Object { $_.FullName -notmatch $exclude }
if (-not $pkgs) { Add-Result 'Node checks' 'SKIP' 'no package.json found' }
foreach ($pkg in $pkgs) {
    $dir = $pkg.DirectoryName
    $label = 'node:' + (Resolve-Path -Relative $dir)
    if (-not (Test-Tool npm)) { Add-Result $label 'SKIP' 'npm not installed'; continue }
    if (-not (Test-Path (Join-Path $dir 'node_modules'))) { Add-Result $label 'FAIL' 'node_modules missing: run npm ci'; continue }
    $scripts = (Get-Content $pkg.FullName -Raw | ConvertFrom-Json).scripts
    Push-Location $dir
    foreach ($s in 'build', 'test', 'lint') {
        if ($scripts -and $scripts.PSObject.Properties.Name -contains $s) {
            $npmArgs = if ($s -eq 'test') { @('test', '--', '--watch=false') } else { @('run', $s) }
            Invoke-Step "$label npm $s" { npm @npmArgs }
        } else { Add-Result "$label npm $s" 'SKIP' "no '$s' script in package.json" }
    }
    if ($Offline) { Add-Result "$label npm audit" 'SKIP' '-Offline' }
    else { Invoke-Step "$label npm audit" { npm audit --omit=dev --audit-level=high } }
    Pop-Location
}

# ---------- Secrets ----------
if (Test-Tool gitleaks) { Invoke-Step 'gitleaks (working tree)' { gitleaks dir . --no-banner --redact } }
else { Add-Result 'gitleaks' 'SKIP' 'gitleaks not installed' }

# ---------- Summary ----------
Write-Host "`n=== Summary ===" -ForegroundColor Cyan
$results | Format-Table -AutoSize | Out-String | Write-Host
$failed = @($results | Where-Object Status -eq 'FAIL').Count
$skipped = @($results | Where-Object Status -eq 'SKIP').Count
if ($failed) { Write-Host "VERIFICATION FAILED: $failed step(s) failed, $skipped skipped." -ForegroundColor Red; exit 1 }
Write-Host "Verification passed ($skipped step(s) skipped: skipped means NOT checked)." -ForegroundColor Green
exit 0
