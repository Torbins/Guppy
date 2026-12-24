# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Stub-method check (PLAN step 64.a). Classifies every implementation body
# in src/**/*.pas as EMPTY / COMMENT-ONLY / CONST-RETURN / EXIT-ONLY (the
# four behavior-less body classes) or REAL. Strings and comments are blanked
# in one length-preserving pass (GpScan.psm1 Get-PascalBlanked), so {}/(*)///
# and '...' never confuse the scan and {$...} directives blank out around
# signatures. Signatures are parsed (class/procedure/function/constructor/
# destructor/class operator, dotted+generic names, params, result type, ';'),
# a header is an implementation only when a begin/asm body (possibly after
# var/const/type/label/resourcestring sections, nested record/class types and
# nested routine definitions) follows it, and bodies are matched with
# begin...end nesting over case/try/asm.
#
# tools/stub-baseline.txt records the baseline (Audit 2026-12-23: 305).
# A stub not in the baseline fails the check (no new silent stubs); fixing a
# stub removes its baseline line in the same commit (the count ratchets down
# only). Since PLAN 64.h every baseline row must name a well-formed owner
# (a plan step, a W step, a COVERAGE.md deferred group, or `deferred`):
# unowned or malformed owner tags fail the check. Scanner warnings
# (unparsed constructs) also fail: a scan the tool does not understand
# could hide stubs.
#
# Modes: default - check against the baseline.
#   -List    print every stub (path:line CLASS name, RHS for CONST-RETURN).
#   -Update  rewrite the baseline from the current scan, printing +/- diff.
#   -SelfTest classify the seeded fixture stub-selftest/StubsSelfTest.pas
#            and require exactly the expected stub set.
#   -NearMiss print bodies that nearly qualify as stubs (calibration aid).

[CmdletBinding()]
param(
  [switch]$List,
  [switch]$Update,
  [switch]$SelfTest,
  [switch]$NearMiss
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'GpScan.psm1') -Force

$script:SigRe = [regex]::new('\b(?:class\s+)?(?:procedure|function|constructor|destructor|operator)\b', 'IgnoreCase')
$script:DeclWordRe = [regex]::new('\b(begin|asm|record|object|class|end|var|const|type|label|resourcestring|procedure|function|constructor|destructor|operator|forward|external)\b', 'IgnoreCase')
$script:BodyWordRe = [regex]::new('\b(begin|case|try|asm|end)\b', 'IgnoreCase')
$script:ImplRe = [regex]::new('(?<!&)\bimplementation\b', 'IgnoreCase')
$script:RoutineKw = @('procedure', 'function', 'constructor', 'destructor', 'operator')
$script:SectionKw = @('var', 'const', 'type', 'label', 'resourcestring')
$script:StubClasses = @('EMPTY', 'COMMENT-ONLY', 'CONST-RETURN', 'EXIT-ONLY')

function Get-WordAt([string]$Code, [int]$i) {
  # Identifier starting at $i (blanked code), or $null.
  if ($i -lt 0 -or $i -ge $Code.Length) { return $null }
  $c = $Code[$i]
  if (-not ([char]::IsLetter($c) -or $c -eq '_')) { return $null }
  $j = $i
  while ($j -lt $Code.Length) {
    $d = $Code[$j]
    if ([char]::IsLetterOrDigit($d) -or $d -eq '_') { $j++ } else { break }
  }
  return @{ Text = $Code.Substring($i, $j - $i); End = $j }
}

function Skip-PascalWs([string]$Code, [int]$i) {
  while ($i -lt $Code.Length -and [char]::IsWhiteSpace($Code[$i])) { $i++ }
  return $i
}

# Skips a balanced <...> group starting at the '<' at [ref]$i; returns the
# offset after the closing '>', or -1 when unbalanced.
function Skip-Angles([string]$Code, [ref]$i) {
  $n = $Code.Length
  $depth = 1
  $i.Value++
  while ($i.Value -lt $n -and $depth -gt 0) {
    $c = $Code[$i.Value]
    if ($c -eq '<') { $depth++ } elseif ($c -eq '>') { $depth-- }
    $i.Value++
  }
  if ($depth -ne 0) { return -1 }
  return $i.Value
}

# Skips a balanced (...) group starting at the '(' at [ref]$i.
function Skip-Parens([string]$Code, [ref]$i) {
  $n = $Code.Length
  $depth = 1
  $i.Value++
  while ($i.Value -lt $n -and $depth -gt 0) {
    $c = $Code[$i.Value]
    if ($c -eq '(') { $depth++ } elseif ($c -eq ')') { $depth-- }
    $i.Value++
  }
  if ($depth -ne 0) { return -1 }
  return $i.Value
}

