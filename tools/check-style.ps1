# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# AGENTS.md / docs/STYLE.md rules that a scan can enforce (comments ignored):
# - everywhere: no `with`, no `goto`, no `FreeOnTerminate`
# - project sources: MPL-2.0 header; vendored sources keep their notices
# - engine core (src/): no raw `GetMem`/`ReallocMem`, no `FillChar`

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'GpScan.psm1') -Force
$problems = New-Object System.Collections.Generic.List[string]
$opts = [Text.RegularExpressions.RegexOptions]::IgnoreCase

$everywhere = @(
  @{ Name = 'with statement'; Re = '\bwith\s+[\w.\[\]()^]+(\s*,\s*[\w.\[\]()^]+)*\s+do\b' },
  @{ Name = 'goto'; Re = '\bgoto\b' },
  @{ Name = 'FreeOnTerminate'; Re = '\bFreeOnTerminate\b' }
)
$coreOnly = @(
  @{ Name = 'raw GetMem/ReallocMem'; Re = '\b(GetMem|ReallocMem|AllocMem)\s*\(' },
  @{ Name = 'FillChar'; Re = '\bFillChar\s*\(' }
)

$root = Get-RepoRoot
$vendorSources = @('tools/SafeMM/SafeMM.pas', 'tools/SafeMM/SafeMMInstall.pas')
foreach ($f in Get-TrackedFiles @('*.pas', '*.dpr', '*.dpk')) {
  $text = [IO.File]::ReadAllText((Join-Path $root $f))
  $head = ($text -split "`n" | Select-Object -First 5) -join "`n"
  if ($f -notin $vendorSources -and $head -notmatch 'Mozilla Public') {
    $problems.Add("${f}: missing MPL-2.0 header in first 5 lines")
  }
  $code = (Split-PascalSource $text).Code
  $rules = $everywhere
  if ($f -like 'src/*') { $rules = $rules + $coreOnly }
  foreach ($r in $rules) {
    foreach ($m in [regex]::Matches($code, $r.Re, $opts)) {
      $problems.Add("${f}:$(Get-LineNumber $text $m.Index): $($r.Name)")
    }
  }
}

foreach ($f in Get-TrackedFiles @('tools/*.ps1', 'tools/*.psm1')) {
  $head = (Get-Content (Join-Path $root $f) -TotalCount 5) -join "`n"
  if ($head -notmatch 'Mozilla Public') { $problems.Add("${f}: missing MPL-2.0 header in first 5 lines") }
}

if ($problems.Count -gt 0) {
  $problems | ForEach-Object { Write-Host "STYLE: $_" }
  Write-Host "check-style FAIL ($($problems.Count))"
  exit 1
}
Write-Host 'check-style PASS'
exit 0
