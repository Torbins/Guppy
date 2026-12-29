# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Staged-register check (PLAN step 66). Validates the "Staged register"
# table in docs/PLAN.md: every row (SR-nn) must carry a triage class
# (a owned / b promoted / c deferred), an owner, the milestone it
# blocks, a test, and a re-measurement date; class-b rows must name a
# promoted substep that exists as a substep heading in the plan; the
# spot-check substeps for steps 16, 40 and 44 (16.e, 40.d, 44.h) must
# exist. The register is the human companion of tools/stub-baseline.txt
# (the machine-checked subset for behavior-less bodies, PLAN 64.h).
#
# Modes: default - check $PlanPath against the register rules.
#   -PlanPath <file>  check an alternate plan file (negative probes).

[CmdletBinding()]
param(
  [string]$PlanPath = ''
)

$ErrorActionPreference = 'Stop'
if (-not $PlanPath) {
  $PlanPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'docs\PLAN.md'
}
if (-not (Test-Path -LiteralPath $PlanPath)) {
  Write-Host "check-staged-register: FAIL plan file not found: $PlanPath"
  exit 1
}

$lines = Get-Content -LiteralPath $PlanPath -Encoding UTF8
$failures = New-Object System.Collections.Generic.List[string]

# Defined substep ids: indented "- NN.x" headings anywhere in the plan.
$defined = @{}
$subRe = [regex]'^\s+-\s+(\d+\.[a-z](?:\.\d+)?)\b'
foreach ($l in $lines) {
  $m = $subRe.Match($l)
  if ($m.Success) { $defined[$m.Groups[1].Value] = $true }
}

# Register rows live between the Staged register heading and the next
# "## " heading.
$inRegister = $false
$rows = @()
$rowRe = [regex]'^\|\s*(SR-\d+)\s*\|'
foreach ($l in $lines) {
  if ($l -match '^###\s+Staged register') { $inRegister = $true; continue }
  if ($inRegister -and $l -match '^##\s') { $inRegister = $false }
  if ($inRegister -and $rowRe.IsMatch($l)) { $rows += $l }
}
if ($rows.Count -eq 0) {
  Write-Host 'check-staged-register: FAIL no SR rows found under the Staged register heading'
  exit 1
}

$seen = @{}
$counts = @{ a = 0; b = 0; c = 0 }
foreach ($l in $rows) {
  $cells = $l.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
  $id = $cells[0]
  if ($seen.ContainsKey($id)) { $failures.Add("$id duplicate row") }
  $seen[$id] = $true
  # Columns: ID | Gap | Class | Owner | Blocks | Test | Date
  if ($cells.Count -ne 7) {
    $failures.Add("$id expected 7 cells, got $($cells.Count): $l")
    continue
  }
  $gap = $cells[1]; $class = $cells[2]; $owner = $cells[3]
  $blocks = $cells[4]; $test = $cells[5]; $date = $cells[6]
  if (-not $gap) { $failures.Add("$id empty Gap") }
  if (-not $owner) { $failures.Add("$id empty Owner") }
  if (-not $blocks) { $failures.Add("$id empty Blocks (use none when nothing is blocked)") }
  if (-not $test) { $failures.Add("$id empty Test") }
  if ($date -notmatch '^\d{4}-\d{2}-\d{2}$') { $failures.Add("$id malformed re-measurement date: $date") }
  $cm = [regex]::Match($class, '^\((.)\)|^([abc])\b')
  $letter = if ($cm.Groups[1].Success) { $cm.Groups[1].Value } else { $cm.Groups[2].Value }
  if ($letter -notin @('a', 'b', 'c')) {
    $failures.Add("$id malformed Class cell: $class")
    continue
  }
  $counts[$letter]++
  if ($letter -eq 'b') {
    $pm = [regex]::Matches($owner, '\b(\d+\.[a-z])\b')
    if ($pm.Count -eq 0) { $failures.Add("$id class b Owner names no promoted substep: $owner") }
    foreach ($p in $pm) {
      if (-not $defined.ContainsKey($p.Groups[1].Value)) {
        $failures.Add("$id promoted substep $($p.Groups[1].Value) has no heading in the plan")
      }
    }
  }
}

# Spot-check steps 16, 40, 44 must end with a promoted substep.
foreach ($need in @('16.e', '40.d', '44.h')) {
  if (-not $defined.ContainsKey($need)) {
    $failures.Add("spot-check substep $need is not defined in the plan")
  }
}

if ($failures.Count -gt 0) {
  foreach ($f in $failures) { Write-Host "check-staged-register: FAIL $f" }
  exit 1
}
Write-Host ("check-staged-register: {0} rows (a {1}, b {2}, c {3}), promoted substeps resolve, spot-checks 16.e/40.d/44.h present PASS" -f $rows.Count, $counts.a, $counts.b, $counts.c)
exit 0