function Try-ParseSignature([string]$Code, [int]$Start, [string]$Path, [System.Collections.Generic.List[string]]$Warnings) {
  # Parses an implementation/declaration header at the keyword match $Start:
  #   [class] procedure|function|constructor|destructor|operator
  #   name(.part|<generics>)* [ ( params ) ] [ : result-type ] ;
  # Returns @{ Name; SemiEnd } or $null. $null without a warning = procedure
  # / anonymous-procedure type syntax (not a header at all); a warning marks a
  # real parse failure so the scan cannot silently miss a body.
  $n = $Code.Length
  $i = Skip-PascalWs $Code $Start
  $w = Get-WordAt $Code $i
  $isClass = $false
  if ($null -ne $w -and $w.Text -ieq 'class') {
    $i2 = Skip-PascalWs $Code $w.End
    $w2 = Get-WordAt $Code $i2
    if ($null -ne $w2 -and $script:RoutineKw -contains $w2.Text.ToLowerInvariant()) {
      $isClass = $true
      $w = $w2
      $i = $i2
    }
  }
  if ($null -eq $w) { return $null }
  $kw = $w.Text.ToLowerInvariant()
  if ($kw -eq 'operator' -and -not $isClass) { return $null }
  $i = Skip-PascalWs $Code $w.End
  if ($i -ge $n) { return $null }
  $c = $Code[$i]
  if ($c -eq '(' -or $c -eq ';' -or $c -eq ':' -or $c -eq '>' -or $c -eq ',') {
    return $null # procedure(...)/procedure;/: type-only anonymous type; generic constraints (<T: class, constructor>)
  }
  $w = Get-WordAt $Code $i
  if ($null -ne $w) {
    $w0 = $w.Text.ToLowerInvariant()
    if ($w0 -eq 'of' -or $w0 -eq 'begin' -or $w0 -eq 'asm') { return $null } # of object / anonymous method
  }
  # Name: dotted chain, each part an identifier (optional & escape) + <generics>.
  $name = ''
  while ($true) {
    $i = Skip-PascalWs $Code $i
    if ($i -lt $n -and $Code[$i] -eq '&') { $i++ } # &Then and friends
    $w = Get-WordAt $Code $i
    if ($null -eq $w) {
      $Warnings.Add("${Path}: signature expected identifier: " + $Code.Substring($Start, [Math]::Min(60, $n - $Start)).Trim())
      return $null
    }
    $name += $w.Text
    $i = $w.End
    while ($true) {
      $i2 = Skip-PascalWs $Code $i
      if ($i2 -lt $n -and $Code[$i2] -eq '<') {
        $after = Skip-Angles $Code ([ref]$i2)
        if ($after -lt 0) {
          $Warnings.Add("${Path}: unbalanced < in signature name")
          return $null
        }
        $i = $after
        continue
      }
      break
    }
    $i2 = Skip-PascalWs $Code $i
    if ($i2 -lt $n -and $Code[$i2] -eq '.') { $name += '.'; $i = $i2 + 1; continue }
    $i = $i2
    break
  }
  # Optional parameter list.
  if ($i -lt $n -and $Code[$i] -eq '(') {
    $after = Skip-Parens $Code ([ref]$i)
    if ($after -lt 0) {
      $Warnings.Add("${Path}: unbalanced ( in signature parameters")
      return $null
    }
    $i = $after
  }
  # Optional result type, then the mandatory ';'.
  $i = Skip-PascalWs $Code $i
  if ($i -lt $n -and $Code[$i] -eq ':') {
    $i++
    while ($true) {
      $i = Skip-PascalWs $Code $i
      $w = Get-WordAt $Code $i
      if ($null -eq $w) {
        $Warnings.Add("${Path}: signature expected result type")
        return $null
      }
      $i = $w.End
      while ($true) {
        $i2 = Skip-PascalWs $Code $i
        if ($i2 -lt $n -and $Code[$i2] -eq '<') {
          $after = Skip-Angles $Code ([ref]$i2)
          if ($after -lt 0) { $Warnings.Add("${Path}: unbalanced < in result type"); return $null }
          $i = $after
          continue
        }
        if ($i2 -lt $n -and $Code[$i2] -eq '[') {
          $depth = 1; $i2++
          while ($i2 -lt $n -and $depth -gt 0) {
            $d = $Code[$i2]
            if ($d -eq '[') { $depth++ } elseif ($d -eq ']') { $depth-- }
            $i2++
          }
          if ($depth -ne 0) { $Warnings.Add("${Path}: unbalanced [ in result type"); return $null }
          $i = $i2
          continue
        }
        break
      }
      $i2 = Skip-PascalWs $Code $i
      if ($i2 -lt $n -and $Code[$i2] -eq '.') { $i = $i2 + 1; continue }
      $i = $i2
      break
    }
  }
  if ($i -lt $n -and $Code[$i] -eq ';') { return @{ Name = $name; SemiEnd = $i + 1 } }
  $Warnings.Add("${Path}: signature expected ; : " + $Code.Substring($Start, [Math]::Min(60, $n - $Start)).Trim())
  return $null
}

function Test-ClassOpener([string]$Code, [int]$AfterClass) {
  # True when the 'class' keyword (ending at $AfterClass) opens a type block:
  # 'class(TBase)', 'class helper ...', or a bare 'class' whose members (or
  # 'end') follow. False for the 'class function/procedure/var/...' modifier
  # and the bare forward reference 'TLocal = class;'.
  $n = $Code.Length
  $i = Skip-PascalWs $Code $AfterClass
  $w = Get-WordAt $Code $i
  if ($null -ne $w) {
    $wl = $w.Text.ToLowerInvariant()
    return -not ($script:RoutineKw -contains $wl -or $script:SectionKw -contains $wl -or $wl -eq 'class')
  }
  if ($i -lt $n) {
    $c = $Code[$i]
    if ($c -eq '(') { return $true }
    if ($c -eq ';' -or $c -eq ',' -or $c -eq ')') { return $false }
  }
  return $true
}

