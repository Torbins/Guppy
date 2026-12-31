# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$HarfBuzzDll,
  [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) ('Guppy-hb-b31-' + [Guid]::NewGuid().ToString('N')))
)

$ErrorActionPreference = 'Stop'
$dll = (Resolve-Path -LiteralPath $HarfBuzzDll).Path
New-Item -ItemType Directory -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$run = Join-Path $OutDir 'run'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\..\tools\run-tests.ps1') `
  -Filter GpBrowser53Tests -SkipPackages -OutDir $run
if ($LASTEXITCODE -ne 0) { throw 'Browser regression failed.' }
$builds = @(Get-ChildItem (Join-Path $run 'bin') -Filter 'GpBrowser53Tests*.exe')
if ($builds.Count -ne 3) { throw 'Expected browser test executables for all three allocator modes.' }

$positive = Join-Path $OutDir 'harfbuzz'
New-Item -ItemType Directory -Path $positive | Out-Null
Copy-Item -LiteralPath $dll -Destination (Join-Path $positive 'harfbuzz.dll')
foreach ($scenario in 'harfbuzz', 'missing', 'incompatible') {
  $folder = Join-Path $OutDir $scenario
  if ($folder -ne $positive) {
    New-Item -ItemType Directory -Path $folder | Out-Null
  }
  if ($scenario -eq 'incompatible') {
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\version.dll') `
      -Destination (Join-Path $folder 'harfbuzz.dll')
  }
  foreach ($build in $builds) {
    $exe = Join-Path $folder $build.Name
    Copy-Item -LiteralPath $build.FullName -Destination $exe
    $log = "$exe.log"
    # The valid DLL is in the working directory even for the missing-DLL case.
    $proc = Start-Process -FilePath $exe -ArgumentList '--b31', $scenario -WorkingDirectory $positive `
      -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $proc.Handle
    if (-not $proc.WaitForExit(120000)) {
      $proc.Kill()
      throw "$scenario $($build.Name) timed out."
    }
    $text = (Get-Content -Raw $log) + (Get-Content -Raw "$log.err")
    Write-Host "$($build.Name): $text"
    if ($proc.ExitCode -ne 0 -or $text -match '(?m)^\s*FAIL\b|Unexpected Memory Leak' -or
        $text -notmatch "(?m)^B3\.1 $scenario PASS\r?$") {
      throw "$scenario $($build.Name) failed."
    }
  }
}
