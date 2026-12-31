# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Clean out-of-tree build + run of every tests/**/*.dpr and packages/*.dpk.
# No -U search path: each test must name its units, so a missing unit fails.
# Every *.dcu/*.dcp in the repo tree (and this run's OutDir) is deleted
# before anything is built, so stale IDE/manual-build artifacts can never
# poison a run; the upstream firefox/ submodule and .git are never
# touched.
# Exit code 0 only if every package builds, every test builds, exits 0,
# prints no FAIL line, and reports no memory leak.
# The bounded Test262 subset runs with the default allocator. Use
# -Test262SafeMM to add both guard modes, or -Test262All to run the whole
# runtime tree in all three modes. Set -TimeoutSec to override the
# per-process limit (900 s for default Test262, 3600 s for SafeMM Test262).

[CmdletBinding()]
param(
  [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) ('Guppy-tests-' + [Guid]::NewGuid().ToString('N'))),
  [string]$Filter = '*',
  [int]$TimeoutSec = 120,
  [switch]$SkipPackages,
  [switch]$SkipChecks,
  [switch]$Keep,
  [switch]$Test262All,
  [switch]$Test262SafeMM
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$SafeMMDir = Join-Path $PSScriptRoot 'SafeMM'
if (-not (Test-Path -LiteralPath $SafeMMDir)) { Write-Error "SafeMM not found at $SafeMMDir"; exit 2 }
$Namespaces = '-NSSystem;System.Win;Winapi;Vcl;Vcl.Imaging;FMX;Data'
$Dcc = (Get-Command dcc64 -ErrorAction SilentlyContinue)
if ($null -eq $Dcc) { Write-Error 'dcc64 not found on PATH'; exit 2 }

New-Item -ItemType Directory -Force $OutDir | Out-Null
$Bin = Join-Path $OutDir 'bin'
New-Item -ItemType Directory -Force $Bin | Out-Null
$Failures = New-Object System.Collections.Generic.List[string]
$Results = New-Object System.Collections.Generic.List[object]

function Invoke-Dcc([string]$Dir, [string]$Source, [string[]]$Extra, [string]$Log, [switch]$SafeMM, [switch]$SafeMMHeader, [string]$SafeMMSuffix) {
  $actualSource = $Source
  if ($SafeMM) {
    # $Source is relative to $Dir; resolve it before changing directory.
    $sourcePath = if ([IO.Path]::IsPathRooted($Source)) { $Source } else { Join-Path $Dir $Source }
    $actualSource = Prepare-SafeMMSource $sourcePath $SafeMMSuffix
  }
  Push-Location $Dir
  try {
    $args = @($Extra)
    if ($SafeMM) { $args += @('-U' + $SafeMMDir) }
    if ($SafeMMHeader) { $args += '-DHEADERMODE' }
    if ($SafeMM) { $args += '-DSAFEMM' }
    & $Dcc.Source -B -Q $Namespaces @args $actualSource *> $Log
    return $LASTEXITCODE
  } finally { Pop-Location }
}

function Get-FirstError([string]$Log) {
  $m = Select-String -Path $Log -Pattern '(Error|Fatal)' | Select-Object -First 1
  if ($m) { return $m.Line.Trim() } else { return '(no error line in log)' }
}

# ************************************************************************
function Prepare-SafeMMSource([string]$Source, [string]$Suffix) {
  # Copy the test program into the out-of-tree dir and inject SafeMMInstall as
  # the first unit in the uses clause, so SafeMM becomes the memory manager.
  $name = [IO.Path]::GetFileNameWithoutExtension($Source)
  $dest = Join-Path $OutDir "srcgen\$name$Suffix.dpr"
  New-Item -ItemType Directory -Force (Split-Path -Parent $dest) | Out-Null
  Copy-Item $Source $dest -Force
  $text = [IO.File]::ReadAllText($dest)
  # Insert SafeMMInstall immediately after the `uses` keyword; it is then the
  # first unit named in the project uses clause, as SafeMM requires.
  # Match `uses` only when it starts a line (the actual uses clause), never
  # when it appears inside a string literal or comment elsewhere in the file.
  $text = [regex]::Replace($text, '(?m)^(\s*uses\b)', { param($m) "$($m.Groups[1])`n  SafeMMInstall," }, 1)
  [IO.File]::WriteAllText($dest, $text)
  return $dest
}
# ************************************************************************

function Invoke-Check([string]$Check, [string[]]$CheckArgs) {
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Check) @CheckArgs
  $ok = ($LASTEXITCODE -eq 0)
  $label = ("$Check " + ($CheckArgs -join ' ')).Trim()
  if ($label.Length -gt 40) { $label = $label.Substring(0, 40) + '...' }
  $Results.Add([pscustomobject]@{ Name = $label; Status = $(if ($ok) { 'PASS' } else { 'FAIL' }); Detail = '' })
  if (-not $ok) { $Failures.Add($Check) }
}