function Skip-NestedRoutine([string]$Code, [int]$Start, [int]$KeywordLength, [string]$Path, [System.Collections.Generic.List[string]]$Warnings, [int]$Depth) {
  # From a nested routine's keyword at $Start, skips the whole nested
  # definition: header, declaration part (var/const/type sections, local
  # record/class/object types with declaration-only methods), body; or a
  # forward/external header. Returns the offset just past the definition, or
  # -1 when the keyword does not start a definition at all (an interface/
  # type-block declaration: the 'end' closing the enclosing block is reached
  # first) or the definition cannot be delimited (warning added). The
  # definition itself is classified separately - Find-BodyStart records nested
  # keyword offsets and the scan loop processes them.
  # $Depth guards against runaway chains on source that cannot compile.
  # Legal chains exist though: method declarations of a type block in the
  # implementation section are siblings with no bodies, and the chain ends
  # at the block's closing 'end' (-1, no warning). 256 is far above the
  # largest such block in src (Gp.Js.DomBindings: 63).
  if ($Depth -gt 256) {
    $Warnings.Add("${Path}:$(Get-LineNumber $Code $Start): nested routine chain too deep (skipping)")
    return -1
  }
  $n = $Code.Length
  $i = $Start + $KeywordLength
  $paren = 0      # ( ) depth (parameter list, expressions)
  $typeDepth = 0  # record/class/object nesting in the declaration part
  $headerDone = $false
  while ($i -lt $n) {
    $c = $Code[$i]
    if ($c -eq '(') { $paren++; $i++; continue }
    if ($c -eq ')') { if ($paren -gt 0) { $paren-- }; $i++; continue }
    if ($paren -ne 0) { $i++; continue }
    if (-not $headerDone) {
      if ($c -eq ';') { $headerDone = $true }
      $i++
      continue
    }
    $w = Get-WordAt $Code $i
    if ($null -eq $w) { $i++; continue }
    $wl = $w.Text.ToLowerInvariant()
    if ($wl -eq 'forward' -or $wl -eq 'external') {
      $k = $Code.IndexOf(';', $w.End)
      if ($k -lt 0) {
        $Warnings.Add("${Path}:$(Get-LineNumber $Code $i): unterminated nested forward/external routine")
        return -1
      }
      return $k + 1
    }
    if ($wl -eq 'begin' -or $wl -eq 'asm') {
      $kwLen = if ($wl -eq 'asm') { 3 } else { 5 }
      $end = Find-BodyEnd $Code ($i + $kwLen)
      if ($end -lt 0) {
        $Warnings.Add("${Path}:$(Get-LineNumber $Code $i): unterminated nested body")
        return -1
      }
      return $end + 3
    }
    if ($script:RoutineKw -contains $wl -and $typeDepth -eq 0) {
      # Nested-nested definition inside this declaration part: skip it whole.
      $k = Skip-NestedRoutine $Code $i $w.Text.Length $Path $Warnings ($Depth + 1)
      if ($k -lt 0) { return -1 }
      $i = $k
      continue
    }
    if ($wl -eq 'record' -or $wl -eq 'object' -or ($wl -eq 'class' -and (Test-ClassOpener $Code $w.End))) {
      $typeDepth++
      $i = $w.End
      continue
    }
    if ($wl -eq 'end') {
      if ($typeDepth -eq 0) { return -1 } # closing an enclosing type block: not a definition
      $typeDepth--
      $i = $w.End
      continue
    }
    $i = $w.End
  }
  $Warnings.Add("${Path}:$(Get-LineNumber $Code $Start): nested routine ran to EOF")
  return -1
}

