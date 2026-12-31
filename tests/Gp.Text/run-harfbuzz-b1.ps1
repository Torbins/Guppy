# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$HarfBuzzSource,
  [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) ('Guppy-hb-b1-' + [Guid]::NewGuid().ToString('N')))
)

$ErrorActionPreference = 'Stop'
$cl = Get-Command cl.exe -ErrorAction SilentlyContinue
$cmake = Get-Command cmake.exe -ErrorAction SilentlyContinue
if (-not $cl -or -not $cmake -or $env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
  throw 'Run from an x64 Visual Studio Developer PowerShell with CMake and Ninja on PATH.'
}
$source = (Resolve-Path -LiteralPath $HarfBuzzSource).Path
$revision = git -C $source rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $revision -ne 'b42511e071162fe76102f613a6ccc009726c99af') {
  throw 'Expected the HarfBuzz 12.3.2 source revision.'
}
$changes = git -C $source status --porcelain --untracked-files=all
if ($LASTEXITCODE -ne 0 -or $changes) { throw 'Use a clean HarfBuzz checkout.' }

$fixture = Join-Path $source 'test\shape\data\in-house\fonts\TTC.ttc'
$fixtureHash = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash
if ($fixtureHash -ne 'a8521588045ed5f1f8b07eecaac06ed3186c644655bfac00dd4507cd316fbdc5') {
  throw 'Unexpected collection fixture SHA-256.'
}
Write-Host "HARFBUZZ source $revision; fixture SHA-256 $fixtureHash"

New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$build = Join-Path $OutDir 'build'
& $cmake.Source -S $source -B $build -G Ninja -DCMAKE_BUILD_TYPE=Release `
  -DBUILD_SHARED_LIBS=ON -DHB_BUILD_SUBSET=OFF -DHB_BUILD_UTILS=OFF
if ($LASTEXITCODE -ne 0) { throw 'HarfBuzz configure failed.' }
& $cmake.Source --build $build --target harfbuzz
if ($LASTEXITCODE -ne 0) { throw 'HarfBuzz build failed.' }
$dll = Join-Path $build 'harfbuzz.dll'
Write-Host "HARFBUZZ DLL SHA-256 $((Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash)"

$probe = Join-Path $OutDir 'harfbuzz-abi-probe.dll'
Push-Location $OutDir
try {
  & $cl.Source /nologo /TC /LD /W4 /WX /I (Join-Path $source 'src') `
    (Join-Path $PSScriptRoot 'harfbuzz-abi-probe.c') /link /MACHINE:X64 "/OUT:$probe"
  if ($LASTEXITCODE -ne 0) { throw 'Win64 C ABI probe build failed.' }
} finally { Pop-Location }

$settings = @{
  GP_HB_B1_REQUIRED = '1'
  GP_HB_B1_DLL = $dll
  GP_HB_B1_PROBE = $probe
  GP_HB_B1_FIXTURE = $fixture
}
$previous = @{}
try {
  foreach ($name in $settings.Keys) {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name)
    [Environment]::SetEnvironmentVariable($name, $settings[$name])
  }
  $run = Join-Path $OutDir 'run'
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\..\tools\run-tests.ps1') `
    -Filter GpTextHarfBuzzTests -SkipPackages -OutDir $run -Keep
  $status = $LASTEXITCODE
  Get-ChildItem (Join-Path $run 'bin') -Filter 'GpTextHarfBuzzTests*.out.txt' |
    ForEach-Object {
      Write-Host $_.Name
      Get-Content $_.FullName | Write-Host
    }
  exit $status
} finally {
  foreach ($name in $previous.Keys) {
    [Environment]::SetEnvironmentVariable($name, $previous[$name])
  }
}