# ************************************************************************
function Clear-StaleDcus([string]$Path) {
  # Delete every *.dcu/*.dcp under $Path (recursive), skipping .git and the
  # upstream firefox/ submodule. Old compiled units left by IDE or
  # manual builds must never be able to poison a test run.
  $stack = New-Object System.Collections.Generic.Stack[string]
  $stack.Push($Path)
  $removed = 0
  while ($stack.Count -gt 0) {
    $dir = $stack.Pop()
    foreach ($f in (Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction SilentlyContinue)) {
      if (($f.Extension -ieq '.dcu') -or ($f.Extension -ieq '.dcp')) {
        Remove-Item -LiteralPath $f.FullName -Force
        $removed++
      }
    }
    foreach ($d in (Get-ChildItem -LiteralPath $dir -Directory -Force -ErrorAction SilentlyContinue)) {
      # Skip reparse points (junctions/symlinks): they can cycle or point outside
      # the repo, and .git/firefox are never cleaned.
      if ((($d.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0) -and
          ($d.Name -ne '.git') -and ($d.Name -ne 'firefox')) { $stack.Push($d.FullName) }
    }
  }
  return $removed
}
# ************************************************************************

# Stale compiled units are removed before anything is built (IDE/manual
# builds, reused -OutDir and leftover scratch dirs can all leave them).
$staleCount = Clear-StaleDcus $Root
$staleCount += Clear-StaleDcus $OutDir
if ($staleCount -gt 0) { Write-Host "removed $staleCount stale DCU/DCP file(s) before building" }

Push-Location $Root
try {
  if (-not $SkipChecks) {
    Invoke-Check 'check-style.ps1' @()
    Invoke-Check 'check-no-gecko.ps1' @()
    Invoke-Check 'check-stubs.ps1' @()
    Invoke-Check 'check-staged-register.ps1' @()
  }

  if (-not $SkipPackages) {
    $pkgDcu = Join-Path $OutDir 'pkg\dcu'; $pkgBpl = Join-Path $OutDir 'pkg\bpl'
    New-Item -ItemType Directory -Force $pkgDcu, $pkgBpl | Out-Null
    foreach ($pkg in 'Guppy', 'Guppy.Skia', 'Guppy.Vcl', 'Guppy.Fmx') {
      $log = Join-Path $OutDir "pkg\$pkg.log"
      $rc = Invoke-Dcc (Join-Path $Root 'packages') "$pkg.dpk" @("-NU$pkgDcu", "-LE$pkgBpl", "-LN$pkgBpl", "-U$pkgBpl", '-$R+', '-$Q+') $log
      $ok = ($rc -eq 0)
      $Results.Add([pscustomobject]@{ Name = "package $pkg"; Status = $(if ($ok) { 'PASS' } else { 'BUILD FAIL' }); Detail = $(if ($ok) { '' } else { Get-FirstError $log }) })
      if (-not $ok) { $Failures.Add("package $pkg") }
    }
  }

  # tracked + new not-ignored programs, so uncommitted tests are run too.
  # Tests normally run three times:
  #   1. default     - no SafeMM, FastMM memory-leak reporting (ReportMemoryLeaksOnShutdown)
  #   2. safemm-footer - SafeMM memory manager, footer guard mode (protects writes past block end)
  #   3. safemm-header - SafeMM memory manager, header guard mode (protects reads/writes before block start)
  # Any new failure under SafeMM is a likely hidden memory bug revealed by the guard pages.
  # SafeMM is also slow in proportion to small-allocation churn (see docs/PROGRESS.md
  # "SafeMM cost"): a SafeMM timeout may just mean the test needs -TimeoutSec more
  # time or its hot path needs fewer small allocations.
  $tests = git ls-files --cached --others --exclude-standard -- 'tests/*.dpr' | Sort-Object -Unique | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_) -like $Filter }
  $testPasses = @(
    @{ Name = 'default';     SafeMM = $false; SafeMMHeader = $false },
    @{ Name = 'safemm-footer'; SafeMM = $true;  SafeMMHeader = $false },
    @{ Name = 'safemm-header'; SafeMM = $true;  SafeMMHeader = $true  }
  )
  foreach ($t in $tests) {
    $name = [IO.Path]::GetFileNameWithoutExtension($t)
    $dir = Join-Path $Root (Split-Path $t -Parent)
    $passes = $testPasses
    if ($name -eq 'GpTest262Tests' -and -not ($Test262SafeMM -or $Test262All)) {
      Write-Host 'SKIP GpTest262Tests (safemm-footer, safemm-header): use -Test262SafeMM to include both guard modes'
      $passes = $testPasses | Where-Object { -not $_.SafeMM }
    }
    foreach ($pass in $passes) {
      $passName = $pass.Name
      $dcu = Join-Path $OutDir "dcu\$name\$passName"
      New-Item -ItemType Directory -Force $dcu | Out-Null
      $exeSuffix = if ($passName -eq 'default') { '' } else { ".$passName" }
      $exe = Join-Path $Bin "$name$exeSuffix.exe"
      $log = Join-Path $Bin "$name$exeSuffix.build.log"
      $rc = Invoke-Dcc $dir "$name.dpr" @("-E$Bin", "-NU$dcu", '-$R+', '-$Q+') $log -SafeMM:$pass.SafeMM -SafeMMHeader:$pass.SafeMMHeader -SafeMMSuffix:$exeSuffix
      # dcc64 returns a non-zero exit code for warning-only builds (SafeMM emits
      # several warnings); treat the build as failed only when the exe is missing
      # or the log contains a real Error/Fatal diagnostic.
      $buildError = Get-FirstError $log
      if (-not (Test-Path $exe) -or $buildError -ne '(no error line in log)') {
        $Results.Add([pscustomobject]@{ Name = "$name ($passName)"; Status = 'BUILD FAIL'; Detail = $buildError })
        $Failures.Add("$name ($passName)"); continue
      }
      $outFile = Join-Path $Bin "$name$exeSuffix.out.txt"
      $procArgs = @{ FilePath = $exe; WorkingDirectory = $dir; NoNewWindow = $true; PassThru = $true;
                     RedirectStandardOutput = $outFile; RedirectStandardError = "$outFile.err" }
      $waitSec = $TimeoutSec
      if ($name -eq 'GpTest262Tests') {
        # S7.4_A5/A6 interpret 65,536 eval calls each, which can exceed
        # the interactive per-case default under SafeMM.
        $procArgs['ArgumentList'] = @('--timeout-ms=60000')
        if ($Test262All) {
          $procArgs['ArgumentList'] += @('--all', '--echo')
          Write-Host "GpTest262Tests ($passName): full-tree progress in $outFile"
        }
        # SafeMM spends more time creating and tearing down each fresh realm.
        if (-not $PSBoundParameters.ContainsKey('TimeoutSec')) {
          $waitSec = if ($pass.SafeMM) { 3600 } else { 900 }
        }
      }
      $proc = Start-Process @procArgs
      $null = $proc.Handle  # PS 5.1: ExitCode stays $null unless the handle is opened while running
      if (-not $proc.WaitForExit($waitSec * 1000)) {
        $proc.Kill()
        $Results.Add([pscustomobject]@{ Name = "$name ($passName)"; Status = 'TIMEOUT'; Detail = "> $waitSec s" })
        $Failures.Add("$name ($passName)"); continue
      }
      $stderr = Get-Content -Raw "$outFile.err"
      $text = (Get-Content -Raw $outFile) + $stderr
      if ($null -eq $text) { $text = '' }
      $status = 'PASS'; $detail = ''
      # conformance suites (tests/WebPlatform) print "<suite>: pass N / fail N / skip N ..."
      $conf = ($text -split "`r?`n" | Where-Object { $_ -match '^\S+: pass \d+ / fail \d+ / skip \d+' } | Select-Object -First 1)
      if ($conf) { $detail = ($conf -replace '^\S+:\s*', '' -replace ' \(total.*$', '') }
      if ($proc.ExitCode -ne 0) { $status = 'FAIL'; $detail = "exit $($proc.ExitCode)" }
      if ($proc.ExitCode -eq 124) {
        $wallTimeout = ($text -split "`r?`n" | Where-Object { $_ -like 'GpTest262Tests: hard wall timeout after *' } | Select-Object -Last 1)
        if ($wallTimeout) { $detail = $wallTimeout }
      }
      $failLine = ($text -split "`r?`n" | Where-Object { $_ -match '^\s*FAIL\b' } | Select-Object -First 1)
      if ($failLine) { $status = 'FAIL'; $detail = $failLine.Trim() }
      if ($text -match 'Unexpected Memory Leak') {
        $status = 'LEAK'
        $detail = (($text -split "`r?`n" | Where-Object { $_ -match 'bytes:' }) -join ' / ').Trim()
        if ($detail.Length -gt 160) { $detail = $detail.Substring(0, 160) + '...' }
      }
      if ($pass.SafeMM -and $proc.ExitCode -ne 0) {
        $diagnostic = $stderr -split "`r?`n" |
          Where-Object { $_ -match '^SafeMM (fatal|out of memory): ' } | Select-Object -First 1
        if ($diagnostic) { $detail = $diagnostic }
      }
      $Results.Add([pscustomobject]@{ Name = "$name ($passName)"; Status = $status; Detail = $detail })
      if ($status -ne 'PASS') { $Failures.Add("$name ($passName)") }
    }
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