function Find-BodyStart([string]$Code, [int]$SemiEnd, [string]$Path, [System.Collections.Generic.List[string]]$Warnings, [System.Collections.Generic.List[int]]$Nested, [int]$ImplOffset) {
  # Scans the declaration part that may sit between a header's ';' and the
  # body: label/const/type/var/resourcestring sections, possibly containing
  # nested record/class/object types (their methods are declarations only),
  # and nested routine definitions - those are recorded in $Nested (the scan
  # loop classifies them separately) and skipped here so this routine's own
  # begin/asm is still found.
  # $ImplOffset is the offset of the unit's 'implementation' keyword (-1 when
  # absent): nested routine definitions only exist after it - in the interface
  # section the next routine keyword is a sibling declaration, and skipping
  # "its definition" would run through the whole file.
  # Returns the offset of the 'begin'/'asm' keyword, or -1 when the header
  # has no body (plain declaration, forward, external, ...).
  $n = $Code.Length
  $inImpl = ($ImplOffset -ge 0) -and ($SemiEnd -gt $ImplOffset)
  $depth = 0
  $m = $script:DeclWordRe.Match($Code, $SemiEnd)
  $guard = 0
  while ($m.Success) {
    if (++$guard -gt 20000) {
      $Warnings.Add("${Path}: declaration-part scan ran away")
      return -1
    }
    $w = $m.Groups[1].Value.ToLowerInvariant()
    if ($w -eq 'begin' -or $w -eq 'asm') { return $m.Index }
    if ($w -eq 'forward' -or $w -eq 'external') { return -1 } # directives: no body follows
    if ($script:SectionKw -contains $w) {
      $m = $script:DeclWordRe.Match($Code, $m.Index + $m.Length); continue
    }
    if ($w -eq 'record' -or $w -eq 'object') {
      $depth++
      $m = $script:DeclWordRe.Match($Code, $m.Index + $m.Length); continue
    }
    if ($w -eq 'class') {
      if (Test-ClassOpener $Code ($m.Index + $m.Length)) { $depth++ }
      $m = $script:DeclWordRe.Match($Code, $m.Index + $m.Length); continue
    }
    if ($w -eq 'end') {
      if ($depth -gt 0) { $depth-- } else { return -1 } # closing some outer type block
      $m = $script:DeclWordRe.Match($Code, $m.Index + $m.Length); continue
    }
    if ($script:RoutineKw -contains $w -and $depth -eq 0) {
      if (-not $inImpl) { return -1 } # sibling declaration, not a nested definition
      # Nested routine definition in this declaration part: record it (the
      # scan loop classifies it separately - the resume offset jumps over it)
      # and skip the whole nested definition.
      $Nested.Add($m.Index)
      $skipEnd = Skip-NestedRoutine $Code $m.Index $m.Length $Path $Warnings
      if ($skipEnd -lt 0) { return -1 }
      $m = $script:DeclWordRe.Match($Code, $skipEnd)
      continue
    }
    $m = $script:DeclWordRe.Match($Code, $m.Index + $m.Length)
  }
  return -1
}

function Find-BodyEnd([string]$Code, [int]$Start) {
  # From just after the opening begin/asm, returns the offset of the matching
  # 'end' (stack over begin/case/try/asm ... end), or -1 at EOF.
  $depth = 0
  $m = $script:BodyWordRe.Match($Code, $Start)
  while ($m.Success) {
    if ($m.Groups[1].Value.ToLowerInvariant() -eq 'end') {
      if ($depth -eq 0) { return $m.Index }
      $depth--
    } else {
      $depth++
    }
    $m = $script:BodyWordRe.Match($Code, $m.Index + $m.Length)
  }
  return -1
}

function Split-TopLevelStatements([string]$s) {
  # Splits blanked body code on ';' at paren/bracket depth 0 (angle brackets
  # are comparisons inside bodies, never tracked). Returns one
  # @{Text; Start; Length} per non-blank part: Text is the blanked statement
  # (trimmed), Start/Length index the raw slice so the statement can be mapped
  # back to the original text.
  $parts = New-Object System.Collections.Generic.List[object]
  $depth = 0
  $start = 0
  for ($i = 0; $i -lt $s.Length; $i++) {
    $c = $s[$i]
    if ($c -eq '(' -or $c -eq '[') { $depth++ }
    elseif ($c -eq ')' -or $c -eq ']') { if ($depth -gt 0) { $depth-- } }
    elseif ($c -eq ';' -and $depth -eq 0) {
      $txt = $s.Substring($start, $i - $start)
      if ($txt.Trim().Length -gt 0) { $parts.Add([pscustomobject]@{ Text = $txt.Trim(); Start = $start; Length = $i - $start }) }
      $start = $i + 1
    }
  }
  $txt = $s.Substring($start)
  if ($txt.Trim().Length -gt 0) { $parts.Add([pscustomobject]@{ Text = $txt.Trim(); Start = $start; Length = $txt.Length }) }
  return $parts
}

function Strip-Comments([string]$Text, [int]$Start, [int]$Length, [System.Collections.Generic.List[object]]$Regions) {
  # Original text of [Start, Start+Length) with comment spans blanked to
  # spaces; string literals are kept (their content is the point).
  $end = $Start + $Length
  $arr = $Text.ToCharArray($Start, $Length)
  foreach ($r in $Regions) {
    if ($r.Kind -ne 'comment') { continue }
    $rs = [Math]::Max($r.Start, $Start)
    $re = [Math]::Min($r.Start + $r.Length, $end)
    for ($i = $rs; $i -lt $re; $i++) { $arr[$i - $Start] = ' ' }
  }
  return -join $arr
}

function Test-ExitOnly([string]$s) {
  # 'Exit' or 'Exit(...)' as the only statement.
  if ($s -notmatch '(?i)^exit\b') { return $false }
  $rest = $s.Substring(4).Trim()
  if ($rest.Length -eq 0) { return $true }
  if (-not $rest.StartsWith('(')) { return $false }
  $depth = 0
  for ($i = 0; $i -lt $rest.Length; $i++) {
    $c = $rest[$i]
    if ($c -eq '(') { $depth++ }
    elseif ($c -eq ')') { $depth-- }
    if ($depth -le 0) { return ($i -eq $rest.Length - 1) }
  }
  return $false
}

