# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$HarfBuzzSource,
  [Parameter(Mandatory = $true)]
  [string]$MesonBuild,
  [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) ('Guppy-hb-b2-' + [Guid]::NewGuid().ToString('N')))
)

$ErrorActionPreference = 'Stop'
$source = (Resolve-Path -LiteralPath $HarfBuzzSource).Path
$build = (Resolve-Path -LiteralPath $MesonBuild).Path
$revision = git -C $source rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $revision -ne 'b42511e071162fe76102f613a6ccc009726c99af') {
  throw 'Expected the HarfBuzz 12.3.2 source revision.'
}
git -C $source diff --quiet HEAD --
if ($LASTEXITCODE -ne 0) { throw 'Expected unmodified HarfBuzz source and font fixtures.' }

$native = Join-Path $OutDir 'native'
New-Item -ItemType Directory -Force $native | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$native = Join-Path $OutDir 'native'
foreach ($relative in 'src\harfbuzz.dll', 'util\hb-shape.exe', 'subprojects\proxy-libintl\intl-8.dll') {
  Copy-Item -LiteralPath (Join-Path $build $relative) -Destination $native -Force
}
$dll = Join-Path $native 'harfbuzz.dll'
$hbShape = Join-Path $native 'hb-shape.exe'
$version = @(& $hbShape --version)
if ($LASTEXITCODE -ne 0 -or $version[0] -notmatch '\(HarfBuzz\) 12\.3\.2$') {
  throw 'Expected hb-shape 12.3.2 from the same build as harfbuzz.dll.'
}
Write-Host "$($version[0]); DLL SHA-256 $((Get-FileHash -LiteralPath $dll).Hash)"

$fonts = @{
  ligature = 'test/api/fonts/Roboto-Regular.gsub.fil.ttf'
  variable = 'test/api/fonts/Roboto-Variable.abc.ttf'
  marks = 'test/shape/data/in-house/fonts/8228d035fcd65d62ec9728fb34f42c63be93a5d3.ttf'
  indic = 'test/shape/data/in-house/fonts/41071178fbce4956d151f50967af458dbf555f7b.ttf'
  arabic = 'test/shape/data/in-house/fonts/NotoNastaliqUrdu-Regular.ttf'
  supplementary = 'test/shape/data/aots/fonts/cmap12_font1.otf'
  collection = 'test/shape/data/in-house/fonts/TTC.ttc'
}
$cases = @(
  @{ Name='ffi'; Font='ligature'; Codepoints=@(0x66,0x66,0x69); Script='Latn'; Language='en' },
  @{ Name='ranged feature'; Font='ligature'; Codepoints=@(0x66,0x66,0x69,0x66,0x66,0x69)
     Script='Latn'; Features='liga[3:6]=0'; FeatureStart=3; FeatureFinish=6 },
  @{ Name='combining accents'; Font='marks'; Codepoints=@(0x78,0x301,0x58,0x301); Script='Latn' },
  @{ Name='Arabic'; Font='arabic'; Codepoints=@(0x633,0x644,0x64E,0x627,0x645); ExpectedDirection='rtl' },
  @{ Name='Arabic slice with context'; Font='arabic'; Codepoints=@(0x644,0x64E,0x627)
     Before=@(0x633); After=@(0x645); Script='Arab'; Language='ar'; Direction='rtl' },
  @{ Name='Devanagari'; Font='indic'; Codepoints=@(0x926,0x93F,0x938,0x902,0x92C,0x930)
     Script='Deva'; Language='hi' },
  @{ Name='supplementary and missing'; Font='supplementary'; Codepoints=@(0x101723,0x101724,0x102528)
     Direction='ltr'; Before=@(0x101722) },
  @{ Name='vertical collection face'; Font='collection'; Codepoints=@(0x2026,0x20,0x2E)
     Direction='ttb'; FaceIndex=1 },
  @{ Name='variable default'; Font='variable'; Codepoints=@(0x61,0x62,0x63) },
  @{ Name='variable heavy'; Font='variable'; Codepoints=@(0x61,0x62,0x63); Weight=900 }
)

function To-Text([int[]]$Codepoints) {
  $text = foreach ($codepoint in $Codepoints) { [char]::ConvertFromUtf32($codepoint) }
  return ($text -join '')
}

function To-Unicodes([int[]]$Codepoints) {
  return (($Codepoints | ForEach-Object { $_.ToString('X') }) -join ',')
}

$oracle = foreach ($case in $cases) {
  $font = Join-Path $source $fonts[$case.Font]
  $index = [int]$case.FaceIndex
  $language = if ($case.Language) { $case.Language } else { 'und' }
  $options = @('--output-format=json', '--no-glyph-names', '--show-flags', '--shapers=ot',
    '--font-funcs=ot', '--font-size=1040', "--face-index=$index", "--language=$language",
    "--unicodes=$(To-Unicodes $case.Codepoints)")
  if ($case.Direction) { $options += "--direction=$($case.Direction)" }
  if ($case.Script) { $options += "--script=$($case.Script)" }
  if ($case.Before) { $options += "--unicodes-before=$(To-Unicodes $case.Before)" }
  if ($case.After) { $options += "--unicodes-after=$(To-Unicodes $case.After)" }
  if ($case.Features) { $options += "--features=$($case.Features)" }
  if ($case.Weight) { $options += "--variations=wght=$($case.Weight)" }
  $output = & $hbShape @options $font
  if ($LASTEXITCODE -ne 0 -or -not $output) { throw "hb-shape failed for $($case.Name)" }
  $glyphs = ConvertFrom-Json -InputObject ($output -join "`n")
  if (-not $glyphs.Count) { throw "No reference glyphs for $($case.Name)" }

  $before = To-Text $case.Before
  $text = To-Text $case.Codepoints
  $offset = 0
  $clusterMap = @(foreach ($codepoint in $case.Codepoints) {
    $offset
    $offset += [char]::ConvertFromUtf32($codepoint).Length
  })
  $direction = if ($case.Direction) { $case.Direction } else { '' }
  $expectedDirection = if ($case.ExpectedDirection) { $case.ExpectedDirection } elseif ($direction) {
    $direction
  } else { 'ltr' }
  @{
    name=$case.Name; font=$font; faceIndex=$index; text=$before + $text + (To-Text $case.After)
    start=$before.Length; length=$text.Length; scale=1040
    direction=$direction; expectedDirection=$expectedDirection; script=[string]$case.Script
    language=[string]$case.Language; weight=[int]$case.Weight
    featureStart=[int]$case.FeatureStart; featureFinish=[int]$case.FeatureFinish
    glyphs=@(foreach ($glyph in $glyphs) {
      if ($glyph.cl -lt 0 -or $glyph.cl -ge $clusterMap.Count) { throw 'Invalid oracle cluster' }
      @{ id=$glyph.g; cluster=$before.Length + $clusterMap[$glyph.cl]
         ax=$glyph.ax; ay=-$glyph.ay; dx=$glyph.dx; dy=-$glyph.dy; flags=[int]$glyph.fl }
    })
  }
}

$manifest = Join-Path $OutDir 'positioned-oracle.json'
[IO.File]::WriteAllText($manifest, (ConvertTo-Json -InputObject @($oracle) -Depth 5))
$settings = @{ GP_HB_B2_REQUIRED='1'; GP_HB_B2_DLL=$dll; GP_HB_B2_ORACLE=$manifest }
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
    ForEach-Object { Write-Host $_.Name; Get-Content $_.FullName | Write-Host }
  exit $status
} finally {
  foreach ($name in $previous.Keys) {
    [Environment]::SetEnvironmentVariable($name, $previous[$name])
  }
}
