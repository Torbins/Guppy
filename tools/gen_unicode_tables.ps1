# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

# Generate src/Gp.Base/Gp.UnicodeTables.pas from UnicodeData.txt
# (Canonical_Combining_Class) and DerivedCoreProperties.txt
# (Default_Ignorable_Code_Point, ID_Start and ID_Continue).
# Sources (Unicode 17.0.0): the vendored firefox/ checkout,
# firefox/js/src/util/UnicodeData.txt and
# firefox/js/src/util/DerivedCoreProperties.txt @ 46b47ff24af5
# (identical to the intl/icu copies; data only, unmodified read).
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools/gen_unicode_tables.ps1 `
#     -UnicodeData firefox/js/src/util/UnicodeData.txt `
#     -DerivedCoreProperties firefox/js/src/util/DerivedCoreProperties.txt `
#     -Out src/Gp.Base/Gp.UnicodeTables.pas
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string]$UnicodeData,
    [Parameter(Mandatory = $true)] [string]$DerivedCoreProperties,
    [Parameter(Mandatory = $true)] [string]$Out
)

$ErrorActionPreference = 'Stop'

function Add-Range([System.Collections.Generic.List[object]]$List, [object]$Range) {
    # Coalesce with the previous range when contiguous and value-equal.
    if ($List.Count -gt 0) {
        $Prev = $List[$List.Count - 1]
        $Contiguous = ($Range.First -eq ($Prev.Last + 1))
        $SameValue = $true
        if ($Range.PSObject.Properties.Name -contains 'Value') {
            $SameValue = ($Range.Value -eq $Prev.Value)
        }
        if ($Contiguous -and $SameValue) {
            $Prev.Last = $Range.Last
            return
        }
    }
    $List.Add($Range)
}

function New-Range {
    param([UInt32]$First, [UInt32]$Last, $Value)
    if ($null -eq $Value) {
        return [pscustomobject]@{ First = $First; Last = $Last }
    }
    return [pscustomobject]@{ First = $First; Last = $Last; Value = $Value }
}

# ---- Canonical_Combining_Class from UnicodeData.txt (field 4, 1-based) ----
$CccRanges = New-Object 'System.Collections.Generic.List[object]'
$NonZero = 0
foreach ($Line in [IO.File]::ReadAllLines($UnicodeData, [Text.Encoding]::UTF8)) {
    if ($Line -eq '') { continue }
    $Fields = $Line -split ';'
    if ($Fields.Count -lt 4) { continue }
    $Ccc = [int]$Fields[3]
    if ($Ccc -eq 0) { continue }
    $Inc = [Convert]::ToUInt32($Fields[0], 16)
    $NonZero++
    Add-Range $CccRanges (New-Range $Inc $Inc $Ccc)
}

# ---- Derived property sections of DerivedCoreProperties.txt ----
# (Default_Ignorable_Code_Point, and 65.m: ID_Start / ID_Continue
# for exact ECMAScript UnicodeIDStart/UnicodeIDContinue membership
# instead of the Char.IsLetter approximation).
function Get-DerivedRanges([string]$Property) {
    $Ranges = New-Object 'System.Collections.Generic.List[object]'
    $InSection = $false
    $SeenData = $false
    foreach ($Line in [IO.File]::ReadAllLines($DerivedCoreProperties, [Text.Encoding]::UTF8)) {
        if (-not $InSection) {
            if ($Line -match ('^# Derived Property: ' + [regex]::Escape($Property) + '\s*$')) {
                $InSection = $true
            }
            continue
        }
        if ($SeenData -and $Line -match '^#') { break }
        if ($Line -match ('^([0-9A-F]+)(\.\.([0-9A-F]+))?\s*; ' + [regex]::Escape($Property) + '\s*(#.*)?$')) {
            $SeenData = $true
            $First = [Convert]::ToUInt32($Matches[1], 16)
            $Last = if ($Matches.ContainsKey(3)) { [Convert]::ToUInt32($Matches[3], 16) } else { $First }
            Add-Range $Ranges (New-Range $First $Last $null)
        }
    }
    if (-not $SeenData) { Write-Error "$Property section not found" }
    return ,$Ranges
}
$DiRanges = Get-DerivedRanges 'Default_Ignorable_Code_Point'
$IdStartRanges = Get-DerivedRanges 'ID_Start'
$IdContinueRanges = Get-DerivedRanges 'ID_Continue'