function Test-ConstExpr([string]$s) {
  # Literal constant expressions: string, number, false/true/nil, empty [].
  $t = $s.Trim()
  if ($t.Length -eq 0) { return $false }
  if ($t -match "^'(?:[^']|'')*'$") { return $true }
  if ($t -match '^[+-]?\d+$') { return $true }
  if ($t -match '^[+-]?(\d+\.\d*|\.\d+)([eE][+-]?\d+)?$') { return $true }
  if ($t -match '^(false|true|nil)$') { return $true }
  if ($t -match '^\[\s*\]$') { return $true }
  return $false
}

function Classify-Body([string]$Text, [string]$Code, [int]$BodyStart, [int]$BodyEnd, [System.Collections.Generic.List[object]]$Regions) {
  # Body content between the opening begin/asm keyword and its matching end.
  # Returns EMPTY / COMMENT-ONLY / CONST-RETURN / EXIT-ONLY / REAL (+ RHS for
  # CONST-RETURN via $script:LastConstRhs).
  $script:LastConstRhs = ''
  $codeSlice = $Code.Substring($BodyStart, $BodyEnd - $BodyStart)
  $codeTrim = $codeSlice.Trim()
  if ($codeTrim.Length -eq 0) {
    $textTrim = $Text.Substring($BodyStart, $BodyEnd - $BodyStart).Trim()
    if ($textTrim.Length -eq 0) { return 'EMPTY' }
    # No code but non-blank original text: every non-space char must be inside
    # a blanked span; if that span is a string the body is malformed input.
    foreach ($r in $Regions) {
      if ($r.Start -lt $BodyEnd -and ($r.Start + $r.Length) -gt $BodyStart -and $r.Kind -ne 'comment') {
        return 'STRING-ONLY'
      }
    }
    return 'COMMENT-ONLY'
  }
  $statements = @(Split-TopLevelStatements $codeSlice)
  if ($statements.Count -eq 0) { return 'STRING-ONLY' }
  if ($statements.Count -eq 1) {
    # Classify on the original text of the statement with comments stripped
    # (strings kept: the blanked code cannot show a string constant's value).
    $st = $statements[0]
    $orig = (Strip-Comments $Text ($BodyStart + $st.Start) $st.Length $Regions).Trim()
    if (Test-ExitOnly $orig) { return 'EXIT-ONLY' }
    if ($orig -match '^result\s*:=\s*(.+)$') {
      $rhs = $Matches[1]
      if (Test-ConstExpr $rhs) {
        $script:LastConstRhs = $rhs.Trim()
        return 'CONST-RETURN'
      }
    }
  }
  return 'REAL'
}

function Add-RoutineImpl([string]$Code, [string]$Text, [System.Collections.Generic.List[object]]$Regions,
    [int]$KeywordOffset, [string]$Path, [int]$ImplOffset,
    [System.Collections.Generic.List[string]]$Warnings,
    [System.Collections.Generic.List[object]]$Impls) {
  # Classifies the routine whose keyword sits at $KeywordOffset and appends it
  # to $Impls; nested routine definitions in the declaration part (recorded by
  # Find-BodyStart) are processed recursively - the scan loop's resume offset
  # jumps over them. $ImplOffset: the unit's 'implementation' keyword offset
  # (-1 when absent; see Find-BodyStart). Returns @{ Start; End; Class; Name }
  # (the body span) or $null when the keyword is not an implementation header
  # with a body (declaration, forward, external, parse failure) or the body is
  # unterminated (warning added).
  $sig = Try-ParseSignature $Code $KeywordOffset $Path $Warnings
  if ($null -eq $sig) { return $null }
  $nested = New-Object System.Collections.Generic.List[int]
  $bodyStart = Find-BodyStart $Code $sig.SemiEnd $Path $Warnings $nested $ImplOffset
  if ($bodyStart -lt 0) { return $null }
  $kwLen = if ($Code.Substring($bodyStart, 3).ToLowerInvariant() -eq 'asm') { 3 } else { 5 }
  $bodyEnd = Find-BodyEnd $Code ($bodyStart + $kwLen)
  if ($bodyEnd -lt 0) {
    $Warnings.Add("${Path}:$(Get-LineNumber $Text $bodyStart): unterminated body ($($sig.Name))")
    return $null
  }
  $class = Classify-Body $Text $Code ($bodyStart + $kwLen) $bodyEnd $Regions
  if ($class -eq 'STRING-ONLY') {
    $Warnings.Add("${Path}:$(Get-LineNumber $Text $bodyStart): string-only body ($($sig.Name))")
    $class = 'REAL'
  }
  $Impls.Add([pscustomobject]@{
    Name   = $sig.Name
    Line   = Get-LineNumber $Text $KeywordOffset
    IsStub = $script:StubClasses -contains $class
    Class  = $class
    Rhs    = $script:LastConstRhs
  })
  foreach ($n in $nested) { $null = Add-RoutineImpl $Code $Text $Regions $n $Path $ImplOffset $Warnings $Impls }
  return @{ Start = $bodyStart; End = $bodyEnd; Class = $class; Name = $sig.Name }
}

