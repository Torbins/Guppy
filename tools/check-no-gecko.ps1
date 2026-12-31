# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# PLAN steps 15/62: Guppy must not link or embed Gecko/SpiderMonkey/XPCOM.
# 1. No native sources/binaries tracked outside firefox/ + llvm-project/,
#    except the standalone test-only C ABI probes.
# 2. No Gecko/XPCOM/SpiderMonkey identifiers in Pascal + include code (comments ignored).
# 3. No Gecko runtime DLL names in Pascal + include string literals (external/LoadLibrary).
# 4. With -BinDir: no built .exe/.dll/.bpl imports a Gecko runtime DLL.

[CmdletBinding()]
param([string]$BinDir, [switch]$ListImports)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'GpScan.psm1') -Force
$problems = New-Object System.Collections.Generic.List[string]

$geckoDll = '(?i)\b(xul|mozglue|nss3|nspr4|plc4|plds4|smime3|ssl3|softokn3|freebl3|mozjs[\w-]*|gkcodecs|lgpllibs|mozavcodec|mozavutil)\.dll\b'
# Case-sensitive: Gecko/SpiderMonkey API shapes, not English words.
$geckoIdent = '\b(nsI[A-Z]\w*|nsCOMPtr|nsresult|NS_[A-Z_]{3,}|XPCOM\w*|XRE_\w+|JSContext|JSObject|JSRuntime|JSAutoRealm|jsval|JS::\w+|SpiderMonkey|GuppyShim)\b'

foreach ($f in Get-TrackedFiles @('*')) {
  if ($f -cin @('tests/RenderTiles/wgpu-abi-probe.c', 'tests/Gp.Text/harfbuzz-abi-probe.c')) { continue }
  if ($f -match '(?i)\.(c|cc|cpp|cxx|h|hh|hpp|hxx|lib|a|obj|o|dll|so|dylib|bpl|dcp|dcu|exe)$') {
    $problems.Add("native/binary file tracked: $f")
  }
}

$root = Get-RepoRoot
foreach ($f in Get-TrackedFiles @(
  'src/*.pas', 'src/*.inc', 'packages/*.dpk', 'packages/*.inc',
  'tests/*.pas', 'tests/*.dpr', 'tests/*.inc',
  'samples/*.pas', 'samples/*.dpr', 'samples/*.inc'
)) {
  $text = [IO.File]::ReadAllText((Join-Path $root $f))
  $parts = Split-PascalSource $text
  foreach ($m in [regex]::Matches($parts.Code, $geckoIdent)) {
    $problems.Add("${f}:$(Get-LineNumber $text $m.Index): Gecko identifier '$($m.Value)'")
  }
  foreach ($s in $parts.Strings) {
    if ($s.Value -match $geckoDll) { $problems.Add("${f}:$($s.Line): Gecko DLL in string $($s.Value)") }
  }
}

if ($BinDir) {
  $bins = Get-ChildItem -Path $BinDir -Recurse -File -Include *.exe, *.dll, *.bpl
  foreach ($bin in $bins) {
    $imports = Get-PeImports $bin.FullName
    if ($ListImports) { Write-Host ("{0}: {1}" -f $bin.Name, ($imports -join ', ')) }
    foreach ($dll in $imports) {
      if ($dll -match $geckoDll) { $problems.Add("$($bin.Name) imports $dll") }
    }
  }
  Write-Host "check-no-gecko: scanned imports of $(@($bins).Count) binaries"
}

if ($problems.Count -gt 0) {
  $problems | ForEach-Object { Write-Host "NO-GECKO: $_" }
  Write-Host "check-no-gecko FAIL ($($problems.Count))"
  exit 1
}
Write-Host 'check-no-gecko PASS'
exit 0
