<#
.SYNOPSIS
  Mirrors open items of docs/BACKLOG.md as GitHub issues (one issue per item).

.DESCRIPTION
  Reads items with the format "- [ ] <ID> <title> (~h) - acceptance: <criteria>"
  from the "Now" and "Next" sections. For each item without an issue whose title
  starts with "<ID> ", it creates one, and optionally adds it to a GitHub Project.
  Ticked items ([x]) and the "Proposed" section are ignored. Existing issues are
  never edited or closed: BACKLOG.md stays the source of truth.

  Dry-run by default: prints what it would do and does not call GitHub.
  Requires GitHub CLI logged in (gh auth login) for -Apply, and the "project"
  scope (gh auth refresh -s project) when -ProjectNumber is used.
  Compatible with Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  ./scripts/sync-github-issues.ps1 -Repo owner/turnera-pro
  ./scripts/sync-github-issues.ps1 -Repo owner/turnera-pro -ProjectNumber 1 -Apply
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repo,
    [int]$ProjectNumber,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$backlog = Join-Path $PSScriptRoot '..\docs\BACKLOG.md'
$lines = Get-Content -LiteralPath $backlog -Encoding UTF8

# Item line: "- [ ] B3 Title (~1.5h) <em dash> acceptance: criteria"
$dash = [char]0x2014
$itemPattern = '^- \[( |x)\] (B\d+) (.+?) \(~[\d.]+h\) ' + $dash + ' acceptance: (.+)$'

$items = New-Object System.Collections.Generic.List[object]
$section = ''
foreach ($line in $lines) {
    if ($line -match '^## (.+)$') { $section = $Matches[1]; continue }
    if ($section -notmatch '^(Now|Next)\b') { continue }
    if ($line -match $itemPattern) {
        if ($Matches[1] -eq 'x') { continue }
        $items.Add([pscustomobject]@{ Id = $Matches[2]; Title = $Matches[3]; Acceptance = $Matches[4] })
    } elseif ($line -match '^- \[') {
        Write-Warning "Line not recognized as a backlog item, skipped: $line"
    }
}
if ($items.Count -eq 0) { Write-Host 'No open items found in Now/Next.'; exit 0 }

$owner = $Repo.Split('/')[0]
$existing = @()
if ($Apply) {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI (gh) is not installed.' }
    gh auth status *> $null
    if ($LASTEXITCODE -ne 0) { throw 'GitHub CLI is not logged in. Run: gh auth login' }
    $json = gh issue list --repo $Repo --state all --limit 500 --json number,title,url
    if ($LASTEXITCODE -ne 0) { throw "Could not list issues of $Repo." }
    $existing = @($json | Out-String | ConvertFrom-Json)
} else {
    Write-Host "DRY-RUN (no GitHub calls). Use -Apply to create issues in $Repo." -ForegroundColor Yellow
}

$created = 0; $skipped = 0
foreach ($item in $items) {
    $title = "$($item.Id) $($item.Title)"
    $match = $existing | Where-Object { $_.title -like "$($item.Id) *" } | Select-Object -First 1
    if ($match) {
        Write-Host "[skip] $title (exists: #$($match.number))"
        $skipped++
        continue
    }
    $body = "**Acceptance:** $($item.Acceptance)`n`nSource of truth: ``docs/BACKLOG.md`` ($($item.Id))."
    if (-not $Apply) {
        $target = if ($ProjectNumber) { " + add to project $ProjectNumber" } else { '' }
        Write-Host "[would create] $title$target"
        continue
    }
    $bodyFile = [System.IO.Path]::GetTempFileName()
    try {
        [System.IO.File]::WriteAllText($bodyFile, $body, (New-Object System.Text.UTF8Encoding $false))
        $url = gh issue create --repo $Repo --title $title --body-file $bodyFile
        if ($LASTEXITCODE -ne 0) { throw "Failed to create issue: $title" }
    } finally { Remove-Item -LiteralPath $bodyFile -ErrorAction SilentlyContinue }
    Write-Host "[created] $title -> $url"
    $created++
    if ($ProjectNumber) {
        gh project item-add $ProjectNumber --owner $owner --url $url | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warning "Issue created but not added to project ${ProjectNumber}: $url" }
    }
}

if ($Apply) { Write-Host "`nDone: $created created, $skipped already existed." }
else { Write-Host "`nDry-run: $($items.Count) open item(s) found." }