function Scan-File([string]$Path, [string]$Text) {
  # Returns @{ Impls; Stubs; Warnings }.
  # Impls: every implementation header with a body (@{Name; Line; IsStub; Class; Rhs}).
  # Stubs: subset with a behavior-less class, with Id (name, '#k' when the file
  # carries more than one implementation of that name).
  $blanked = Get-PascalBlanked $Text
  $code = $blanked.Code
  $regions = $blanked.Regions
  $warnings = New-Object System.Collections.Generic.List[string]
  $impls = New-Object System.Collections.Generic.List[object]
  $n = $code.Length
  $implOffset = -1
  $im = $script:ImplRe.Match($code)
  if ($im.Success) { $implOffset = $im.Index }
  $pos = 0
  while ($pos -lt $n) {
    $m = $script:SigRe.Match($code, $pos)
    if (-not $m.Success) { break }
    $pos = $m.Index + $m.Length
    $r = Add-RoutineImpl $code $text $regions $m.Index $Path $implOffset $warnings $impls
    if ($null -ne $r) { $pos = $r.End + 3 }
  }
  # Duplicate dotted names in one file get '#k' (occurrence order) so the
  # baseline stays unambiguous.
  $byName = @{}
  foreach ($impl in $impls) {
    if (-not $byName.ContainsKey($impl.Name)) { $byName[$impl.Name] = 0 }
    $byName[$impl.Name]++
  }
  $seen = @{}
  $stubs = New-Object System.Collections.Generic.List[object]
  foreach ($impl in $impls) {
    if (-not $impl.IsStub) { continue }
    $id = $impl.Name
    if ($byName[$impl.Name] -gt 1) {
      if (-not $seen.ContainsKey($impl.Name)) { $seen[$impl.Name] = 0 }
      $seen[$impl.Name]++
      $id = "$($impl.Name)#$($seen[$impl.Name])"
    }
    $stubs.Add([pscustomobject]@{ Path = $Path; Id = $id; Class = $impl.Class; Line = $impl.Line; Rhs = $impl.Rhs })
  }
  return @{ Impls = $impls; Stubs = $stubs; Warnings = $warnings }
}

function Read-Baseline([string]$Path) {
  $entries = New-Object System.Collections.Generic.List[object]
  if (-not (Test-Path -LiteralPath $Path)) { return $entries }
  foreach ($line in [IO.File]::ReadAllLines($Path)) {
    $t = $line.Trim()
    if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }
    $parts = $t.Split('|')
    if (($parts.Count -ne 3) -and ($parts.Count -ne 4)) { throw "baseline: malformed line: $t" }
    $owner = ''
    if ($parts.Count -eq 4) { $owner = $parts[3].Trim() }
    $entries.Add([pscustomobject]@{ Path = $parts[0].Trim(); Class = $parts[1].Trim().ToUpperInvariant(); Name = $parts[2].Trim(); Owner = $owner })
  }
  return $entries
}

function Get-BaselineHeader([int]$Total, [hashtable]$ByClass) {
  $counts = ($script:StubClasses | ForEach-Object { "$_ $($ByClass[$_])" }) -join ', '
  return @(
    '# tools/stub-baseline.txt - stub-method baseline (PLAN step 64.a).',
    '# Audit 2026-12-23 (docs/PLAN.md) measured 305 behavior-less bodies with its',
    '# ad-hoc scan (87 EMPTY, 24 COMMENT-ONLY, 194 CONST-RETURN, 0 EXIT-ONLY).',
    "# tools/check-stubs.ps1 re-measures the same tree: $Total stubs ($counts).",
    "# The audit scan predated the blanking fix for ''''-literals (the old GpScan",
    "# regex swallowed code up to the next ''' far below, hiding whole spans) and",
    '# its scanner was not committed, so the delta is not fully reconstructable;',
    "# the entries below are the tool's set, verified by -SelfTest and spot checks.",
    '# Rules: a stub not listed here fails tools/check-stubs.ps1 (no new silent',
    '# stubs); fixing a stub removes its line in the same commit; the total',
    '# ratchets down only.',
    '# Line format: <repo-relative path>|<CLASS>|<dotted name>|<owner>',
    '#   CLASS: EMPTY | COMMENT-ONLY | CONST-RETURN | EXIT-ONLY',
    '#   owner (required, PLAN 64.h): a plan step (17, 64.b), a W step (W7),',
    '#   a COVERAGE.md deferred group (Web Audio, GPU, XR, devices, sensors)',
    '#   or `deferred` (incl. `deferred AOM`); an optional parenthetical may',
    '#   follow. -Update preserves existing owner tags.'
  )
}

function Scan-All([string]$Root) {
  # Returns @{ Stubs; Warnings; Files } for every tracked/untracked src/*.pas.
  $stubs = New-Object System.Collections.Generic.List[object]
  $warnings = New-Object System.Collections.Generic.List[string]
  $files = 0
  foreach ($f in Get-TrackedFiles @('src/*.pas')) {
    $files++
    $text = [IO.File]::ReadAllText((Join-Path $Root $f))
    $scan = Scan-File $f $text
    foreach ($s in $scan.Stubs) { $stubs.Add($s) }
    foreach ($w in $scan.Warnings) { $warnings.Add($w) }
  }
  return @{ Stubs = $stubs; Warnings = $warnings; Files = $files }
}

$root = Get-RepoRoot
$baselinePath = Join-Path $PSScriptRoot 'stub-baseline.txt'

