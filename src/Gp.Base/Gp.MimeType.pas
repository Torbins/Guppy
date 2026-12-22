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

  { MIME sniffing (WHATWG §7-8, staged subset). }

  { Sniff an image MIME type from the leading bytes of a resource.
    Returns '' when no image signature matches. }
  function SniffImage(const ABytes: TBytes): string; overload;
  { Sniff an image MIME type from a string (isomorphic decoded). }
  function SniffImage(const AData: string): string; overload;
  { Sniff HTML from the leading bytes of a resource. }
  function SniffHtml(const ABytes: TBytes): Boolean; overload;
  function SniffHtml(const AData: string): Boolean; overload;
  { Sniff the computed MIME type of a resource from its supplied Content-Type
    and leading bytes. Returns the MIME type string (may be '' on failure). }
  function SniffResponse(const ASuppliedMime: string; const ABytes: TBytes): string; overload;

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
  AMime.AType := '';
  AMime.SubType := '';
  AMime.Params := nil;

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

{ Image MIME type sniffing (WHATWG §6.1). }

function SniffImage(const ABytes: TBytes): string;
var
  L: Integer;
begin
  Result := '';
  L := Length(ABytes);
  if L = 0 then
    Exit;

  { image/x-icon: 00 00 01 00 }
  if (L >= 4) and (ABytes[0] = 0) and (ABytes[1] = 0) and (ABytes[2] = 1) and (ABytes[3] = 0) then
    Exit('image/x-icon');
  { image/x-icon (cursor): 00 00 02 00 }
  if (L >= 4) and (ABytes[0] = 0) and (ABytes[1] = 0) and (ABytes[2] = 2) and (ABytes[3] = 0) then
    Exit('image/x-icon');
  { image/bmp: 42 4D }
  if (L >= 2) and (ABytes[0] = $42) and (ABytes[1] = $4D) then
    Exit('image/bmp');
  { image/gif: GIF87a / GIF89a }
  if (L >= 6) and (ABytes[0] = 71) and (ABytes[1] = 73) and (ABytes[2] = 70) and (ABytes[3] = 56) and
     (ABytes[4] = 57) and (ABytes[5] = 97) then
    Exit('image/gif');
  if (L >= 6) and (ABytes[0] = 71) and (ABytes[1] = 73) and (ABytes[2] = 70) and (ABytes[3] = 56) and
     (ABytes[4] = 57) and (ABytes[5] = 98) then
    Exit('image/gif');
  { image/webp: RIFF .... WEBPVP }
  if (L >= 14) and (ABytes[0] = 82) and (ABytes[1] = 73) and (ABytes[2] = 70) and (ABytes[3] = 70) and
     (ABytes[8] = 87) and (ABytes[9] = 69) and (ABytes[10] = 66) and (ABytes[11] = 80) and
     (ABytes[12] = 86) and (ABytes[13] = 80) then
    Exit('image/webp');
  { image/png: 89 50 4E 47 0D 0A 1A 0A }
  if (L >= 8) and (ABytes[0] = 137) and (ABytes[1] = 80) and (ABytes[2] = 78) and (ABytes[3] = 71) and
     (ABytes[4] = 13) and (ABytes[5] = 10) and (ABytes[6] = 26) and (ABytes[7] = 10) then
    Exit('image/png');
  { image/jpeg: FF D8 FF }
  if (L >= 3) and (ABytes[0] = 255) and (ABytes[1] = 216) and (ABytes[2] = 255) then
    Exit('image/jpeg');
end;

function SniffImage(const AData: string): string;
begin
  Result := SniffImage(TEncoding.UTF8.GetBytes(AData));
end;

{ HTML sniffing (WHATWG §8.1, staged): check for ASCII-case-insensitive '<!DOCTYPE html'
  after an optional UTF-8 BOM and leading ASCII whitespace. }

function SniffHtml(const ABytes: TBytes): Boolean; overload;
const
  DOCTYPE_HTML: string = '<!doctype html';
var
  L, I, P: Integer;
  Ch: Char;
begin
  Result := False;
  L := Length(ABytes);
  P := 0;
  { Skip a UTF-8 BOM. }
  if (L >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
    P := 3;
  { Skip leading ASCII whitespace (tab, LF, FF, CR, space). }
  while (P < L) and (ABytes[P] in [9, 10, 12, 13, 32]) do
    Inc(P);
  if L - P < Length(DOCTYPE_HTML) then
    Exit;
  for I := 1 to Length(DOCTYPE_HTML) do
  begin
    Ch := Char(ABytes[P + I - 1]);
    if (Ch >= 'A') and (Ch <= 'Z') then
      Ch := Char(Ord(Ch) + 32);
    if Ch <> DOCTYPE_HTML[I] then
      Exit;
  end;
  Result := True;
end;

function SniffHtml(const AData: string): Boolean;
begin
  Result := SniffHtml(TEncoding.UTF8.GetBytes(AData));
end;

{ Response sniffing (WHATWG §7.1-7.2, staged subset). }

function SniffResponse(const ASuppliedMime: string; const ABytes: TBytes): string;
var
  Mime: TGpMimeType;
  Img: string;
begin
  Result := '';
  { If a supplied MIME type is present and parseable, use it. }
  if ASuppliedMime <> '' then
  begin
    if TGpMimeType.TryParse(ASuppliedMime, Mime) then
    begin
      Result := Mime.Serialize;
      Exit;
    end;
    { Supplied but unparseable -> fall through to sniffing. }
  end;
  { Sniff binary signatures. }
  Img := SniffImage(ABytes);
  if Img <> '' then
  begin
    Result := Img;
    Exit;
  end;
  { Sniff HTML. }
  if SniffHtml(ABytes) then
  begin
    Result := 'text/html';
    Exit;
  end;
  Result := '';
end;

end.
