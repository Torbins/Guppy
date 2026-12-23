# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Shared helpers for tools/check-*.ps1: Pascal source scanning + PE imports.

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

# Blanks comments + string literals in one length-preserving pass (newlines
# kept, so offsets/lines stay valid) and records every blanked span with its
# kind (comment|string) and start offset. Hand-written single pass; the old
# regex alternative for '''...''' text blocks misfired on '''' quote literals
# (string-with-one-quote) and swallowed everything up to the next ''' far
# later in the file. Rules verified against dcc64 37.0 (isolated probes):
# - // comment runs to EOL; { comment } runs to the next } (repo convention:
#   may span lines; unterminated -> left as code); (* comment *) runs to the
#   next *) (unterminated -> left as code).
# - ''' immediately followed by a newline opens a text block, closed by the
#   first line whose first non-space chars are ''' (dcc64 E2658: no
#   non-whitespace before the closing quotes); unterminated -> blank to EOF.
# - Any other ' opens a single-line string in which '' is an escaped quote;
#   a raw newline before the closing quote means unterminated -> left as code.
function Get-PascalBlanked([string]$Text) {
  $regions = New-Object System.Collections.Generic.List[object]
  $n = $Text.Length
  $sb = New-Object System.Text.StringBuilder $n
  $special = @([char]'/', [char]'{', [char]'(', [char]"'")
  $quoteNL = @([char]"'", [char]"`r", [char]"`n")
  $i = 0
  while ($i -lt $n) {
    $j = $Text.IndexOfAny($special, $i)
    if ($j -lt 0) { $null = $sb.Append($Text, $i, $n - $i); break }
    if ($j -gt $i) { $null = $sb.Append($Text, $i, $j - $i) }
    $c = $Text[$j]
    if ($c -eq '/' -and ($j + 1) -lt $n -and $Text[$j + 1] -eq '/') {
      $k = $Text.IndexOf("`n", $j)
      if ($k -lt 0) { $k = $n }
      $regions.Add([pscustomobject]@{ Start = $j; Length = $k - $j; Kind = 'comment' })
      $null = $sb.Append(' ', $k - $j)
      $i = $k
      continue
    }
    if ($c -eq '{') {
      $k = $Text.IndexOf('}', $j + 1)
      if ($k -ge 0) {
        $len = $k + 1 - $j
        $regions.Add([pscustomobject]@{ Start = $j; Length = $len; Kind = 'comment' })
        $null = $sb.Append([regex]::Replace($Text.Substring($j, $len), '[^\r\n]', ' '))
        $i = $k + 1
        continue
      }
      $null = $sb.Append($c); $i = $j + 1; continue # unterminated: left as code
    }
    if ($c -eq '(' -and ($j + 1) -lt $n -and $Text[$j + 1] -eq '*') {
      $k = $Text.IndexOf('*)', $j + 2)
      if ($k -ge 0) {
        $len = $k + 2 - $j
        $regions.Add([pscustomobject]@{ Start = $j; Length = $len; Kind = 'comment' })
        $null = $sb.Append([regex]::Replace($Text.Substring($j, $len), '[^\r\n]', ' '))
        $i = $k + 2
        continue
      }
      $null = $sb.Append($c); $i = $j + 1; continue # unterminated: left as code
    }
    if ($c -eq "'") {
      # Text block: ''' + newline (dcc64), closed at a line-leading '''.
      if (($j + 3) -lt $n -and $Text[$j + 1] -eq "'" -and $Text[$j + 2] -eq "'" -and
          ($Text[$j + 3] -eq "`r" -or $Text[$j + 3] -eq "`n")) {
        $k = $j + 3
        if ($Text[$k] -eq "`r") { $k++ }
        if (($k -lt $n) -and ($Text[$k] -eq "`n")) { $k++ }
        $closeEnd = -1
        while ($k -lt $n) {
          $p = $k
          while ($p -lt $n -and ($Text[$p] -eq ' ' -or $Text[$p] -eq "`t")) { $p++ }
          if (($p + 2) -lt $n -and $Text[$p] -eq "'" -and $Text[$p + 1] -eq "'" -and $Text[$p + 2] -eq "'") {
            $closeEnd = $p + 3
            break
          }
          $k = $Text.IndexOf("`n", $k)
          if ($k -lt 0) { break }
          $k++
        }
        if ($closeEnd -lt 0) { $closeEnd = $n } # unterminated: blank to EOF
        $regions.Add([pscustomobject]@{ Start = $j; Length = $closeEnd - $j; Kind = 'string' })
        $null = $sb.Append([regex]::Replace($Text.Substring($j, $closeEnd - $j), '[^\r\n]', ' '))
        $i = $closeEnd
        continue
      }
      # Single-line string with '' escapes.
      $k = $j + 1
      $end = -1
      while ($true) {
        $k = $Text.IndexOfAny($quoteNL, $k)
        if ($k -lt 0) { break } # unterminated at EOF
        if ($Text[$k] -ne "'") { break } # raw newline: unterminated
        if (($k + 1) -lt $n -and $Text[$k + 1] -eq "'") { $k += 2; continue } # '' escape
        $end = $k + 1
        break
      }
      if ($end -ge 0) {
        $regions.Add([pscustomobject]@{ Start = $j; Length = $end - $j; Kind = 'string' })
        $null = $sb.Append([regex]::Replace($Text.Substring($j, $end - $j), '[^\r\n]', ' '))
        $i = $end
        continue
      }
      $null = $sb.Append($c); $i = $j + 1; continue # unterminated: left as code
    }
    # '/' or '(' that is not a comment start: plain code.
    $null = $sb.Append($c)
    $i = $j + 1
  }
  [pscustomobject]@{ Code = $sb.ToString(); Regions = $regions }
}

# Splits Pascal source into code (comments + string literals blanked, newlines
# kept so offsets/lines stay valid) and a list of string literals with lines.
# Delegates to the hand-written Get-PascalBlanked scanner: the old token regex
# here misparsed ''''-literals (string-with-one-quote) as the start of a
# '''...''' text block and blanked everything up to the next ''' far below.
function Split-PascalSource([string]$Text) {
  $blanked = Get-PascalBlanked $Text
  $strings = New-Object System.Collections.Generic.List[object]
  foreach ($r in $blanked.Regions) {
    if ($r.Kind -eq 'string') {
      $strings.Add([pscustomobject]@{ Line = Get-LineNumber $Text $r.Start; Value = $Text.Substring($r.Start, $r.Length) })
    }
  }
  [pscustomobject]@{ Code = $blanked.Code; Strings = $strings }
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

Export-ModuleMember -Function Get-RepoRoot, Get-TrackedFiles, Split-PascalSource, Get-PascalBlanked, Get-LineNumber, Get-PeImports
