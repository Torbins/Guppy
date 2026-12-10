# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Clean out-of-tree build + run of every tests/**/*.dpr and packages/*.dpk.
# No -U search path: each test must name its units, so a missing unit fails.
# Exit code 0 only if every package builds, every test builds, exits 0,
# prints no FAIL line, and reports no memory leak.

[CmdletBinding()]
param(
  [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) ('GeckoPas-tests-' + [Guid]::NewGuid().ToString('N'))),
  [string]$Filter = '*',
  [int]$TimeoutSec = 120,
  [switch]$SkipPackages,
  [switch]$SkipChecks,
  [switch]$Keep
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Namespaces = '-NSSystem;System.Win;Winapi;Vcl;Vcl.Imaging;FMX;Data'
$Dcc = (Get-Command dcc64 -ErrorAction SilentlyContinue)
if ($null -eq $Dcc) { Write-Error 'dcc64 not found on PATH'; exit 2 }

New-Item -ItemType Directory -Force $OutDir | Out-Null
$Bin = Join-Path $OutDir 'bin'
New-Item -ItemType Directory -Force $Bin | Out-Null
$Failures = New-Object System.Collections.Generic.List[string]
$Results = New-Object System.Collections.Generic.List[object]

function Invoke-Dcc([string]$Dir, [string]$Source, [string[]]$Extra, [string]$Log) {
  Push-Location $Dir
  try {
    & $Dcc.Source -B -Q $Namespaces @Extra $Source *> $Log
    return $LASTEXITCODE
  } finally { Pop-Location }
}

function Get-FirstError([string]$Log) {
  $m = Select-String -Path $Log -Pattern '(Error|Fatal)' | Select-Object -First 1
  if ($m) { return $m.Line.Trim() } else { return '(no error line in log)' }
}

function Invoke-Check([string]$Check, [string[]]$CheckArgs) {
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Check) @CheckArgs
  $ok = ($LASTEXITCODE -eq 0)
  $label = ("$Check " + ($CheckArgs -join ' ')).Trim()
  if ($label.Length -gt 40) { $label = $label.Substring(0, 40) + '...' }
  $Results.Add([pscustomobject]@{ Name = $label; Status = $(if ($ok) { 'PASS' } else { 'FAIL' }); Detail = '' })
  if (-not $ok) { $Failures.Add($Check) }
}

Push-Location $Root
try {
  if (-not $SkipChecks) {
    Invoke-Check 'check-style.ps1' @()
    Invoke-Check 'check-no-gecko.ps1' @()
  }

  if (-not $SkipPackages) {
    $pkgDcu = Join-Path $OutDir 'pkg\dcu'; $pkgBpl = Join-Path $OutDir 'pkg\bpl'
    New-Item -ItemType Directory -Force $pkgDcu, $pkgBpl | Out-Null
    foreach ($pkg in 'GeckoPas', 'GeckoPas.Vcl', 'GeckoPas.Fmx') {
      $log = Join-Path $OutDir "pkg\$pkg.log"
      $rc = Invoke-Dcc (Join-Path $Root 'packages') "$pkg.dpk" @("-NU$pkgDcu", "-LE$pkgBpl", "-LN$pkgBpl", "-U$pkgBpl", '-$R+', '-$Q+') $log
      $ok = ($rc -eq 0)
      $Results.Add([pscustomobject]@{ Name = "package $pkg"; Status = $(if ($ok) { 'PASS' } else { 'BUILD FAIL' }); Detail = $(if ($ok) { '' } else { Get-FirstError $log }) })
      if (-not $ok) { $Failures.Add("package $pkg") }
    }
  }

  # tracked + new not-ignored programs, so uncommitted tests are run too
  $tests = git ls-files --cached --others --exclude-standard -- 'tests/*.dpr' | Sort-Object -Unique | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_) -like $Filter }
  foreach ($t in $tests) {
    $name = [IO.Path]::GetFileNameWithoutExtension($t)
    $dir = Join-Path $Root (Split-Path $t -Parent)
    $dcu = Join-Path $OutDir "dcu\$name"
    New-Item -ItemType Directory -Force $dcu | Out-Null
    $log = Join-Path $Bin "$name.build.log"
    $rc = Invoke-Dcc $dir "$name.dpr" @("-E$Bin", "-NU$dcu", '-$R+', '-$Q+') $log
    $exe = Join-Path $Bin "$name.exe"
    if ($rc -ne 0 -or -not (Test-Path $exe)) {
      $Results.Add([pscustomobject]@{ Name = $name; Status = 'BUILD FAIL'; Detail = Get-FirstError $log })
      $Failures.Add($name); continue
    }
    $outFile = Join-Path $Bin "$name.out.txt"
    $proc = Start-Process -FilePath $exe -WorkingDirectory $dir -NoNewWindow -PassThru `
      -RedirectStandardOutput $outFile -RedirectStandardError "$outFile.err"
    $null = $proc.Handle  # PS 5.1: ExitCode stays $null unless the handle is opened while running
    if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
      $proc.Kill()
      $Results.Add([pscustomobject]@{ Name = $name; Status = 'TIMEOUT'; Detail = "> $TimeoutSec s" })
      $Failures.Add($name); continue
    }
    $text = (Get-Content -Raw $outFile) + (Get-Content -Raw "$outFile.err")
    if ($null -eq $text) { $text = '' }
    $status = 'PASS'; $detail = ''
    # conformance suites (tests/WebPlatform) print "<suite>: pass N / fail N / skip N ..."
    $conf = ($text -split "`r?`n" | Where-Object { $_ -match '^\S+: pass \d+ / fail \d+ / skip \d+' } | Select-Object -First 1)
    if ($conf) { $detail = ($conf -replace '^\S+:\s*', '' -replace ' \(total.*$', '') }
    if ($proc.ExitCode -ne 0) { $status = 'FAIL'; $detail = "exit $($proc.ExitCode)" }
    $failLine = ($text -split "`r?`n" | Where-Object { $_ -match '^\s*FAIL\b' } | Select-Object -First 1)
    if ($failLine) { $status = 'FAIL'; $detail = $failLine.Trim() }
    if ($text -match 'Unexpected Memory Leak') {
      $status = 'LEAK'
      $detail = (($text -split "`r?`n" | Where-Object { $_ -match 'bytes:' }) -join ' / ').Trim()
      if ($detail.Length -gt 160) { $detail = $detail.Substring(0, 160) + '...' }
    }
    $Results.Add([pscustomobject]@{ Name = $name; Status = $status; Detail = $detail })
    if ($status -ne 'PASS') { $Failures.Add($name) }
  }

  if (-not $SkipChecks) {
    Invoke-Check 'check-no-gecko.ps1' @('-BinDir', $OutDir)  # PE imports of built exes + bpls
  }
} finally { Pop-Location }

$Results | Format-Table -AutoSize -Wrap | Out-String -Width 220 | Write-Host
$total = $Results.Count
Write-Host ("{0}/{1} passed. Output: {2}" -f ($total - $Failures.Count), $total, $OutDir)
if (-not $Keep -and -not $PSBoundParameters.ContainsKey('OutDir') -and $Failures.Count -eq 0) { Remove-Item -Recurse -Force -LiteralPath $OutDir }
if ($Failures.Count -gt 0) { Write-Host ('FAILED: ' + ($Failures -join ', ')); exit 1 }
exit 0
