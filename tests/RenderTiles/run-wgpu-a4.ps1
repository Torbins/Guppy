# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$WgpuRoot,
  [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) ('Guppy-wgpu-a4-' + [Guid]::NewGuid().ToString('N'))),
  [ValidateSet('Auto', 'D3D12', 'Vulkan')]
  [string]$Backend = 'Auto',
  [string]$HarfBuzzDll,
  [switch]$RequireIntegrated
)

$ErrorActionPreference = 'Stop'
$cl = Get-Command cl.exe -ErrorAction SilentlyContinue
if (-not $cl) { throw 'Run from an x64 Visual Studio Developer PowerShell (cl.exe required).' }
$WgpuRoot = (Resolve-Path -LiteralPath $WgpuRoot).Path
$files = [ordered]@{
  'lib\wgpu_native.dll'     = '5e26249c40dcdac43f5adca3195fcf40e4ec6c67472b38510165f411fcc198e7'
  'include\webgpu\webgpu.h' = '2516cf5a7bec4385bf76ecc550d45015c1e3df77962211f3cef3f57507b2f2c8'
  'include\webgpu\wgpu.h'   = '873faa1c1b63d48e4d866000fc51a163e85d0f7c6c01425c687d3f12d073ff74'
}
foreach ($relative in $files.Keys) {
  $file = Join-Path $WgpuRoot $relative
  $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
  if ($hash -ne $files[$relative]) { throw "Unexpected SHA-256 for pinned v29.0.1.1 file: $file" }
  Write-Host "$relative SHA-256 $hash"
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$probe = Join-Path $OutDir 'wgpu-abi-probe.dll'
Push-Location $OutDir
try {
  & $cl.Source /nologo /TC /LD /W4 /WX /I (Join-Path $WgpuRoot 'include') `
    (Join-Path $PSScriptRoot 'wgpu-abi-probe.c') /link /MACHINE:X64 "/OUT:$probe"
  if ($LASTEXITCODE -ne 0) { throw 'Win64 C ABI probe build failed.' }
} finally { Pop-Location }

Get-CimInstance Win32_VideoController |
  Format-Table Name, DriverVersion, PNPDeviceID -AutoSize | Out-Host
$dllWas = $env:GP_WGPU_A4_DLL
$probeWas = $env:GP_WGPU_A4_ABI_PROBE
$backendWas = $env:GP_WGPU_TEST_BACKEND
$integratedWas = $env:GP_WGPU_TEST_INTEGRATED
$harfBuzzWas = $env:GP_WGPU_REQUIRE_HARFBUZZ
try {
  $env:GP_WGPU_A4_DLL = Join-Path $WgpuRoot 'lib\wgpu_native.dll'
  $env:GP_WGPU_A4_ABI_PROBE = $probe
  $env:GP_WGPU_TEST_BACKEND = $Backend
  $env:GP_WGPU_TEST_INTEGRATED = [string][int]$RequireIntegrated.IsPresent
  $run = Join-Path $OutDir 'run'
  if ($HarfBuzzDll) {
    $bin = Join-Path $run 'bin'
    New-Item -ItemType Directory -Force $bin | Out-Null
    Write-Host "HarfBuzz SHA-256 $((Get-FileHash -LiteralPath $HarfBuzzDll -Algorithm SHA256).Hash)"
    Copy-Item -LiteralPath $HarfBuzzDll -Destination (Join-Path $bin 'harfbuzz.dll') -Force
    $env:GP_WGPU_REQUIRE_HARFBUZZ = '1'
  }
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\..\tools\run-tests.ps1') `
    -Filter GpRenderTilesTests -SkipPackages -OutDir $run
  $status = $LASTEXITCODE
  Get-ChildItem (Join-Path $run 'bin') -Filter 'GpRenderTilesTests*.out.txt' |
    ForEach-Object {
      Write-Host $_.Name
       $lines = Get-Content $_.FullName
       if ($lines -match '^FAIL') {
         $lines | Write-Host
       } else {
         $lines | Where-Object { $_ -match '^(WGPU|SKIP)' } | Write-Host
       }
    }
  exit $status
} finally {
  $env:GP_WGPU_A4_DLL = $dllWas
  $env:GP_WGPU_A4_ABI_PROBE = $probeWas
  $env:GP_WGPU_TEST_BACKEND = $backendWas
  $env:GP_WGPU_TEST_INTEGRATED = $integratedWas
  $env:GP_WGPU_REQUIRE_HARFBUZZ = $harfBuzzWas
}
