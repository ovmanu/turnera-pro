<#
.SYNOPSIS
  Mirrors open items of docs/BACKLOG.md as GitHub issues (one issue per item).

.DESCRIPTION
  Reads items with the format "- [ ] <ID> <title> (~h) - acceptance: <criteria>"
  from the "Now" and "Next" sections. For each item without an issue whose title
  starts with "<ID> ", it creates one, and optionally adds it to a GitHub Project.
  With -ProjectNumber, existing issues missing from the project are added too
  (re-run to repair a board: item-add was once seen to exit 0 without persisting).
  Ticked items ([x]) and the "Proposed" section are ignored. Existing issues are
  never closed or reopened. With -Update, open issues whose title or body differ from
  the backlog are rewritten from it (one way: edits made on GitHub are overwritten);
  without it they are only reported. BACKLOG.md stays the source of truth.

  Dry-run by default: prints what it would do and does not call GitHub.
  Requires GitHub CLI logged in (gh auth login) for -Apply, and the "project"
  scope (gh auth refresh -s project) when -ProjectNumber is used.
  Compatible with Windows PowerShell 5.1 and PowerShell 7.

.EXAMPLE
  ./scripts/sync-github-issues.ps1 -Repo owner/turnera-pro
  ./scripts/sync-github-issues.ps1 -Repo owner/turnera-pro -ProjectNumber 1 -Apply
  ./scripts/sync-github-issues.ps1 -Repo owner/turnera-pro -ProjectNumber 1 -Apply -Update
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repo,
    [int]$ProjectNumber,
    [switch]$Apply,
    [switch]$Update
)

$ErrorActionPreference = 'Stop'
$backlog = Join-Path $PSScriptRoot '..\docs\BACKLOG.md'
$lines = Get-Content -LiteralPath $backlog -Encoding UTF8

# Item line: "- [ ] B3 Title (~1.5h) <em dash> acceptance: criteria"
$dash = [char]0x2014
$enDash = [char]0x2013
# Estimate is a number or a range: (~1h) or (~1-1.5h) with an en dash.
$itemPattern = '^- \[( |x)\] (B\d+) (.+?) \(~[\d.]+(?:' + $enDash + '[\d.]+)?h\) ' + $dash + ' acceptance: (.+)$'

$items = New-Object System.Collections.Generic.List[object]
$section = ''
foreach ($line in $lines) {
    if ($line -match '^## (.+)$') { $section = $Matches[1]; continue }
    if ($section -notmatch '^(Now|Next)\b') { continue }
    if ($line -match $itemPattern) {
        if ($Matches[1] -eq 'x') { continue }
        $items.Add([pscustomobject]@{ Id = $Matches[2]; Title = $Matches[3]; Acceptance = $Matches[4] })
    } elseif ($line -match '^- \[( |x)\] B\d+') {
        # R items (owner review checkpoints) are not mirrored; malformed B items are reported.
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
    $json = gh issue list --repo $Repo --state all --limit 500 --json number,title,url,body,state
    if ($LASTEXITCODE -ne 0) { throw "Could not list issues of $Repo." }
    # ForEach-Object unrolls the array: in PS 5.1 ConvertFrom-Json emits it as a single object.
    $existing = @(($json | Out-String | ConvertFrom-Json) | ForEach-Object { $_ })
    $onBoard = @()
    if ($ProjectNumber) {
        $boardJson = gh project item-list $ProjectNumber --owner $owner --limit 500 --format json
        if ($LASTEXITCODE -ne 0) { throw "Could not list items of project $ProjectNumber." }
        $onBoard = @(($boardJson | Out-String | ConvertFrom-Json).items | ForEach-Object { $_.content.url })
    }
} else {
    Write-Host "DRY-RUN (no GitHub calls). Use -Apply to create issues in $Repo." -ForegroundColor Yellow
}

$created = 0; $skipped = 0; $updated = 0
foreach ($item in $items) {
    $title = "$($item.Id) $($item.Title)"
    $match = $existing | Where-Object { $_.title -like "$($item.Id) *" } | Select-Object -First 1
    $body = "**Acceptance:** $($item.Acceptance)`n`nSource of truth: ``docs/BACKLOG.md`` ($($item.Id))."
    if ($match) {
        $stale = ($match.title -ne $title) -or ($match.body.Trim() -ne $body.Trim())
        if ($Update -and $stale -and $match.state -eq 'OPEN') {
            $bodyFile = [System.IO.Path]::GetTempFileName()
            try {
                [System.IO.File]::WriteAllText($bodyFile, $body, (New-Object System.Text.UTF8Encoding $false))
                gh issue edit $match.number --repo $Repo --title $title --body-file $bodyFile | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "Failed to update issue #$($match.number)" }
            } finally { Remove-Item -LiteralPath $bodyFile -ErrorAction SilentlyContinue }
            Write-Host "[updated] $title (#$($match.number))"
            $updated++
        } else {
            $note = if ($stale) { if ($match.state -ne 'OPEN') { ', closed: not updated' } else { ', differs from backlog: use -Update' } } else { '' }
            Write-Host "[skip] $title (exists: #$($match.number)$note)"
        }
        $skipped++
        if ($ProjectNumber -and ($onBoard -notcontains $match.url)) {
            gh project item-add $ProjectNumber --owner $owner --url $match.url | Out-Null
            if ($LASTEXITCODE -eq 0) { Write-Host "  [added to project] $($match.url)" }
            else { Write-Warning "Could not add to project ${ProjectNumber}: $($match.url)" }
        }
        continue
    }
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

if ($Apply) { Write-Host "`nDone: $created created, $skipped already existed ($updated updated)." }
else { Write-Host "`nDry-run: $($items.Count) open item(s) found." }
