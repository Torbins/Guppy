# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Shared helpers for tools/check-*.ps1: Pascal source scanning + PE imports.

$script:PascalToken = [regex]::new(
  "'''[\s\S]*?'''|'(?:[^'\r\n]|'')*'|\{[\s\S]*?\}|\(\*[\s\S]*?\*\)|//[^\r\n]*",
  [Text.RegularExpressions.RegexOptions]::Compiled)

function Get-RepoRoot { Split-Path -Parent $PSScriptRoot }

# Tracked + new not-ignored GeckoPas files (never firefox/ or llvm-project/).
function Get-TrackedFiles([string[]]$Patterns) {
  Push-Location (Get-RepoRoot)
  try {
    git ls-files --cached --others --exclude-standard -- @Patterns |
      Where-Object { $_ -notmatch '^(firefox|llvm-project)/' -and (Test-Path -LiteralPath $_) } |
      Sort-Object -Unique
  } finally { Pop-Location }
}

# Splits Pascal source into code (comments + string literals blanked, newlines
# kept so offsets/lines stay valid) and a list of string literals with lines.
function Split-PascalSource([string]$Text) {
  $strings = New-Object System.Collections.Generic.List[object]
  $code = $script:PascalToken.Replace($Text, {
      param($m)
      $v = $m.Value
      if ($v.StartsWith("'")) {
        $line = ([regex]::Matches($Text.Substring(0, $m.Index), "`n")).Count + 1
        $strings.Add([pscustomobject]@{ Line = $line; Value = $v })
      }
      [regex]::Replace($v, '[^\r\n]', ' ')
    })
  [pscustomobject]@{ Code = $code; Strings = $strings }
}

function Get-LineNumber([string]$Text, [int]$Index) {
  ([regex]::Matches($Text.Substring(0, $Index), "`n")).Count + 1
}

# DLL names from a PE file's import + delay-import tables (PE32 and PE32+).
function Get-PeImports([string]$Path) {
  $b = [IO.File]::ReadAllBytes($Path)
  if ($b.Length -lt 64 -or $b[0] -ne 0x4D -or $b[1] -ne 0x5A) { throw "not a PE file: $Path" }
  $pe = [BitConverter]::ToInt32($b, 0x3C)
  if ([BitConverter]::ToUInt32($b, $pe) -ne 0x4550) { throw "bad PE signature: $Path" }
  $coff = $pe + 4
  $numSections = [BitConverter]::ToUInt16($b, $coff + 2)
  $optSize = [BitConverter]::ToUInt16($b, $coff + 16)
  $opt = $coff + 20
  $magic = [BitConverter]::ToUInt16($b, $opt)
  $dirBase = if ($magic -eq 0x20B) { $opt + 112 } else { $opt + 96 }
  $secBase = $opt + $optSize
  $sections = for ($i = 0; $i -lt $numSections; $i++) {
    $s = $secBase + $i * 40
    [pscustomobject]@{
      Va = [BitConverter]::ToUInt32($b, $s + 12); VSize = [BitConverter]::ToUInt32($b, $s + 8)
      Raw = [BitConverter]::ToUInt32($b, $s + 20); RawSize = [BitConverter]::ToUInt32($b, $s + 16)
    }
  }
  $toOff = {
    param([uint32]$rva)
    foreach ($s in $sections) {
      $size = [Math]::Max($s.VSize, $s.RawSize)
      if ($rva -ge $s.Va -and $rva -lt $s.Va + $size) { return [int]($rva - $s.Va + $s.Raw) }
    }
    return -1
  }
  $readName = {
    param([uint32]$rva)
    $o = & $toOff $rva
    if ($o -lt 0) { return $null }
    $e = $o; while ($e -lt $b.Length -and $b[$e] -ne 0) { $e++ }
    [Text.Encoding]::ASCII.GetString($b, $o, $e - $o)
  }
  $names = New-Object System.Collections.Generic.List[string]
  # 1 = import table (20-byte descriptors, name RVA at +12)
  $rva = [BitConverter]::ToUInt32($b, $dirBase + 8)
  if ($rva -ne 0) {
    $o = & $toOff $rva
    while ($o -ge 0 -and $o + 20 -le $b.Length) {
      $nameRva = [BitConverter]::ToUInt32($b, $o + 12)
      if ($nameRva -eq 0) { break }
      $n = & $readName $nameRva; if ($n) { $names.Add($n) }
      $o += 20
    }
  }
  # 13 = delay-import table (32-byte descriptors, name RVA at +4)
  $rva = [BitConverter]::ToUInt32($b, $dirBase + 13 * 8)
  if ($rva -ne 0) {
    $o = & $toOff $rva
    while ($o -ge 0 -and $o + 32 -le $b.Length) {
      $nameRva = [BitConverter]::ToUInt32($b, $o + 4)
      if ($nameRva -eq 0) { break }
      $n = & $readName $nameRva; if ($n) { $names.Add($n) }
      $o += 32
    }
  }
  $names | Sort-Object -Unique
}

Export-ModuleMember -Function Get-RepoRoot, Get-TrackedFiles, Split-PascalSource, Get-LineNumber, Get-PeImports
