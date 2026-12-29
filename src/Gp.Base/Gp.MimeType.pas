{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.MimeType;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Generics.Collections;

type
  { A single MIME type parameter (name/value), in parse order. }
  TGpMimeParam = record
    Name: string;
    Value: string;
  end;

  { Exception raised by TGpMimeType.Parse / TGpContentType.Parse on failure. }
  EGpMimeTypeError = class(Exception);

  { A parsed MIME type: essence (type/subtype) + ordered parameters.
    Implements WHATWG MIME Sniffing §4 (MIME types): parse, serialize,
    essence, parameters, charset extraction. }
  TGpMimeType = record
  public
    AType: string;       // MIME type (lowercased, ASCII)
    SubType: string;     // MIME subtype (lowercased, ASCII)
    Params: TArray<TGpMimeParam>;  // ordered parameters (parse order)
    { Whether this is a valid, parsed MIME type. }
    function IsValid: Boolean; inline;
    { Essence: type + '/' + subtype. Empty when invalid. }
    function Essence: string;
    { Return the value of the first parameter named AName ('charset' etc.),
      case-insensitively. Empty when absent. }
    function Param(const AName: string): string;
    { Charset parameter value (or '' when absent). }
    function Charset: string;
    { Parse a MIME type string per WHATWG §4.4. Returns False on failure. }
    class function TryParse(const AValue: string; out AMime: TGpMimeType): Boolean; static;
    { Parse a MIME type string; raises EGpMimeTypeError on failure. }
    class function Parse(const AValue: string): TGpMimeType; static;
    { Serialize this MIME type per WHATWG §4.5. }
    function Serialize: string;
  end;

  { Content type: a MIME type plus extracted charset. Convenience wrapper
    around TGpMimeType used by content negotiation / response handling. }
  TGpContentType = record
  public
    Mime: TGpMimeType;
    { Charset parameter value (delegates to TGpMimeType.Charset). }
    function Charset: string;
    class function TryParse(const AValue: string; out AContentType: TGpContentType): Boolean; static;
    class function Parse(const AValue: string): TGpContentType; static;
    function Serialize: string;
    function IsValid: Boolean;
  end;

  { MIME type group predicates (WHATWG §4.6). }

  { True when essence is 'text/html'. }
  function IsHtmlMime(const AMime: TGpMimeType): Boolean;
  { True when type is 'image'. }
  function IsImageMimeType(const AMime: TGpMimeType): Boolean;
  { True when subtype ends with '+xml' or essence is text/xml / application/xml. }
  function IsXmlMimeType(const AMime: TGpMimeType): Boolean;
  { True when essence is a JavaScript MIME type. }
  function IsJavaScriptMimeType(const AMime: TGpMimeType): Boolean;
  { True when subtype ends with '+json' or essence is application/json / text/json. }
  function IsJsonMimeType(const AMime: TGpMimeType): Boolean;
  { True when essence matches a known font MIME type. }
  function IsFontMimeType(const AMime: TGpMimeType): Boolean;
  { True when type is 'audio' or 'video', or essence is 'application/ogg'. }
  function IsAudioVideoMimeType(const AMime: TGpMimeType): Boolean;
  { True when essence is a known archive MIME type. }
  function IsArchiveMimeType(const AMime: TGpMimeType): Boolean;
  { True when subtype ends with '+zip' or essence is 'application/zip'. }
  function IsZipBasedMimeType(const AMime: TGpMimeType): Boolean;
  { True when the type is XML, HTML, or 'application/pdf'. }
  function IsScriptableMimeType(const AMime: TGpMimeType): Boolean;

type
  { MIME sniffing contexts (WHATWG §8). }
  TGpSniffContext = (gpSniffBrowsingContext, gpSniffImage, gpSniffAudioVideo,
    gpSniffPlugin, gpSniffStyle, gpSniffScript, gpSniffFont, gpSniffTextTrack,
    gpSniffCacheManifest);

  { Options for the §7/§8 sniffing algorithms. Default(TGpMimeSniffOptions)
    is the browsing context with sniffing enabled and no Apache-bug check;
    set CheckForApacheBug only for HTTP-retrieved resources (§5.1). }
  TGpMimeSniffOptions = record
    Context: TGpSniffContext;
    NoSniff: Boolean;
    CheckForApacheBug: Boolean;
  end;

  { True when ASuppliedMime is byte-for-byte one of the §5.1 Apache-bug
    Content-Type values. }

  function IsApacheBugSuppliedType(const ASuppliedMime: string): Boolean;

  { MIME sniffing (WHATWG §6-8). All byte matching uses only the first
    1445 bytes (the §5.2 resource header). }

  { Sniff an image MIME type (§6.1) from the leading bytes.
    Returns '' when no image signature matches. }
  function SniffImage(const ABytes: TBytes): string; overload;
  { Sniff an image MIME type from a string (UTF-8 encoded). }
  function SniffImage(const AData: string): string; overload;
  { Sniff an audio/video MIME type (§6.2). Returns '' when none matches. }
  function SniffAudioVideo(const ABytes: TBytes): string; overload;
  function SniffAudioVideo(const AData: string): string; overload;
  { Sniff a font MIME type (§6.3). Returns '' when none matches. }
  function SniffFont(const ABytes: TBytes): string; overload;
  function SniffFont(const AData: string): string; overload;
  { Sniff an archive MIME type (§6.4). Returns '' when none matches. }
  function SniffArchive(const ABytes: TBytes): string; overload;
  function SniffArchive(const AData: string): string; overload;
  { Sniff HTML: the §7.1 scriptable HTML byte patterns (leading whitespace
    ignored, pattern followed by a tag-terminating byte). }
  function SniffHtml(const ABytes: TBytes): Boolean; overload;
  function SniffHtml(const AData: string): Boolean; overload;
  { §7.1 rules for identifying a resource with an unknown MIME type.
    ASniffScriptable gates the scriptable (HTML/XML/PDF) patterns. }
  function SniffUnknown(const ABytes: TBytes; ASniffScriptable: Boolean = False): string; overload;
  { §7.2 rules for distinguishing text from binary:
    'text/plain' or 'application/octet-stream'. }
  function SniffTextOrBinary(const ABytes: TBytes): string; overload;
  { The §7 MIME type sniffing algorithm in a browsing context (§8.1) for a
    supplied Content-Type string; the Apache-bug flag is derived from the
    exact supplied string (§5.1). Unknown resources always resolve to a
    computed type under §7.1, so the result is never empty. }
  function SniffResponse(const ASuppliedMime: string; const ABytes: TBytes): string; overload;
  { The §7/§8 sniffing algorithm with explicit options (context, no-sniff,
    Apache-bug flag). Returns '' when no computed type can be determined
    (e.g. an undefined supplied type in the style/script contexts). }
  function SniffResponse(const ASuppliedMime: string; const ABytes: TBytes;
    const AOptions: TGpMimeSniffOptions): string; overload;

implementation

uses
  System.Classes;

const
  { HTTP whitespace bytes (WHATWG Infra): 0x09 0x0A 0x0C 0x0D 0x20. }
  CHttpWhitespace: array[0..4] of Byte = (9, 10, 12, 13, 32);

function IsHttpWhitespace(const C: Char): Boolean; inline;
begin
  Result := (C = #9) or (C = #10) or (C = #13) or (C = #32);
end;

function IsHttpTokenCodePoint(const C: Char): Boolean; inline;
var
  N: Integer;
begin
  N := Ord(C);
  { ASCII alphanumeric. }
  if ((N >= Ord('0')) and (N <= Ord('9'))) or
     ((N >= Ord('A')) and (N <= Ord('Z'))) or
     ((N >= Ord('a')) and (N <= Ord('z'))) then
    Exit(True);
  { HTTP token code points: ! # $ % & ' * + - . ^ _ ` | ~ }
  Result := (C = '!') or (C = '#') or (C = '$') or (C = '%') or
            (C = '&') or (C = '''') or (C = '*') or (C = '+') or
            (C = '-') or (C = '.') or (C = '^') or (C = '_') or
            (C = '`') or (C = '|') or (C = '~');
end;

function IsHttpQuotedStringTokenCodePoint(const C: Char): Boolean; inline;
var
  N: Integer;
begin
  N := Ord(C);
  Result := (N = 9) or ((N >= 32) and (N <= 126)) or ((N >= 128) and (N <= 255));
end;

function TrimHttpWhitespace(const S: string): string;
var
  I, J, N: Integer;
begin
  N := Length(S);
  I := 1;
  while (I <= N) and IsHttpWhitespace(S[I]) do
    Inc(I);
  J := N;
  while (J >= I) and IsHttpWhitespace(S[J]) do
    Dec(J);
  if I > J then
    Result := ''
  else
    Result := Copy(S, I, J - I + 1);
end;

function LowerAscii(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'A') and (C <= 'Z') then
      Result[I] := Char(Ord(C) + 32);
  end;
end;

{ TGpMimeType }

function TGpMimeType.IsValid: Boolean;
begin
  Result := (AType <> '') and (SubType <> '');
end;

function TGpMimeType.Essence: string;
begin
  if IsValid then
    Result := LowerAscii(AType) + '/' + LowerAscii(SubType)
  else
    Result := '';
end;

function TGpMimeType.Param(const AName: string): string;
var
  P: TGpMimeParam;
  LName: string;
begin
  Result := '';
  LName := LowerAscii(AName);
  for P in Params do
    if LowerAscii(P.Name) = LName then
      Exit(P.Value);
end;

function TGpMimeType.Charset: string;
begin
  Result := Param('charset');
end;

class function TGpMimeType.TryParse(const AValue: string; out AMime: TGpMimeType): Boolean;
var
  Input: string;
  Pos: Integer;
  N: Integer;
  Ch: Char;
  TypeStr, SubTypeStr: string;
  ParamName, ParamValue: string;
  Seen: TArray<string>;
  I: Integer;
  Dup: Boolean;
begin
  Result := False;
  AMime := Default(TGpMimeType);

  Input := TrimHttpWhitespace(AValue);
  N := Length(Input);
  if N = 0 then
    Exit;

  Pos := 1;

  { Collect type up to '/'. }
  TypeStr := '';
  while (Pos <= N) and (Input[Pos] <> '/') do
  begin
    TypeStr := TypeStr + Input[Pos];
    Inc(Pos);
  end;
  if (TypeStr = '') then
    Exit;
  for I := 1 to Length(TypeStr) do
    if not IsHttpTokenCodePoint(TypeStr[I]) then
      Exit;

  if Pos > N then
    Exit;  { no '/' }
  Inc(Pos); { skip '/' }

  { Collect subtype up to ';'. }
  SubTypeStr := '';
  while (Pos <= N) and (Input[Pos] <> ';') do
  begin
    SubTypeStr := SubTypeStr + Input[Pos];
    Inc(Pos);
  end;
  { Remove trailing HTTP whitespace from subtype. }
  while (Length(SubTypeStr) > 0) and IsHttpWhitespace(SubTypeStr[Length(SubTypeStr)]) do
    SubTypeStr := Copy(SubTypeStr, 1, Length(SubTypeStr) - 1);
  if (SubTypeStr = '') then
    Exit;
  for I := 1 to Length(SubTypeStr) do
    if not IsHttpTokenCodePoint(SubTypeStr[I]) then
      Exit;

  AMime.AType := LowerAscii(TypeStr);
  AMime.SubType := LowerAscii(SubTypeStr);

  { Parse parameters. }
  while Pos <= N do
  begin
    Inc(Pos); { skip ';' }
    { Skip whitespace before parameter name. }
    while (Pos <= N) and IsHttpWhitespace(Input[Pos]) do
      Inc(Pos);
    if Pos > N then
      Break;

    { Collect parameter name up to ';' or '='. }
    ParamName := '';
    while (Pos <= N) and (Input[Pos] <> ';') and (Input[Pos] <> '=') do
    begin
      ParamName := ParamName + Input[Pos];
      Inc(Pos);
    end;
    ParamName := LowerAscii(ParamName);

    { If next char is ';', parameter has no value; continue. }
    if (Pos <= N) and (Input[Pos] = ';') then
      Continue;

    { Next char must be '='; advance past it. }
    if (Pos <= N) and (Input[Pos] = '=') then
      Inc(Pos)
    else
      Continue;  { malformed; skip }

    if Pos > N then
      Break;

    { Collect parameter value. }
    ParamValue := '';
    if Input[Pos] = '"' then
    begin
      Inc(Pos); { skip opening quote }
      while Pos <= N do
      begin
        Ch := Input[Pos];
        if Ch = '\' then
        begin
          Inc(Pos);
          if Pos <= N then
          begin
            ParamValue := ParamValue + Input[Pos];
            Inc(Pos);
          end;
          Continue;
        end;
        if Ch = '"' then
        begin
          Inc(Pos); { skip closing quote }
          Break;
        end;
        ParamValue := ParamValue + Ch;
        Inc(Pos);
      end;
      { Collect any remaining non-';' chars after quoted string (per spec). }
      while (Pos <= N) and (Input[Pos] <> ';') do
        Inc(Pos);
    end
    else
    begin
      while (Pos <= N) and (Input[Pos] <> ';') do
      begin
        ParamValue := ParamValue + Input[Pos];
        Inc(Pos);
      end;
      { Remove trailing HTTP whitespace. }
      while (Length(ParamValue) > 0) and IsHttpWhitespace(ParamValue[Length(ParamValue)]) do
        ParamValue := Copy(ParamValue, 1, Length(ParamValue) - 1);
    end;

    if ParamValue = '' then
      Continue;

    { Validate: name non-empty, token code points; value quoted-string token code points;
      name not already seen. }
    if (ParamName = '') then
      Continue;
    Dup := False;
    for I := 0 to Length(Seen) - 1 do
      if Seen[I] = ParamName then
      begin
        Dup := True;
        Break;
      end;
    if Dup then
      Continue;
    for I := 1 to Length(ParamName) do
      if not IsHttpTokenCodePoint(ParamName[I]) then
        begin
          Dup := True;   { reuse as 'invalid' flag }
          Break;
        end;
    if Dup then
      Continue;
    for I := 1 to Length(ParamValue) do
      if not IsHttpQuotedStringTokenCodePoint(ParamValue[I]) then
        begin
          Dup := True;
          Break;
        end;
    if Dup then
      Continue;

    SetLength(Seen, Length(Seen) + 1);
    Seen[High(Seen)] := ParamName;
    SetLength(AMime.Params, Length(AMime.Params) + 1);
    AMime.Params[High(AMime.Params)].Name := ParamName;
    AMime.Params[High(AMime.Params)].Value := ParamValue;
  end;

  Result := True;
end;

class function TGpMimeType.Parse(const AValue: string): TGpMimeType;
begin
  if not TryParse(AValue, Result) then
    raise EGpMimeTypeError.Create('Invalid MIME type: ' + AValue);
end;

function TGpMimeType.Serialize: string;
var
  P: TGpMimeParam;
  V: string;
  I: Integer;
  NeedsQuote: Boolean;
begin
  if not IsValid then
    Exit('');
  Result := LowerAscii(AType) + '/' + LowerAscii(SubType);
  for P in Params do
  begin
    Result := Result + ';' + P.Name + '=';
    V := P.Value;
    NeedsQuote := (V = '');
    for I := 1 to Length(V) do
      if not IsHttpTokenCodePoint(V[I]) then
        begin
          NeedsQuote := True;
          Break;
        end;
    if NeedsQuote then
    begin
      V := StringReplace(V, '\', '\\', [rfReplaceAll]);
      V := StringReplace(V, '"', '\"', [rfReplaceAll]);
      Result := Result + '"' + V + '"';
    end
    else
      Result := Result + V;
  end;
end;

{ TGpContentType }

function TGpContentType.Charset: string;
begin
  Result := Mime.Charset;
end;

class function TGpContentType.TryParse(const AValue: string;
  out AContentType: TGpContentType): Boolean;
begin
  Result := TGpMimeType.TryParse(AValue, AContentType.Mime);
end;

class function TGpContentType.Parse(const AValue: string): TGpContentType;
begin
  Result := Default(TGpContentType);
  Result.Mime := TGpMimeType.Parse(AValue);
end;

function TGpContentType.Serialize: string;
begin
  Result := Mime.Serialize;
end;

function TGpContentType.IsValid: Boolean;
begin
  Result := Mime.IsValid;
end;

{ MIME type group predicates }

function IsHtmlMime(const AMime: TGpMimeType): Boolean; inline;
begin
  Result := AMime.Essence = 'text/html';
end;

function IsImageMimeType(const AMime: TGpMimeType): Boolean; inline;
begin
  Result := AMime.AType = 'image';
end;

function IsXmlMimeType(const AMime: TGpMimeType): Boolean; inline;
var
  E: string;
begin
  E := AMime.Essence;
  Result := (E = 'text/xml') or (E = 'application/xml') or
    ((Length(E) > 4) and (Copy(E, Length(E) - 3, 4) = '+xml'));
end;

function IsJavaScriptMimeType(const AMime: TGpMimeType): Boolean; inline;
var
  E: string;
begin
  E := AMime.Essence;
  Result := (E = 'application/ecmascript') or (E = 'application/javascript') or
    (E = 'application/x-ecmascript') or (E = 'application/x-javascript') or
    (E = 'text/ecmascript') or (E = 'text/javascript') or
    (E = 'text/javascript1.0') or (E = 'text/javascript1.1') or
    (E = 'text/javascript1.2') or (E = 'text/javascript1.3') or
    (E = 'text/javascript1.4') or (E = 'text/javascript1.5') or
    (E = 'text/jscript') or (E = 'text/livescript') or
    (E = 'text/x-ecmascript') or (E = 'text/x-javascript');
end;

function IsJsonMimeType(const AMime: TGpMimeType): Boolean; inline;
var
  E: string;
begin
  E := AMime.Essence;
  Result := (E = 'application/json') or (E = 'text/json') or
    ((Length(E) > 5) and (Copy(E, Length(E) - 4, 5) = '+json'));
end;

function IsFontMimeType(const AMime: TGpMimeType): Boolean;
var
  E: string;
begin
  E := AMime.Essence;
  Result := (AMime.AType = 'font') or (E = 'application/font-cff') or
    (E = 'application/font-otf') or (E = 'application/font-sfnt') or
    (E = 'application/font-ttf') or (E = 'application/font-woff') or
    (E = 'application/vnd.ms-fontobject') or
    (E = 'application/vnd.ms-opentype');
end;

function IsAudioVideoMimeType(const AMime: TGpMimeType): Boolean; inline;
begin
  Result := (AMime.AType = 'audio') or (AMime.AType = 'video') or
    (AMime.Essence = 'application/ogg');
end;

function IsArchiveMimeType(const AMime: TGpMimeType): Boolean; inline;
var
  E: string;
begin
  E := AMime.Essence;
  Result := (E = 'application/x-rar-compressed') or (E = 'application/zip') or
    (E = 'application/x-gzip');
end;

function IsZipBasedMimeType(const AMime: TGpMimeType): Boolean; inline;
var
  E: string;
begin
  E := AMime.Essence;
  Result := (E = 'application/zip') or
    ((Length(E) > 4) and (Copy(E, Length(E) - 3, 4) = '+zip'));
end;

function IsScriptableMimeType(const AMime: TGpMimeType): Boolean; inline;
begin
  Result := IsXmlMimeType(AMime) or IsHtmlMime(AMime) or
    (AMime.Essence = 'application/pdf');
end;

function IsApacheBugSuppliedType(const ASuppliedMime: string): Boolean;
begin
  Result := (ASuppliedMime = 'text/plain') or
    (ASuppliedMime = 'text/plain; charset=ISO-8859-1') or
    (ASuppliedMime = 'text/plain; charset=iso-8859-1') or
    (ASuppliedMime = 'text/plain; charset=UTF-8');
end;

{ MIME sniffing (WHATWG §5.2-§8). Matching never looks past the first
  1445 bytes, the resource header. }

const
  GpResourceHeaderSize = 1445;

function HeaderLength(const ABytes: TBytes): Integer; inline;
begin
  Result := Length(ABytes);
  if Result > GpResourceHeaderSize then
    Result := GpResourceHeaderSize;
end;

function IsWhitespaceByte(const B: Byte): Boolean; inline;
begin
  Result := (B = 9) or (B = 10) or (B = 12) or (B = 13) or (B = 32);
end;

function IsBinaryDataByte(const B: Byte): Boolean; inline;
begin
  Result := (B <= 8) or (B = 11) or ((B >= 14) and (B <= 26)) or
    ((B >= 28) and (B <= 31));
end;

function ContainsBinaryDataByte(const ABytes: TBytes): Boolean;
var
  I, HL: Integer;
begin
  Result := False;
  HL := HeaderLength(ABytes);
  for I := 0 to HL - 1 do
    if IsBinaryDataByte(ABytes[I]) then
      Exit(True);
end;

{ The §6 pattern matching algorithm. When ARequireTagTerminator is set the
  last pattern byte is a placeholder matched by a tag-terminating byte
  (0x20 or 0x3E, §3). }
function MatchBytePattern(const ABytes, APattern, AMask: TBytes;
  AIgnoreWhitespace, ARequireTagTerminator: Boolean): Boolean;
var
  HL, S, P, PLen: Integer;
begin
  Result := False;
  PLen := Length(APattern);
  HL := HeaderLength(ABytes);
  if HL < PLen then
    Exit;
  S := 0;
  if AIgnoreWhitespace then
    while (S < HL) and IsWhitespaceByte(ABytes[S]) do
      Inc(S);
  if HL - S < PLen then
    Exit;
  for P := 0 to PLen - 1 do
  begin
    if ARequireTagTerminator and (P = PLen - 1) then
    begin
      if (ABytes[S + P] <> 32) and (ABytes[S + P] <> 62) then
        Exit;
    end
    else if (ABytes[S + P] and AMask[P]) <> (APattern[P] and AMask[P]) then
      Exit;
  end;
  Result := True;
end;

function MatchAsciiPattern(const ABytes: TBytes; const ALiteral: string;
  ACaseInsensitive, AIgnoreWhitespace, ARequireTagTerminator: Boolean): Boolean;
var
  Pattern, Mask: TBytes;
  I, PLen: Integer;
begin
  PLen := Length(ALiteral) + Ord(ARequireTagTerminator);
  SetLength(Pattern, PLen);
  SetLength(Mask, PLen);
  for I := 0 to Length(ALiteral) - 1 do
  begin
    Pattern[I] := Byte(ALiteral[I + 1]);
    if ACaseInsensitive then
      Mask[I] := $DF
    else
      Mask[I] := $FF;
  end;
  if ARequireTagTerminator then
  begin
    Pattern[PLen - 1] := 32;
    Mask[PLen - 1] := $FF;
  end;
  Result := MatchBytePattern(ABytes, Pattern, Mask, AIgnoreWhitespace,
    ARequireTagTerminator);
end;

function Mp4BoxSize(const ABytes: TBytes): Cardinal;
begin
  Result := (Cardinal(ABytes[0]) shl 24) or (Cardinal(ABytes[1]) shl 16) or
    (Cardinal(ABytes[2]) shl 8) or Cardinal(ABytes[3]);
end;

function MatchesMp4Signature(const ABytes: TBytes): Boolean;
var
  HL, BytesRead: Integer;
  BoxSize: Cardinal;
begin
  Result := False;
  HL := HeaderLength(ABytes);
  if HL < 12 then
    Exit;
  BoxSize := Mp4BoxSize(ABytes);
  if (Cardinal(HL) < BoxSize) or ((BoxSize mod 4) <> 0) then
    Exit;
  if (ABytes[4] <> $66) or (ABytes[5] <> $74) or (ABytes[6] <> $79) or
     (ABytes[7] <> $70) then
    Exit;
  if (ABytes[8] = $6D) and (ABytes[9] = $70) and (ABytes[10] = $34) then
    Exit(True);
  BytesRead := 16;
  while Cardinal(BytesRead) < BoxSize do
  begin
    if BytesRead + 2 >= HL then
      Exit;
    if (ABytes[BytesRead] = $6D) and (ABytes[BytesRead + 1] = $70) and
       (ABytes[BytesRead + 2] = $34) then
      Exit(True);
    Inc(BytesRead, 4);
  end;
end;

function VintSize(const B: Byte): Integer;
var
  Mask: Integer;
begin
  Result := 1;
  Mask := 128;
  while (Result < 8) and ((B and Mask) = 0) do
  begin
    Mask := Mask shr 1;
    Inc(Result);
  end;
end;

function MatchesWebmSignature(const ABytes: TBytes): Boolean;
var
  HL, Iter, P: Integer;
begin
  Result := False;
  HL := HeaderLength(ABytes);
  if HL < 4 then
    Exit;
  if (ABytes[0] <> $1A) or (ABytes[1] <> $45) or (ABytes[2] <> $DF) or
     (ABytes[3] <> $A3) then
    Exit;
  Iter := 4;
  while (Iter < HL) and (Iter < 38) do
  begin
    if (Iter + 1 < HL) and (ABytes[Iter] = $42) and (ABytes[Iter + 1] = $82) then
    begin
      Inc(Iter, 2);
      if Iter >= HL then
        Exit;
      Inc(Iter, VintSize(ABytes[Iter]));
      if Iter >= HL - 4 then
        Exit;
      P := Iter;
      while (P < HL) and (ABytes[P] = 0) do
        Inc(P);
      if (P + 3 < HL) and (ABytes[P] = $77) and (ABytes[P + 1] = $65) and
         (ABytes[P + 2] = $62) and (ABytes[P + 3] = $6D) then
        Exit(True);
    end;
    Inc(Iter);
  end;
end;

function MatchMp3Header(const ABytes: TBytes; AOffset: Integer): Boolean;
var
  HL, LayerBits: Integer;
begin
  Result := False;
  HL := HeaderLength(ABytes);
  if AOffset + 4 > HL then
    Exit;
  if (ABytes[AOffset] <> $FF) or ((ABytes[AOffset + 1] and $E0) <> $E0) then
    Exit;
  LayerBits := (ABytes[AOffset + 1] and $06) shr 1;
  if LayerBits = 0 then
    Exit;
  if ((ABytes[AOffset + 2] and $F0) shr 4) = 15 then
    Exit;
  if ((ABytes[AOffset + 2] and $0C) shr 2) = 3 then
    Exit;
  if (4 - LayerBits) <> 3 then
    Exit;
  Result := True;
end;

function Mp3FrameSize(const ABytes: TBytes; AOffset: Integer): Integer;
const
  RatesV1: array[0..15] of Integer = (0, 32000, 40000, 48000, 56000, 64000,
    80000, 96000, 112000, 128000, 160000, 192000, 224000, 256000, 320000, 0);
  RatesV2: array[0..15] of Integer = (0, 8000, 16000, 24000, 32000, 40000,
    48000, 56000, 64000, 80000, 96000, 112000, 128000, 144000, 160000, 0);
  SampleRates: array[0..3] of Integer = (44100, 48000, 32000, 0);
var
  Version, BitrateIdx, SampleIdx, Bitrate, Freq, Scale: Integer;
begin
  Version := (ABytes[AOffset + 1] and $18) shr 3;
  BitrateIdx := (ABytes[AOffset + 2] and $F0) shr 4;
  SampleIdx := (ABytes[AOffset + 2] and $0C) shr 2;
  if (Version and 1) <> 0 then
    Bitrate := RatesV1[BitrateIdx]
  else
    Bitrate := RatesV2[BitrateIdx];
  Freq := SampleRates[SampleIdx];
  if Version = 2 then
    Freq := Freq div 2
  else if Version = 0 then
    Freq := Freq div 4;
  if (Version and 1) = 0 then
    Scale := 72
  else
    Scale := 144;
  if Freq = 0 then
    Exit(0);
  Result := Bitrate * Scale div Freq;
  if ((ABytes[AOffset + 2] and $02) shr 1) <> 0 then
    Inc(Result);
end;

function MatchesMp3WithoutId3(const ABytes: TBytes): Boolean;
var
  HL, Skipped: Integer;
begin
  Result := False;
  HL := HeaderLength(ABytes);
  if not MatchMp3Header(ABytes, 0) then
    Exit;
  Skipped := Mp3FrameSize(ABytes, 0);
  if (Skipped < 4) or (Skipped + 4 >= HL) then
    Exit;
  Result := MatchMp3Header(ABytes, Skipped);
end;

{ Image MIME type sniffing (§6.1). }

function SniffImage(const ABytes: TBytes): string;
begin
  Result := '';
  if MatchBytePattern(ABytes, TBytes.Create(0, 0, 1, 0),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('image/x-icon');
  if MatchBytePattern(ABytes, TBytes.Create(0, 0, 2, 0),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('image/x-icon');
  if MatchBytePattern(ABytes, TBytes.Create($42, $4D),
    TBytes.Create($FF, $FF), False, False) then
    Exit('image/bmp');
  if MatchBytePattern(ABytes, TBytes.Create($47, $49, $46, $38, $37, $61),
    TBytes.Create($FF, $FF, $FF, $FF, $FF, $FF), False, False) then
    Exit('image/gif');
  if MatchBytePattern(ABytes, TBytes.Create($47, $49, $46, $38, $39, $61),
    TBytes.Create($FF, $FF, $FF, $FF, $FF, $FF), False, False) then
    Exit('image/gif');
  if MatchBytePattern(ABytes,
    TBytes.Create($52, $49, $46, $46, 0, 0, 0, 0, $57, $45, $42, $50, $56, $50),
    TBytes.Create($FF, $FF, $FF, $FF, 0, 0, 0, 0, $FF, $FF, $FF, $FF, $FF, $FF),
    False, False) then
    Exit('image/webp');
  if MatchBytePattern(ABytes,
    TBytes.Create($89, $50, $4E, $47, $0D, $0A, $1A, $0A),
    TBytes.Create($FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF), False, False) then
    Exit('image/png');
  if MatchBytePattern(ABytes, TBytes.Create($FF, $D8, $FF),
    TBytes.Create($FF, $FF, $FF), False, False) then
    Exit('image/jpeg');
end;

function SniffImage(const AData: string): string;
begin
  Result := SniffImage(TEncoding.UTF8.GetBytes(AData));
end;

{ Audio or video MIME type sniffing (§6.2). }

function SniffAudioVideo(const ABytes: TBytes): string;
begin
  Result := '';
  if MatchBytePattern(ABytes,
    TBytes.Create($46, $4F, $52, $4D, 0, 0, 0, 0, $41, $49, $46, $46),
    TBytes.Create($FF, $FF, $FF, $FF, 0, 0, 0, 0, $FF, $FF, $FF, $FF),
    False, False) then
    Exit('audio/aiff');
  if MatchBytePattern(ABytes, TBytes.Create($49, $44, $33),
    TBytes.Create($FF, $FF, $FF), False, False) then
    Exit('audio/mpeg');
  if MatchBytePattern(ABytes, TBytes.Create($4F, $67, $67, $53, 0),
    TBytes.Create($FF, $FF, $FF, $FF, $FF), False, False) then
    Exit('application/ogg');
  if MatchBytePattern(ABytes,
    TBytes.Create($4D, $54, $68, $64, 0, 0, 0, 6),
    TBytes.Create($FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF), False, False) then
    Exit('audio/midi');
  if MatchBytePattern(ABytes,
    TBytes.Create($52, $49, $46, $46, 0, 0, 0, 0, $41, $56, $49, $20),
    TBytes.Create($FF, $FF, $FF, $FF, 0, 0, 0, 0, $FF, $FF, $FF, $FF),
    False, False) then
    Exit('video/avi');
  if MatchBytePattern(ABytes,
    TBytes.Create($52, $49, $46, $46, 0, 0, 0, 0, $57, $41, $56, $45),
    TBytes.Create($FF, $FF, $FF, $FF, 0, 0, 0, 0, $FF, $FF, $FF, $FF),
    False, False) then
    Exit('audio/wave');
  if MatchesMp4Signature(ABytes) then
    Exit('video/mp4');
  if MatchesWebmSignature(ABytes) then
    Exit('video/webm');
  if MatchesMp3WithoutId3(ABytes) then
    Exit('audio/mpeg');
end;

function SniffAudioVideo(const AData: string): string;
begin
  Result := SniffAudioVideo(TEncoding.UTF8.GetBytes(AData));
end;

{ Font MIME type sniffing (§6.3). }

function SniffFont(const ABytes: TBytes): string;
var
  EotPattern, EotMask: TBytes;
  I: Integer;
begin
  Result := '';
  SetLength(EotPattern, 36);
  SetLength(EotMask, 36);
  EotPattern[34] := $4C;
  EotPattern[35] := $50;
  EotMask[34] := $FF;
  EotMask[35] := $FF;
  for I := 0 to 33 do
    EotMask[I] := 0;
  if MatchBytePattern(ABytes, EotPattern, EotMask, False, False) then
    Exit('application/vnd.ms-fontobject');
  if MatchBytePattern(ABytes, TBytes.Create(0, 1, 0, 0),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('font/ttf');
  if MatchBytePattern(ABytes, TBytes.Create($4F, $54, $54, $4F),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('font/otf');
  if MatchBytePattern(ABytes, TBytes.Create($74, $74, $63, $66),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('font/collection');
  if MatchBytePattern(ABytes, TBytes.Create($77, $4F, $46, $46),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('font/woff');
  if MatchBytePattern(ABytes, TBytes.Create($77, $4F, $46, $32),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('font/woff2');
end;

function SniffFont(const AData: string): string;
begin
  Result := SniffFont(TEncoding.UTF8.GetBytes(AData));
end;

{ Archive MIME type sniffing (§6.4). }

function SniffArchive(const ABytes: TBytes): string;
begin
  Result := '';
  if MatchBytePattern(ABytes, TBytes.Create($1F, $8B, $08),
    TBytes.Create($FF, $FF, $FF), False, False) then
    Exit('application/x-gzip');
  if MatchBytePattern(ABytes, TBytes.Create($50, $4B, $03, $04),
    TBytes.Create($FF, $FF, $FF, $FF), False, False) then
    Exit('application/zip');
  if MatchBytePattern(ABytes,
    TBytes.Create($52, $61, $72, $21, $1A, $07, 0),
    TBytes.Create($FF, $FF, $FF, $FF, $FF, $FF, $FF), False, False) then
    Exit('application/x-rar-compressed');
end;

function SniffArchive(const AData: string): string;
begin
  Result := SniffArchive(TEncoding.UTF8.GetBytes(AData));
end;

{ HTML sniffing: the §7.1 scriptable HTML patterns. }

function SniffHtml(const ABytes: TBytes): Boolean;
begin
  Result := MatchAsciiPattern(ABytes, '<!DOCTYPE HTML', True, True, True) or
    MatchAsciiPattern(ABytes, '<HTML', True, True, True) or
    MatchAsciiPattern(ABytes, '<HEAD', True, True, True) or
    MatchAsciiPattern(ABytes, '<SCRIPT', True, True, True) or
    MatchAsciiPattern(ABytes, '<IFRAME', True, True, True) or
    MatchAsciiPattern(ABytes, '<H1', True, True, True) or
    MatchAsciiPattern(ABytes, '<DIV', True, True, True) or
    MatchAsciiPattern(ABytes, '<FONT', True, True, True) or
    MatchAsciiPattern(ABytes, '<TABLE', True, True, True) or
    MatchAsciiPattern(ABytes, '<A', True, True, True) or
    MatchAsciiPattern(ABytes, '<STYLE', True, True, True) or
    MatchAsciiPattern(ABytes, '<TITLE', True, True, True) or
    MatchAsciiPattern(ABytes, '<B', True, True, True) or
    MatchAsciiPattern(ABytes, '<BODY', True, True, True) or
    MatchAsciiPattern(ABytes, '<BR', True, True, True) or
    MatchAsciiPattern(ABytes, '<P', True, True, True) or
    MatchAsciiPattern(ABytes, '<!--', False, True, True);
end;

function SniffHtml(const AData: string): Boolean;
begin
  Result := SniffHtml(TEncoding.UTF8.GetBytes(AData));
end;

{ Text or binary (§7.2). }

function SniffTextOrBinary(const ABytes: TBytes): string;
var
  HL: Integer;
begin
  HL := HeaderLength(ABytes);
  if (HL >= 2) and (((ABytes[0] = $FE) and (ABytes[1] = $FF)) or
     ((ABytes[0] = $FF) and (ABytes[1] = $FE))) then
    Exit('text/plain');
  if (HL >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and
     (ABytes[2] = $BF) then
    Exit('text/plain');
  if not ContainsBinaryDataByte(ABytes) then
    Exit('text/plain');
  Result := 'application/octet-stream';
end;

{ Identifying an unknown MIME type (§7.1). }

function SniffUnknown(const ABytes: TBytes; ASniffScriptable: Boolean): string;
var
  Matched: string;
begin
  if ASniffScriptable then
  begin
    if SniffHtml(ABytes) then
      Exit('text/html');
    if MatchAsciiPattern(ABytes, '<?xml', False, True, False) then
      Exit('text/xml');
    if MatchAsciiPattern(ABytes, '%PDF-', False, False, False) then
      Exit('application/pdf');
  end;
  if MatchAsciiPattern(ABytes, '%!PS-Adobe-', False, False, False) then
    Exit('application/postscript');
  if MatchBytePattern(ABytes, TBytes.Create($FE, $FF, 0, 0),
    TBytes.Create($FF, $FF, 0, 0), False, False) or
     MatchBytePattern(ABytes, TBytes.Create($FF, $FE, 0, 0),
    TBytes.Create($FF, $FF, 0, 0), False, False) or
     MatchBytePattern(ABytes, TBytes.Create($EF, $BB, $BF, 0),
    TBytes.Create($FF, $FF, $FF, 0), False, False) then
    Exit('text/plain');
  Matched := SniffImage(ABytes);
  if Matched <> '' then
    Exit(Matched);
  Matched := SniffAudioVideo(ABytes);
  if Matched <> '' then
    Exit(Matched);
  Matched := SniffArchive(ABytes);
  if Matched <> '' then
    Exit(Matched);
  if not ContainsBinaryDataByte(ABytes) then
    Exit('text/plain');
  Result := 'application/octet-stream';
end;

{ The §7/§8 computed MIME type. }

function SniffResponse(const ASuppliedMime: string; const ABytes: TBytes;
  const AOptions: TGpMimeSniffOptions): string;
var
  Mime: TGpMimeType;
  HasSupplied: Boolean;
  Matched, E: string;
begin
  Result := '';
  HasSupplied := TGpMimeType.TryParse(ASuppliedMime, Mime);
  case AOptions.Context of
    gpSniffTextTrack:
      Exit('text/vtt');
    gpSniffCacheManifest:
      Exit('text/cache-manifest');
    gpSniffPlugin:
      begin
        if HasSupplied then
          Exit(Mime.Serialize);
        Exit('application/octet-stream');
      end;
    gpSniffStyle, gpSniffScript:
      begin
        if HasSupplied then
          Exit(Mime.Serialize);
        Exit('');
      end;
    gpSniffImage:
      begin
        if HasSupplied and IsXmlMimeType(Mime) then
          Exit(Mime.Serialize);
        Matched := SniffImage(ABytes);
        if Matched <> '' then
          Exit(Matched);
        if HasSupplied then
          Exit(Mime.Serialize);
        Exit('');
      end;
    gpSniffAudioVideo:
      begin
        if HasSupplied and IsXmlMimeType(Mime) then
          Exit(Mime.Serialize);
        Matched := SniffAudioVideo(ABytes);
        if Matched <> '' then
          Exit(Matched);
        if HasSupplied then
          Exit(Mime.Serialize);
        Exit('');
      end;
    gpSniffFont:
      begin
        if HasSupplied and IsXmlMimeType(Mime) then
          Exit(Mime.Serialize);
        Matched := SniffFont(ABytes);
        if Matched <> '' then
          Exit(Matched);
        if HasSupplied then
          Exit(Mime.Serialize);
        Exit('');
      end;
  else
    { gpSniffBrowsingContext: the §7 algorithm. }
    if HasSupplied and (IsXmlMimeType(Mime) or IsHtmlMime(Mime)) then
      Exit(Mime.Serialize);
    E := '';
    if HasSupplied then
      E := Mime.Essence;
    if (not HasSupplied) or (E = 'unknown/unknown') or
       (E = 'application/unknown') or (E = '*/*') then
      Exit(SniffUnknown(ABytes, not AOptions.NoSniff));
    if AOptions.NoSniff then
      Exit(Mime.Serialize);
    if AOptions.CheckForApacheBug then
      Exit(SniffTextOrBinary(ABytes));
    if IsImageMimeType(Mime) then
    begin
      Matched := SniffImage(ABytes);
      if Matched <> '' then
        Exit(Matched);
    end;
    if IsAudioVideoMimeType(Mime) then
    begin
      Matched := SniffAudioVideo(ABytes);
      if Matched <> '' then
        Exit(Matched);
    end;
    Result := Mime.Serialize;
  end;
end;

function SniffResponse(const ASuppliedMime: string; const ABytes: TBytes): string;
var
  Options: TGpMimeSniffOptions;
begin
  Options := Default(TGpMimeSniffOptions);
  Options.Context := gpSniffBrowsingContext;
  Options.CheckForApacheBug := IsApacheBugSuppliedType(ASuppliedMime);
  Result := SniffResponse(ASuppliedMime, ABytes, Options);
end;

end.