# ---------------------------------------------------------------- self-test
if ($SelfTest) {
  $fixture = Join-Path $PSScriptRoot 'stub-selftest\StubsSelfTest.pas'
  if (-not (Test-Path -LiteralPath $fixture)) { Write-Host "SELFTEST FAIL: missing fixture $fixture"; exit 1 }
  $rel = 'tools/stub-selftest/StubsSelfTest.pas'
  $scan = Scan-File $rel ([IO.File]::ReadAllText($fixture))
  $expected = [ordered]@{
    'TSel.EmptyStub'        = 'EMPTY'
    'TSel.CommentStub'      = 'COMMENT-ONLY'
    'TSel.BlockCommentStub' = 'COMMENT-ONLY'
    'TSel.ConstStringStub'  = 'CONST-RETURN'
    'TSel.ConstIntStub'     = 'CONST-RETURN'
    'TSel.ExitStub'         = 'EXIT-ONLY'
    'TSel.ParamStub'        = 'EMPTY'
    'TSel.MultiLineStub'    = 'EMPTY'
    'TSel.WithVarStub'      = 'EMPTY'
    'TSel.AfterRealStub'    = 'EMPTY'
    'TSel.NestedOuterStub'  = 'EMPTY'
    'InnerStubFunc'         = 'CONST-RETURN'
    'InnerInnerStub'        = 'EMPTY'
    'TSel.LocalTypeStub'    = 'EMPTY'
  }
  $problems = New-Object System.Collections.Generic.List[string]
  foreach ($w in $scan.Warnings) { $problems.Add("warning: $w") }
  $got = @{}
  foreach ($s in $scan.Stubs) { $got[$s.Id] = $s.Class }
  foreach ($k in $expected.Keys) {
    if (-not $got.ContainsKey($k)) { $problems.Add("missing: $k expected $($expected[$k])") }
    elseif ($got[$k] -ne $expected[$k]) { $problems.Add("class: $k got $($got[$k]) expected $($expected[$k])") }
  }
  foreach ($k in $got.Keys) {
    if (-not $expected.Contains($k)) { $problems.Add("unexpected: $k ($($got[$k])) - fake stubs in strings/comments must not be flagged") }
  }
  if ($problems.Count -gt 0) {
    $problems | ForEach-Object { Write-Host "SELFTEST: $_" }
    Write-Host 'SELFTEST FAIL'
    exit 1
  }
  Write-Host "SELFTEST PASS ($($scan.Stubs.Count) stubs, exactly as seeded)"
  exit 0
}

# ---------------------------------------------------------------- scan
$all = Scan-All $root
$byClass = @{}
foreach ($c in $script:StubClasses) { $byClass[$c] = 0 }
foreach ($s in $all.Stubs) { $byClass[$s.Class]++ }
$classSummary = ($script:StubClasses | ForEach-Object { "$_ $($byClass[$_])" }) -join ', '
$summary = "check-stubs: $($all.Stubs.Count) stubs in $($all.Files) files ($classSummary)"

# ---------------------------------------------------------------- list
if ($List) {
  $last = ''
  foreach ($s in ($all.Stubs | Sort-Object Path, Line)) {
    if ($s.Path -ne $last) { Write-Host $s.Path; $last = $s.Path }
    $rhs = if ($s.Rhs) { "  := $($s.Rhs)" } else { '' }
    Write-Host ("  {0,6} {1,-14} {2}{3}" -f $s.Line, $s.Class, $s.Id, $rhs)
  }
  Write-Host $summary
  exit $(if ($all.Warnings.Count -gt 0) { 1 } else { 0 })
}

# ---------------------------------------------------------------- update
if ($Update) {
  if ($all.Warnings.Count -gt 0) {
    $all.Warnings | ForEach-Object { Write-Host "WARNING: $_" }
    Write-Host 'UPDATE FAIL: scanner warnings - the scan may miss stubs; fix them first'
    exit 1
  }
  $old = Read-Baseline $baselinePath
  # Owner tags (4th field, PLAN 64.b+) survive -Update: carry them over by
  # path|name so re-recording the set does not drop ownership metadata.
  $oldOwners = @{}
  foreach ($e in $old) { if ($e.Owner) { $oldOwners["$($e.Path)|$($e.Name)"] = $e.Owner } }
  $lines = New-Object System.Collections.Generic.List[string]
  $lines.AddRange([string[]](Get-BaselineHeader $all.Stubs.Count $byClass))
  foreach ($s in ($all.Stubs | Sort-Object Path, Id)) {
    $ownerSuffix = ''
    $ok = "$($s.Path)|$($s.Id)"
    if ($oldOwners.ContainsKey($ok)) { $ownerSuffix = '|' + $oldOwners[$ok] }
    $lines.Add("$($s.Path)|$($s.Class)|$($s.Id)$ownerSuffix")
  }
  $oldIds = @{}
  foreach ($e in $old) { $oldIds["$($e.Path)|$($e.Name)"] = $e }
  $newIds = @{}
  $added = 0; $removed = 0
  foreach ($s in $all.Stubs) { $newIds["$($s.Path)|$($s.Id)"] = $s }
  foreach ($k in $newIds.Keys) { if (-not $oldIds.ContainsKey($k)) { Write-Host "+ $k"; $added++ } }
  foreach ($e in $old) { if (-not $newIds.ContainsKey("$($e.Path)|$($e.Name)")) { Write-Host "- $($e.Path)|$($e.Name)"; $removed++ } }
  [IO.File]::WriteAllLines($baselinePath, [string[]]$lines)
  Write-Host "check-stubs: baseline updated ($($all.Stubs.Count) entries; +$added -$removed vs old)"
  exit 0
}