function Hex([UInt32]$Value) { return '$' + $Value.ToString('X') }

$Lines = New-Object 'System.Collections.Generic.List[string]'
$Lines.Add('{ This Source Code Form is subject to the terms of the Mozilla Public }')
$Lines.Add('{ License, v. 2.0. If a copy of the MPL was not distributed with this }')
$Lines.Add('{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }')
$Lines.Add('')
$Lines.Add('unit Gp.UnicodeTables;')
$Lines.Add('')
$Lines.Add('{$ALIGN 8}')
$Lines.Add('{$MINENUMSIZE 4}')
$Lines.Add('{$ZEROBASEDSTRINGS OFF}')
$Lines.Add('{$HIGHCHARUNICODE ON}')
$Lines.Add('{$INLINE ON}')
$Lines.Add('')
$Lines.Add('interface')
$Lines.Add('')
$Lines.Add('uses')
$Lines.Add('  System.SysUtils;')
$Lines.Add('')
$Lines.Add('type')
$Lines.Add('  TGpUnicodeRange = record')
$Lines.Add('    First: Cardinal;')
$Lines.Add('    Last: Cardinal;')
$Lines.Add('  end;')
$Lines.Add('')
$Lines.Add('  TGpUnicodeCccRange = record')
$Lines.Add('    First: Cardinal;')
$Lines.Add('    Last: Cardinal;')
$Lines.Add('    Value: Byte; // Canonical_Combining_Class')
$Lines.Add('  end;')
$Lines.Add('')
$Lines.Add('const')
$Lines.Add('  { Canonical_Combining_Class ranges with a non-zero class, generated by')
$Lines.Add('    tools/gen_unicode_tables.ps1 from UnicodeData.txt (Unicode 17.0.0);')
$Lines.Add('    code points not listed have class 0. }')
$Lines.Add("  GpUnicodeCCCTable: array[0..$($CccRanges.Count - 1)] of TGpUnicodeCccRange = (")
for ($I = 0; $I -lt $CccRanges.Count; $I++) {
    $R = $CccRanges[$I]
    $Sep = if ($I -lt $CccRanges.Count - 1) { ',' } else { '' }
    $Lines.Add("    (First: $(Hex $R.First); Last: $(Hex $R.Last); Value: $($R.Value))$Sep")
}
$Lines.Add('  );')
$Lines.Add('')
$Lines.Add('  { Default_Ignorable_Code_Point ranges, generated by')
$Lines.Add('    tools/gen_unicode_tables.ps1 from DerivedCoreProperties.txt')
$Lines.Add('    (Unicode 17.0.0). }')
$Lines.Add("  GpUnicodeDefaultIgnorableTable: array[0..$($DiRanges.Count - 1)] of TGpUnicodeRange = (")
for ($I = 0; $I -lt $DiRanges.Count; $I++) {
    $R = $DiRanges[$I]
    $Sep = if ($I -lt $DiRanges.Count - 1) { ',' } else { '' }
    $Lines.Add("    (First: $(Hex $R.First); Last: $(Hex $R.Last))$Sep")
}
$Lines.Add('  );')
$Lines.Add('')
$Lines.Add('  { ID_Start ranges (Unicode 17 derived property, includes')
$Lines.Add('    Other_ID_Start such as U+2118). }')
$Lines.Add("  GpUnicodeIdStartTable: array[0..$($IdStartRanges.Count - 1)] of TGpUnicodeRange = (")
for ($I = 0; $I -lt $IdStartRanges.Count; $I++) {
    $R = $IdStartRanges[$I]
    $Sep = if ($I -lt $IdStartRanges.Count - 1) { ',' } else { '' }
    $Lines.Add("    (First: $(Hex $R.First); Last: $(Hex $R.Last))$Sep")
}
$Lines.Add('  );')
$Lines.Add('')
$Lines.Add('  { ID_Continue ranges (Unicode 17 derived property). }')
$Lines.Add("  GpUnicodeIdContinueTable: array[0..$($IdContinueRanges.Count - 1)] of TGpUnicodeRange = (")
for ($I = 0; $I -lt $IdContinueRanges.Count; $I++) {
    $R = $IdContinueRanges[$I]
    $Sep = if ($I -lt $IdContinueRanges.Count - 1) { ',' } else { '' }
    $Lines.Add("    (First: $(Hex $R.First); Last: $(Hex $R.Last))$Sep")
}
$Lines.Add('  );')
$Lines.Add('')
$Lines.Add('function TGpUnicodeCCC(const ACodePoint: Cardinal): Byte; inline;')
$Lines.Add('function TGpUnicodeIsDefaultIgnorable(const ACodePoint: Cardinal): Boolean;')
$Lines.Add('function TGpUnicodeIsIdStart(const ACodePoint: Cardinal): Boolean;')
$Lines.Add('function TGpUnicodeIsIdContinue(const ACodePoint: Cardinal): Boolean;')
$Lines.Add('')
$Lines.Add('implementation')
$Lines.Add('')
$Lines.Add('function TGpUnicodeCCC(const ACodePoint: Cardinal): Byte;')
$Lines.Add('var')
$Lines.Add('  Lo, Hi, Mid: Integer;')
$Lines.Add('begin')
$Lines.Add('  Lo := 0;')
$Lines.Add('  Hi := Length(GpUnicodeCCCTable) - 1;')
$Lines.Add('  Result := 0;')
$Lines.Add('  while Lo <= Hi do')
$Lines.Add('  begin')
$Lines.Add('    Mid := (Lo + Hi) shr 1;')
$Lines.Add('    if ACodePoint < GpUnicodeCCCTable[Mid].First then')
$Lines.Add('      Hi := Mid - 1')
$Lines.Add('    else if ACodePoint > GpUnicodeCCCTable[Mid].Last then')
$Lines.Add('      Lo := Mid + 1')
$Lines.Add('    else')
$Lines.Add('    begin')
$Lines.Add('      Result := GpUnicodeCCCTable[Mid].Value;')
$Lines.Add('      Exit;')
$Lines.Add('    end;')
$Lines.Add('  end;')
$Lines.Add('end;')
$Lines.Add('')
$Lines.Add('function InRanges(const ACodePoint: Cardinal; const ARanges: array of TGpUnicodeRange): Boolean;')
$Lines.Add('var')
$Lines.Add('  Lo, Hi, Mid: Integer;')
$Lines.Add('begin')
$Lines.Add('  Lo := 0;')
$Lines.Add('  Hi := High(ARanges);')
$Lines.Add('  Result := False;')
$Lines.Add('  while Lo <= Hi do')
$Lines.Add('  begin')
$Lines.Add('    Mid := (Lo + Hi) shr 1;')
$Lines.Add('    if ACodePoint < ARanges[Mid].First then')
$Lines.Add('      Hi := Mid - 1')
$Lines.Add('    else if ACodePoint > ARanges[Mid].Last then')
$Lines.Add('      Lo := Mid + 1')
$Lines.Add('    else')
$Lines.Add('      Exit(True);')
$Lines.Add('  end;')
$Lines.Add('end;')
$Lines.Add('')
foreach ($Name in 'DefaultIgnorable', 'IdStart', 'IdContinue') {
    $Lines.Add("function TGpUnicodeIs${Name}(const ACodePoint: Cardinal): Boolean;")
    $Lines.Add('begin')
    $Lines.Add("  Result := InRanges(ACodePoint, GpUnicode${Name}Table);")
    $Lines.Add('end;')
    $Lines.Add('')
}
$Lines.Add('end.')
[IO.File]::WriteAllText($Out, ($Lines -join "`r`n") + "`r`n", [Text.Encoding]::UTF8)
[Console]::Error.WriteLine("wrote ${Out}: ${NonZero} non-zero CCC code points in $($CccRanges.Count) ranges; $($DiRanges.Count) Default_Ignorable ranges")