# ---------------------------------------------------------------- near-miss
if ($NearMiss) {
  foreach ($f in Get-TrackedFiles @('src/*.pas')) {
    $text = [IO.File]::ReadAllText((Join-Path $root $f))
    $blanked = Get-PascalBlanked $text
    $code = $blanked.Code
    $warnings = New-Object System.Collections.Generic.List[string]
    $impls = New-Object System.Collections.Generic.List[object]
    $implOffset = -1
    $im = $script:ImplRe.Match($code)
    if ($im.Success) { $implOffset = $im.Index }
    $pos = 0
    while ($pos -lt $code.Length) {
      $m = $script:SigRe.Match($code, $pos)
      if (-not $m.Success) { break }
      $pos = $m.Index + $m.Length
      $r = Add-RoutineImpl $code $text $blanked.Regions $m.Index $f $implOffset $warnings $impls
      if ($null -ne $r) {
        $kwLen = if ($code.Substring($r.Start, 3).ToLowerInvariant() -eq 'asm') { 3 } else { 5 }
        $slice = $code.Substring($r.Start + $kwLen, $r.End - $r.Start - $kwLen).Trim()
        if ($r.Class -eq 'REAL' -and $slice.Length -le 160 -and ($slice -match '^[\w.&\[\]<>, ]+\s*:=' -or $slice -match '^exit\b')) {
          Write-Host "${f}:$(Get-LineNumber $text $m.Index) REAL $($r.Name): $($slice -replace '\s+', ' ')"
        }
        $pos = $r.End + 3
      }
    }
    foreach ($w in $warnings) { Write-Host "WARNING: $w" }
  }
  exit 0
}

# ---------------------------------------------------------------- check
$baseline = @(Read-Baseline $baselinePath)
$baseIds = @{}
foreach ($e in $baseline) { $baseIds["$($e.Path)|$($e.Name)"] = $e }
$stubIds = @{}
foreach ($s in $all.Stubs) { $stubIds["$($s.Path)|$($s.Id)"] = $s }

$problems = New-Object System.Collections.Generic.List[string]

# Owner policy (PLAN 64.h): every row must name a well-formed owner.
$script:OwnerRe = [regex]::new('^(W\d+|\d+(\.[a-z])?|deferred(\s+\S+)?|Web Audio|WebCodecs, media capture, WebRTC, EME|GPU, XR, devices, sensors)(\s+\(.*\))?$', 'IgnoreCase')
foreach ($e in $baseline) {
  if (-not $e.Owner) {
    if ($problems.Count -lt 60) { $problems.Add("UNOWNED baseline entry (PLAN 64.h requires an owner): $($e.Path)|$($e.Name) [$($e.Class)]") }
  } elseif (-not $script:OwnerRe.IsMatch($e.Owner)) {
    if ($problems.Count -lt 60) { $problems.Add("INVALID OWNER on $($e.Path)|$($e.Name): '$($e.Owner)' (expected a step, W step, COVERAGE.md deferred group, or deferred)") }
  }
}

$newCount = 0; $goneCount = 0; $classDrift = 0
foreach ($s in $all.Stubs) {
  $k = "$($s.Path)|$($s.Id)"
  if (-not $baseIds.ContainsKey($k)) {
    if ($newCount -lt 40) { $problems.Add("NEW stub (not in baseline): ${k} [$($s.Class)] at line $($s.Line)") }
    $newCount++
  } elseif ($baseIds[$k].Class -ne $s.Class) {
    if ($classDrift -lt 40) { $problems.Add("CLASS CHANGED: ${k} $($baseIds[$k].Class) -> $($s.Class) (update the baseline line)") }
    $classDrift++
  }
}
foreach ($e in $baseline) {
  $k = "$($e.Path)|$($e.Name)"
  if (-not $stubIds.ContainsKey($k)) {
    if ($goneCount -lt 40) { $problems.Add("STALE baseline entry (stub fixed or renamed - remove the line): $k [$($e.Class)]") }
    $goneCount++
  }
}
foreach ($w in $all.Warnings) {
  if ($problems.Count -lt 60) { $problems.Add("WARNING: $w") }
}

Write-Host $summary
Write-Host "baseline: $($baseline.Count) entries"
if ($problems.Count -gt 0) {
  $problems | ForEach-Object { Write-Host "check-stubs: $_" }
  if ($newCount -gt 40) { Write-Host "check-stubs: ... and $($newCount - 40) more new stubs" }
  if ($goneCount -gt 40) { Write-Host "check-stubs: ... and $($goneCount - 40) more stale entries" }
  Write-Host "check-stubs FAIL ($newCount new, $goneCount stale, $classDrift class-changed, $($all.Warnings.Count) warnings)"
  exit 1
}
Write-Host 'check-stubs PASS'
exit 0
