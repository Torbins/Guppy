{ This Source Code Form is subject to the terms of the Mozilla Public }
{ License, v. 2.0. If a copy of the MPL was not distributed with this }
{ file, You can obtain one at https://mozilla.org/MPL/2.0/. }

unit Gp.Url;

{$ALIGN 8}
{$MINENUMSIZE 4}
{$ZEROBASEDSTRINGS OFF}
{$HIGHCHARUNICODE ON}
{$INLINE ON}

interface

uses
  System.SysUtils, System.Classes, System.NetEncoding, System.Types,
  System.Generics.Collections, Gp.Base, Gp.Idna, Gp.Unicode, Gp.TextEncoding, Gp.Utf8, Gp.Utf16;

type
  EGpUrlException = class(Exception);

  TGpUrlSchemeKind = (gpUrlSchemeUnknown, gpUrlSchemeCustom, gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFile, gpUrlSchemeData, gpUrlSchemeAbout, gpUrlSchemeJavascript, gpUrlSchemeMailto, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss, gpUrlSchemeBlob);

  TGpUrlParts = record
    Scheme: string;
    UserInfo: string;
    Host: string;
    Port: Integer;
    Path: string;
    Query: string;
    Fragment: string;
    Opaque: string;
    HasAuthority: Boolean;
    HasPort: Boolean;
    HasQuery: Boolean;
    HasFragment: Boolean;
    CannotBeABase: Boolean;
    IsValid: Boolean;
    procedure Clear;
  end;

  TGpUrlOrigin = record
    Scheme: string;
    Host: string;
    Port: Integer;
    HasPort: Boolean;
    IsOpaque: Boolean;
    function Serialize: string;
    class function OpaqueOrigin: TGpUrlOrigin; static; inline;
  end;

  TGpPercent = record
  public
    class function IsUnreserved(C: Char): Boolean; static; inline;
    class function IsValidPercentEncoded(const S: string): Boolean; static;
    class function Encode(const S: string): string; static;
    class function EncodePath(const S: string): string; static;
    class function EncodeComponent(const S: string): string; static;
    class function EncodeQuery(const S: string): string; static;
    class function EncodeFragment(const S: string): string; static;
    class function Decode(const S: string): string; static;
    class function DecodeForm(const S: string): string; static;
    class function TryDecode(const S: string; out Value: string): Boolean; static;
    class function DecodeBytes(const S: string): TBytes; static;
    class function TryDecodeBytes(const S: string; out Value: TBytes): Boolean; static;
  end;

  TGpDataUrl = record
    MimeType: string;
    Data: TBytes;
    IsBase64: Boolean;
    function TryDecode(const AUrl: string; out AMimeType: string; out AData: TBytes; out AIsBase64: Boolean): Boolean;
  end;

  TGpUrlSearchParam = record
    Name: string;
    Value: string;
  end;

  TGpUrlSearchParams = class
  strict private
    FItems: TList<TGpUrlSearchParam>;
  public
    constructor Create; overload;
    constructor Create(const AQuery: string); overload;
    destructor Destroy; override;
    procedure Append(const AName, AValue: string);
    procedure Delete(const AName: string); overload;
    procedure Delete(const AName, AValue: string); overload;
    function Get(const AName: string): string;
    function GetAll(const AName: string): TArray<string>;
    function Has(const AName: string): Boolean; overload;
    function Has(const AName, AValue: string): Boolean; overload;
    procedure &Set(const AName, AValue: string);
    procedure Sort;
    function Serialize: string;
    function ToString: string; override;
    function GetEnumerator: TList<TGpUrlSearchParam>.TEnumerator;
    function Count: Integer;
  end;

  TGpUrl = record
  private
    FParts: TGpUrlParts;
    function GetSchemeKind: TGpUrlSchemeKind;
    function GetAuthority: string;
    function GetPathAndQuery: string;
    function GetOrigin: TGpUrlOrigin;
    function GetUser: string;
    function GetPassword: string;
    function GetHostName: string;
    function GetIsIPv6: Boolean;
    function GetPathDecoded: string;
    function GetQueryDecoded: string;
    function GetFragmentDecoded: string;
    function GetFilePath: string;
    function GetCannotBeABase: Boolean;
    function GetIsHttp: Boolean; inline;
    function GetIsHttps: Boolean; inline;
    function GetIsSecure: Boolean; inline;
    function GetIsFile: Boolean; inline;
    function GetIsData: Boolean; inline;
    function GetIsAbout: Boolean; inline;
    function GetEffectivePort: Integer; inline;
  public
    class function TryParse(const AInput: string; out AUrl: TGpUrl): Boolean; static;
    class function TryParseReference(const AInput: string; out AReference: TGpUrlParts): Boolean; static;
    class function TryParseAbsolute(const AInput: string; out AUrl: TGpUrl): Boolean; static; inline;
    class function Parse(const AInput: string): TGpUrl; static;
    class function TryResolve(const ABase, AReference: TGpUrl; out AResolved: TGpUrl): Boolean; overload; static;
    class function TryResolve(const ABase: TGpUrl; const AReference: string; out AResolved: TGpUrl): Boolean; overload; static;
    class function Resolve(const ABase: TGpUrl; const AReference: string): TGpUrl; overload; static;
    class function Resolve(const ABase, AReference: TGpUrl): TGpUrl; overload; static;
    class function TryDecodeData(const AInput: string; out AMimeType: string; out AData: TBytes; out AIsBase64: Boolean): Boolean; overload; static;
    class function SchemeKindFor(const AScheme: string): TGpUrlSchemeKind; static; inline;
    class function IsValidScheme(const S: string): Boolean; static; inline;
    class function RemoveDotSegments(const APath: string): string; static;
    class function PercentEncode(const S: string): string; static; inline;
    class function PercentDecode(const S: string): string; static; inline;
    class function DefaultPort(const AScheme: string): Integer; static; inline;
    class operator Initialize(out Dest: TGpUrl);
    class operator Finalize(var Dest: TGpUrl);
    class operator Assign(var Dest: TGpUrl; const [ref] Src: TGpUrl);
    class operator Implicit(const AInput: string): TGpUrl;
    class operator Implicit(const AUrl: TGpUrl): string; inline;
    class operator Equal(const ALeft, ARight: TGpUrl): Boolean; inline;
    class operator NotEqual(const ALeft, ARight: TGpUrl): Boolean; inline;
    procedure Clear;
    procedure Normalize;
    function Serialize: string;
    function ToString: string; inline;
    function Resolve(const AReference: string): TGpUrl; overload; inline;
    function TryDecodeData(out AMimeType: string; out AData: TBytes; out AIsBase64: Boolean): Boolean; overload; inline;
    function OriginString: string; inline;
    function Parts: TGpUrlParts; inline;
    function PathAndQuery: string; inline;
    function Authority: string; inline;
    function User: string; inline;
    function Password: string; inline;
    function HostName: string; inline;
    function EffectivePort: Integer; inline;
    function IsIPv6: Boolean; inline;
    function IsValid: Boolean; inline;
    function IsHttp: Boolean; inline;
    function IsHttps: Boolean; inline;
    function IsSecure: Boolean; inline;
    function IsFile: Boolean; inline;
    function IsData: Boolean; inline;
    function IsAbout: Boolean; inline;
    function CannotBeABase: Boolean; inline;
    property Scheme: string read FParts.Scheme;
    property UserInfo: string read FParts.UserInfo;
    property Host: string read FParts.Host;
    property Port: Integer read FParts.Port;
    property HasPort: Boolean read FParts.HasPort;
    property Path: string read FParts.Path;
    property Query: string read FParts.Query;
    property Fragment: string read FParts.Fragment;
    property Opaque: string read FParts.Opaque;
    property HasAuthority: Boolean read FParts.HasAuthority;
    property HasQuery: Boolean read FParts.HasQuery;
    property HasFragment: Boolean read FParts.HasFragment;
    property SchemeKind: TGpUrlSchemeKind read GetSchemeKind;
    property Origin: TGpUrlOrigin read GetOrigin;
    property PathDecoded: string read GetPathDecoded;
    property QueryDecoded: string read GetQueryDecoded;
    property FragmentDecoded: string read GetFragmentDecoded;
    property FilePath: string read GetFilePath;
  end;

implementation

function IsHexChar(C: Char): Boolean; forward;

function HexValue(C: Char): Integer; forward;

function ParseAuthority(const AAuthority: string; var AReference: TGpUrlParts): Boolean; forward;

function CleanUrlInput(const S: string): string;
begin
  Result := S;
  Result := StringReplace(Result, #9, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '', [rfReplaceAll]);
end;

procedure TGpUrlParts.Clear;
begin
  Scheme := '';
  UserInfo := '';
  Host := '';
  Port := -1;
  Path := '';
  Query := '';
  Fragment := '';
  Opaque := '';
  HasAuthority := False;
  HasPort := False;
  HasQuery := False;
  HasFragment := False;
  CannotBeABase := False;
  IsValid := False;
end;

function TGpUrlOrigin.Serialize: string;
begin
  if IsOpaque or (Scheme = '') then
    Exit('null');
  Result := Scheme + '://' + Host;
  if (Host = '') then
    Result := Scheme + '://';
  if HasPort and (Port >= 0) then
    Result := Result + ':' + IntToStr(Port);
end;

class function TGpUrlOrigin.OpaqueOrigin: TGpUrlOrigin;
begin
  Result.Scheme := '';
  Result.Host := '';
  Result.Port := -1;
  Result.HasPort := False;
  Result.IsOpaque := True;
end;

class function TGpPercent.IsUnreserved(C: Char): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or ((C >= '0') and (C <= '9')) or (C = '-') or (C = '.') or (C = '_') or (C = '~');
end;

class function TGpPercent.IsValidPercentEncoded(const S: string): Boolean;
var
  I, L: Integer;
begin
  Result := True;
  L := Length(S);
  I := 1;
  while I <= L do
  begin
    if S[I] = '%' then
    begin
      if I + 2 > L then
        Exit(False);
      if not IsHexChar(S[I + 1]) or not IsHexChar(S[I + 2]) then
        Exit(False);
      Inc(I, 3);
    end
    else
      Inc(I);
  end;
end;

function IsHexChar(C: Char): Boolean;
begin
  Result := ((C >= '0') and (C <= '9')) or ((C >= 'A') and (C <= 'F')) or ((C >= 'a') and (C <= 'f'));
end;

function HexValue(C: Char): Integer;
begin
  if (C >= '0') and (C <= '9') then
    Result := Ord(C) - Ord('0')
  else if (C >= 'A') and (C <= 'F') then
    Result := Ord(C) - Ord('A') + 10
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else
    Result := -1;
end;

type
  TGpIpv4ParseResult = (gpIpv4NotIpv4, gpIpv4Valid, gpIpv4Invalid);

function IsDecimalChar(C: Char): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function AllDecimal(const S: string): Boolean;
var
  C: Char;
begin
  Result := S <> '';
  if not Result then
    Exit;
  for C in S do
    if not IsDecimalChar(C) then
      Exit(False);
end;

function PartEndsInNumber(const S: string): Boolean;
var
  Rest: string;
  C: Char;
begin
  Result := False;
  if S = '' then
    Exit;
  if (Length(S) >= 2) and (S[1] = '0') and ((S[2] = 'x') or (S[2] = 'X')) then
  begin
    Rest := Copy(S, 3, MaxInt);
    if Rest = '' then
      Exit(True);
    for C in Rest do
      if HexValue(C) < 0 then
        Exit;
    Result := True;
  end
  else
    Result := AllDecimal(S);
end;

function ParseIpv4NumberDigits(const S: string; const ABase: Integer; out AValue: UInt64): Boolean;
var
  C: Char;
  Digit: Integer;
begin
  Result := False;
  AValue := 0;
  if S = '' then
    Exit;
  for C in S do
  begin
    if IsDecimalChar(C) then
      Digit := Ord(C) - Ord('0')
    else
      Digit := HexValue(C);
    if (Digit < 0) or (Digit >= ABase) then
      Exit;
    if AValue > (High(UInt64) - UInt64(Digit)) div UInt64(ABase) then
      Exit;
    AValue := AValue * UInt64(ABase) + UInt64(Digit);
  end;
  Result := True;
end;

function ParseIpv4Host(const AHost: string; out ANormalized: string): TGpIpv4ParseResult;
var
  H, Piece, Digits, TrailingDotHost: string;
  Pieces: TArray<string>;
  Values: TArray<UInt64>;
  I, NumParts: Integer;
  Base: Integer;
  Value, Address, LastMax: UInt64;
  PartsToCheck: TArray<string>;
  LastPart: string;
  B0, B1, B2, B3: UInt64;
begin
  Result := gpIpv4NotIpv4;
  ANormalized := '';
  H := LowerCase(AHost);
  if H = '' then
    Exit;

  TrailingDotHost := H;
  if TrailingDotHost.EndsWith('.') then
    TrailingDotHost := Copy(TrailingDotHost, 1, Length(TrailingDotHost) - 1);
  if TrailingDotHost = '' then
    Exit;

  PartsToCheck := TrailingDotHost.Split(['.']);
  if Length(PartsToCheck) = 0 then
    Exit;
  LastPart := PartsToCheck[High(PartsToCheck)];
  if not PartEndsInNumber(LastPart) then
    Exit;

  Result := gpIpv4Invalid;
  Pieces := TrailingDotHost.Split(['.']);
  NumParts := Length(Pieces);
  if (NumParts = 0) or (NumParts > 4) then
    Exit;

  SetLength(Values, NumParts);
  for I := 0 to NumParts - 1 do
  begin
    Piece := Pieces[I];
    if Piece = '' then
      Exit;
    Digits := Piece;
    Base := 10;
    if (Length(Digits) >= 2) and (Digits[1] = '0') and ((Digits[2] = 'x') or (Digits[2] = 'X')) then
    begin
      Base := 16;
      Digits := Copy(Digits, 3, MaxInt);
      if Digits = '' then
        Value := 0
      else if not ParseIpv4NumberDigits(Digits, Base, Value) then
        Exit;
    end
    else if (Length(Digits) > 1) and (Digits[1] = '0') then
    begin
      Base := 8;
      Digits := Copy(Digits, 2, MaxInt);
      if Digits = '' then
        Value := 0
      else if not ParseIpv4NumberDigits(Digits, Base, Value) then
        Exit;
    end
    else if not ParseIpv4NumberDigits(Digits, Base, Value) then
      Exit;
    Values[I] := Value;
  end;

  for I := 0 to NumParts - 2 do
    if Values[I] > 255 then
      Exit;
  LastMax := (UInt64(1) shl (8 * (5 - NumParts))) - 1;
  if Values[NumParts - 1] > LastMax then
    Exit;

  Address := Values[NumParts - 1];
  for I := 0 to NumParts - 2 do
    Address := Address + Values[I] * (UInt64(1) shl (8 * (3 - I)));

  B0 := (Address shr 24) and $FF;
  B1 := (Address shr 16) and $FF;
  B2 := (Address shr 8) and $FF;
  B3 := Address and $FF;
  ANormalized := IntToStr(B0) + '.' + IntToStr(B1) + '.' + IntToStr(B2) + '.' + IntToStr(B3);
  Result := gpIpv4Valid;
end;

function ParseIpv6Group(const S: string; out AValue: Word): Boolean;
var
  C: Char;
  Digit: Integer;
  N: Integer;
begin
  Result := False;
  AValue := 0;
  N := Length(S);
  if (N = 0) or (N > 4) then
    Exit;
  for C in S do
  begin
    Digit := HexValue(C);
    if Digit < 0 then
      Exit;
    AValue := Word((AValue * 16) + Digit);
  end;
  Result := True;
end;

function ParseStrictIpv4ForIpv6(const S: string; out AValue: Cardinal): Boolean;
var
  Pieces: TArray<string>;
  Piece: string;
  I: Integer;
  N: Cardinal;
  Value: UInt64;
begin
  Result := False;
  AValue := 0;
  Pieces := S.Split(['.']);
  if Length(Pieces) <> 4 then
    Exit;
  N := 0;
  for I := 0 to 3 do
  begin
    Piece := Pieces[I];
    if (Piece = '') or (Length(Piece) > 3) or not AllDecimal(Piece) then
      Exit;
    if (Length(Piece) > 1) and (Piece[1] = '0') then
      Exit;
    if not ParseIpv4NumberDigits(Piece, 10, Value) or (Value > 255) then
      Exit;
    N := N * Cardinal(256) + Cardinal(Value);
  end;
  AValue := Cardinal(N);
  Result := True;
end;

procedure AppendWord(var AValues: TArray<Word>; const AValue: Word);
var
  OldLen: Integer;
begin
  OldLen := Length(AValues);
  SetLength(AValues, OldLen + 1);
  AValues[OldLen] := AValue;
end;

function ParseIpv6Segment(const S: string; out AValues: TArray<Word>): Boolean;
var
  Pieces: TArray<string>;
  Piece: string;
  I, LastIdx, P: Integer;
  Group: Word;
  Ipv4: Cardinal;
begin
  Result := False;
  AValues := nil;
  if S = '' then
    Exit(True);
  Pieces := S.Split([':']);
  LastIdx := High(Pieces);
  for I := 0 to LastIdx do
  begin
    Piece := Pieces[I];
    if Piece = '' then
      Exit;
    P := Pos('.', Piece);
    if P > 0 then
    begin
      if I <> LastIdx then
        Exit;
      if not ParseStrictIpv4ForIpv6(Piece, Ipv4) then
        Exit;
      AppendWord(AValues, Word(Ipv4 shr 16));
      AppendWord(AValues, Word(Ipv4 and $FFFF));
    end
    else
    begin
      if not ParseIpv6Group(Piece, Group) then
        Exit;
      AppendWord(AValues, Group);
    end;
  end;
  Result := True;
end;

function Ipv6ToString(const AGroups: TArray<Word>): string;
var
  I, BestStart, BestLen, RunStart, RunLen: Integer;
  SB: TStringBuilder;
  NeedColon: Boolean;
  HexPart: string;
begin
  BestStart := -1;
  BestLen := 0;
  I := 0;
  while I < 8 do
  begin
    if AGroups[I] = 0 then
    begin
      RunStart := I;
      RunLen := 0;
      while (I < 8) and (AGroups[I] = 0) do
      begin
        Inc(I);
        Inc(RunLen);
      end;
      if (RunLen >= 2) and (RunLen > BestLen) then
      begin
        BestStart := RunStart;
        BestLen := RunLen;
      end;
    end
    else
      Inc(I);
  end;

  SB := TStringBuilder.Create;
  try
    NeedColon := False;
    I := 0;
    while I < 8 do
    begin
      if (BestStart >= 0) and (I = BestStart) then
      begin
        SB.Append('::');
        Inc(I, BestLen);
        NeedColon := False;
        if I >= 8 then
          Break;
      end
      else
      begin
        if NeedColon then
          SB.Append(':');
        HexPart := LowerCase(IntToHex(AGroups[I], 1));
        SB.Append(HexPart);
        NeedColon := True;
        Inc(I);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TryNormalizeIPv6(const AInput: string; out ANormalized: string): Boolean;
var
  S, HeadStr, TailStr: string;
  Head, Tail, Full: TArray<Word>;
  DoubleColonPos, Total, I, OutPos: Integer;
  HasCompression: Boolean;
begin
  Result := False;
  ANormalized := '';
  S := AInput;
  if S = '' then
    Exit;

  DoubleColonPos := Pos('::', S);
  HasCompression := DoubleColonPos > 0;
  if HasCompression then
  begin
    HeadStr := Copy(S, 1, DoubleColonPos - 1);
    TailStr := Copy(S, DoubleColonPos + 2, MaxInt);
    if Pos('::', TailStr) > 0 then
      Exit;
    if not ParseIpv6Segment(HeadStr, Head) then
      Exit;
    if not ParseIpv6Segment(TailStr, Tail) then
      Exit;
    Total := Length(Head) + Length(Tail);
    if Total > 7 then
      Exit;
    SetLength(Full, 8);
    OutPos := 0;
    for I := 0 to High(Head) do
    begin
      Full[OutPos] := Head[I];
      Inc(OutPos);
    end;
    for I := 0 to 8 - Total - 1 do
    begin
      Full[OutPos] := 0;
      Inc(OutPos);
    end;
    for I := 0 to High(Tail) do
    begin
      Full[OutPos] := Tail[I];
      Inc(OutPos);
    end;
  end
  else
  begin
    if not ParseIpv6Segment(S, Full) then
      Exit;
    if Length(Full) <> 8 then
      Exit;
  end;

  ANormalized := Ipv6ToString(Full);
  Result := True;
end;

function ContainsForbiddenHostCodePoint(const S: string): Boolean;
var
  C: Char;
  N: Integer;
begin
  Result := True;
  for C in S do
  begin
    N := Ord(C);
    if (N <= $1F) or (N = $7F) or (C = ' ') or (C = '#') or (C = '/') or
       (C = '<') or (C = '>') or (C = '?') or (C = '@') or (C = '[') or
       (C = '\') or (C = ']') or (C = '^') or (C = '|') then
      Exit;
  end;
  Result := False;
end;

class function TGpPercent.Encode(const S: string): string;
const
  Hex: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F');
var
  U8: UTF8String;
  I, L: Integer;
  B: Byte;
  C: AnsiChar;
  R: string;
  N: Integer;
begin
  U8 := TGpUtf8.Encode(S);
  L := Length(U8);
  N := 0;
  SetLength(R, L * 3);
  I := 1;
  while I <= L do
  begin
    C := U8[I];
    if IsUnreserved(Char(C)) and (Byte(C) < $80) then
    begin
      Inc(N);
      R[N] := Char(C);
    end
    else
    begin
      B := Byte(C);
      Inc(N);
      R[N] := '%';
      Inc(N);
      R[N] := Hex[B shr 4];
      Inc(N);
      R[N] := Hex[B and $0F];
    end;
    Inc(I);
  end;
  SetLength(R, N);
  Result := R;
end;

class function TGpPercent.EncodePath(const S: string): string;
var
  Enc: string;
begin
  Enc := Encode(S);
  Enc := StringReplace(Enc, '%2F', '/', [rfReplaceAll]);
  Enc := StringReplace(Enc, '%2f', '/', [rfReplaceAll]);
  Result := Enc;
end;

class function TGpPercent.EncodeComponent(const S: string): string;
begin
  Result := Encode(S);
end;

class function TGpPercent.EncodeQuery(const S: string): string;
begin
  Result := Encode(S);
end;

class function TGpPercent.EncodeFragment(const S: string): string;
begin
  Result := Encode(S);
end;

class function TGpPercent.Decode(const S: string): string;
var
  Tmp: string;
begin
  if TryDecode(S, Tmp) then
    Result := Tmp
  else
    Result := S;
end;

class function TGpPercent.DecodeForm(const S: string): string;
var
  S2: string;
begin
  S2 := StringReplace(S, '+', ' ', [rfReplaceAll]);
  Result := Decode(S2);
end;

class function TGpPercent.DecodeBytes(const S: string): TBytes;
var
  Tmp: TBytes;
begin
  if TryDecodeBytes(S, Tmp) then
    Result := Tmp
  else
    Result := TEncoding.UTF8.GetBytes(S);
end;

class function TGpPercent.TryDecodeBytes(const S: string; out Value: TBytes): Boolean;
var
  Raw: RawByteString;
  U8: UTF8String;
  I, L, N, H1, H2, ByteVal: Integer;
begin
  Result := True;
  U8 := TGpUtf8.Encode(S);
  L := Length(U8);
  SetLength(Raw, L);
  N := 0;
  I := 1;
  while I <= L do
  begin
    if (U8[I] = '%') and (I + 2 <= L) and IsHexChar(Char(U8[I + 1])) and IsHexChar(Char(U8[I + 2])) then
    begin
      H1 := HexValue(Char(U8[I + 1]));
      H2 := HexValue(Char(U8[I + 2]));
      ByteVal := (H1 shl 4) or H2;
      Inc(N);
      Raw[N] := AnsiChar(ByteVal);
      Inc(I, 3);
    end
    else if U8[I] = '%' then
    begin
      Result := False;
      Inc(N);
      Raw[N] := '%';
      Inc(I);
    end
    else
    begin
      Inc(N);
      Raw[N] := U8[I];
      Inc(I);
    end;
  end;
  SetLength(Raw, N);
  SetLength(Value, N);
  if N > 0 then
    Move(PAnsiChar(Raw)^, Value[0], N);
end;

class function TGpPercent.TryDecode(const S: string; out Value: string): Boolean;
var
  Raw: RawByteString;
  Bytes: TBytes;
  U8: UTF8String;
begin
  if not TryDecodeBytes(S, Bytes) then
  begin
    Value := S;
    Exit(False);
  end;
  SetLength(Raw, Length(Bytes));
  if Length(Bytes) > 0 then
    Move(Bytes[0], Raw[1], Length(Bytes));
  U8 := UTF8String(Raw);
  Result := TGpUtf8.TryDecode(U8, Value);
  if not Result then
  begin
    Value := TEncoding.UTF8.GetString(Bytes);
    Result := False;
  end;
end;

function TGpDataUrl.TryDecode(const AUrl: string; out AMimeType: string; out AData: TBytes; out AIsBase64: Boolean): Boolean;
begin
  Result := TGpUrl.TryDecodeData(AUrl, AMimeType, AData, AIsBase64);
end;

function DecodeUtf8Replacement(const AChunk: TBytes): string;
var
  Decoder: TGpTextDecoder;
begin
  Decoder := TGpTextDecoder.Create(TGpTextEncoding.Utf8, gpDecodeReplacement);
  try
    { Clear TGpTextDecoder.FAtStart; form-urlencoded content is not a BOM-prefixed stream. }
    Decoder.Feed(TBytes.Create(Ord('X')));
    Result := Decoder.Feed(AChunk) + Decoder.Finish;
  finally
    Decoder.Free;
  end;
end;

function FormDecode(const S: string): string;
var
  U8: UTF8String;
  Bytes: TBytes;
  I, L, N, H1, H2, ByteValue: Integer;
  Source: string;
begin
  Source := StringReplace(S, '+', ' ', [rfReplaceAll]);
  U8 := TGpUtf8.Encode(Source);
  L := Length(U8);
  SetLength(Bytes, L);
  N := 0;
  I := 1;
  while I <= L do
  begin
    if (U8[I] = '%') and (I + 2 <= L) and
       IsHexChar(Char(U8[I + 1])) and IsHexChar(Char(U8[I + 2])) then
    begin
      H1 := HexValue(Char(U8[I + 1]));
      H2 := HexValue(Char(U8[I + 2]));
      ByteValue := (H1 shl 4) or H2;
      Inc(N);
      Bytes[N - 1] := ByteValue;
      Inc(I, 3);
    end
    else
    begin
      Inc(N);
      Bytes[N - 1] := Byte(U8[I]);
      Inc(I);
    end;
  end;
  SetLength(Bytes, N);
  Result := DecodeUtf8Replacement(Bytes);
end;

function FormEncode(const S: string): string;
const
  Hex: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', 'A', 'B', 'C', 'D', 'E', 'F');
var
  U8: UTF8String;
  I, L, B: Integer;
  SB: TStringBuilder;
begin
  U8 := TGpUtf8.Encode(S);
  L := Length(U8);
  SB := TStringBuilder.Create;
  try
    for I := 1 to L do
    begin
      B := Byte(U8[I]);
      if B = Ord(' ') then
        SB.Append('+')
      else if ((B >= Ord('A')) and (B <= Ord('Z'))) or
              ((B >= Ord('a')) and (B <= Ord('z'))) or
              ((B >= Ord('0')) and (B <= Ord('9'))) or
              (B = Ord('*')) or (B = Ord('-')) or
              (B = Ord('.')) or (B = Ord('_')) then
        SB.Append(Char(B))
      else
      begin
        SB.Append('%');
        SB.Append(Hex[B shr 4]);
        SB.Append(Hex[B and $0F]);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function CompareNames(const ALeft, ARight: string): Integer;
var
  I, L, MinLen: Integer;
  C1, C2: Char;
begin
  L := Length(ALeft);
  MinLen := L;
  if Length(ARight) < MinLen then
    MinLen := Length(ARight);
  for I := 1 to MinLen do
  begin
    C1 := ALeft[I];
    C2 := ARight[I];
    if C1 < C2 then
      Exit(-1);
    if C1 > C2 then
      Exit(1);
  end;
  if L < Length(ARight) then
    Exit(-1);
  if L > Length(ARight) then
    Exit(1);
  Result := 0;
end;

constructor TGpUrlSearchParams.Create;
begin
  inherited Create;
  FItems := TList<TGpUrlSearchParam>.Create;
end;

constructor TGpUrlSearchParams.Create(const AQuery: string);
var
  Q, Piece: string;
  I, P, Start, L: Integer;
  Item: TGpUrlSearchParam;
begin
  Item := Default(TGpUrlSearchParam);
  Create;
  Q := AQuery;
  if Q = '' then
    Exit;
  if Q[1] = '?' then
    Q := Copy(Q, 2, MaxInt);
  if Q = '' then
    Exit;

  Start := 1;
  L := Length(Q);
  I := 1;
  while I <= L + 1 do
  begin
    if (I > L) or (Q[I] = '&') then
    begin
      Piece := Copy(Q, Start, I - Start);
      if Piece <> '' then
      begin
        P := Pos('=', Piece);
        if P = 0 then
        begin
          Item.Name := FormDecode(Piece);
          Item.Value := '';
        end
        else
        begin
          Item.Name := FormDecode(Copy(Piece, 1, P - 1));
          Item.Value := FormDecode(Copy(Piece, P + 1, MaxInt));
        end;
        FItems.Add(Item);
      end;
      Start := I + 1;
    end;
    Inc(I);
  end;
end;

destructor TGpUrlSearchParams.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TGpUrlSearchParams.Append(const AName, AValue: string);
var
  Item: TGpUrlSearchParam;
begin
  Item := Default(TGpUrlSearchParam);
  Item.Name := AName;
  Item.Value := AValue;
  FItems.Add(Item);
end;

procedure TGpUrlSearchParams.Delete(const AName: string);
var
  I: Integer;
begin
  for I := FItems.Count - 1 downto 0 do
    if FItems[I].Name = AName then
      FItems.Delete(I);
end;

procedure TGpUrlSearchParams.Delete(const AName, AValue: string);
var
  I: Integer;
begin
  for I := FItems.Count - 1 downto 0 do
    if (FItems[I].Name = AName) and (FItems[I].Value = AValue) then
      FItems.Delete(I);
end;

function TGpUrlSearchParams.Get(const AName: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to FItems.Count - 1 do
    if FItems[I].Name = AName then
      Exit(FItems[I].Value);
end;

function TGpUrlSearchParams.GetAll(const AName: string): TArray<string>;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FItems.Count - 1 do
    if FItems[I].Name = AName then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FItems[I].Value;
    end;
end;

function TGpUrlSearchParams.Has(const AName: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FItems.Count - 1 do
    if FItems[I].Name = AName then
      Exit(True);
end;

function TGpUrlSearchParams.Has(const AName, AValue: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FItems.Count - 1 do
    if (FItems[I].Name = AName) and (FItems[I].Value = AValue) then
      Exit(True);
end;

procedure TGpUrlSearchParams.&Set(const AName, AValue: string);
var
  I, FirstIdx: Integer;
  Item: TGpUrlSearchParam;
begin
  FirstIdx := -1;
  for I := 0 to FItems.Count - 1 do
    if FItems[I].Name = AName then
    begin
      FirstIdx := I;
      Break;
    end;

  if FirstIdx < 0 then
  begin
    Append(AName, AValue);
    Exit;
  end;

  Item := FItems[FirstIdx];
  Item.Value := AValue;
  FItems[FirstIdx] := Item;
  for I := FItems.Count - 1 downto 0 do
    if (I <> FirstIdx) and (FItems[I].Name = AName) then
      FItems.Delete(I);
end;

procedure TGpUrlSearchParams.Sort;
var
  I, J: Integer;
  Key: TGpUrlSearchParam;
begin
  for I := 1 to FItems.Count - 1 do
  begin
    Key := FItems[I];
    J := I - 1;
    while (J >= 0) and (CompareNames(FItems[J].Name, Key.Name) > 0) do
    begin
      FItems[J + 1] := FItems[J];
      Dec(J);
    end;
    FItems[J + 1] := Key;
  end;
end;

function TGpUrlSearchParams.Serialize: string;
var
  I: Integer;
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    for I := 0 to FItems.Count - 1 do
    begin
      if I > 0 then
        SB.Append('&');
      SB.Append(FormEncode(FItems[I].Name));
      SB.Append('=');
      SB.Append(FormEncode(FItems[I].Value));
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TGpUrlSearchParams.ToString: string;
begin
  Result := Serialize;
end;

function TGpUrlSearchParams.GetEnumerator: TList<TGpUrlSearchParam>.TEnumerator;
begin
  Result := FItems.GetEnumerator;
end;

function TGpUrlSearchParams.Count: Integer;
begin
  Result := FItems.Count;
end;

class function TGpUrl.SchemeKindFor(const AScheme: string): TGpUrlSchemeKind;
var
  S: string;
begin
  S := LowerCase(AScheme);
  if S = 'http' then
    Exit(gpUrlSchemeHttp);
  if S = 'https' then
    Exit(gpUrlSchemeHttps);
  if S = 'file' then
    Exit(gpUrlSchemeFile);
  if S = 'data' then
    Exit(gpUrlSchemeData);
  if S = 'about' then
    Exit(gpUrlSchemeAbout);
  if S = 'javascript' then
    Exit(gpUrlSchemeJavascript);
  if S = 'mailto' then
    Exit(gpUrlSchemeMailto);
  if S = 'ftp' then
    Exit(gpUrlSchemeFtp);
  if S = 'ws' then
    Exit(gpUrlSchemeWs);
  if S = 'wss' then
    Exit(gpUrlSchemeWss);
  if S = 'blob' then
    Exit(gpUrlSchemeBlob);
  if S = '' then
    Exit(gpUrlSchemeUnknown);
  Result := gpUrlSchemeCustom;
end;

class function TGpUrl.IsValidScheme(const S: string): Boolean;
var
  I, L: Integer;
  C: Char;
begin
  Result := False;
  L := Length(S);
  if L = 0 then
    Exit;
  if not (((S[1] >= 'A') and (S[1] <= 'Z')) or ((S[1] >= 'a') and (S[1] <= 'z'))) then
    Exit;
  for I := 2 to L do
  begin
    C := S[I];
    if not (((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or ((C >= '0') and (C <= '9')) or (C = '+') or (C = '-') or (C = '.')) then
      Exit;
  end;
  Result := True;
end;

class function TGpUrl.DefaultPort(const AScheme: string): Integer;
var
  S: string;
begin
  S := LowerCase(AScheme);
  if (S = 'http') or (S = 'ws') then
    Exit(80);
  if (S = 'https') or (S = 'wss') then
    Exit(443);
  if S = 'ftp' then
    Exit(21);
  Result := -1;
end;

class function TGpUrl.TryParseReference(const AInput: string; out AReference: TGpUrlParts): Boolean;
var
  S, Rest, Scheme, Frag, BeforeFrag: string;
  P, HashPos, QPos, SchemePos: Integer;
  SchemeFound, ValidAuthority: Boolean;
begin
  AReference.Clear;
  S := CleanUrlInput(AInput);
  SchemeFound := False;
  Scheme := '';
  Rest := S;
  SchemePos := Pos(':', S);
  if SchemePos > 1 then
  begin
    Scheme := Copy(S, 1, SchemePos - 1);
    if IsValidScheme(Scheme) then
    begin
      SchemeFound := True;
      Rest := Copy(S, SchemePos + 1, MaxInt);
    end;
  end;
  AReference.Scheme := LowerCase(Scheme);
  HashPos := Pos('#', Rest);
  if HashPos > 0 then
  begin
    Frag := Copy(Rest, HashPos + 1, MaxInt);
    BeforeFrag := Copy(Rest, 1, HashPos - 1);
    AReference.HasFragment := True;
    AReference.Fragment := Frag;
  end
  else
    BeforeFrag := Rest;
  QPos := Pos('?', BeforeFrag);
  if QPos > 0 then
  begin
    AReference.HasQuery := True;
    AReference.Query := Copy(BeforeFrag, QPos + 1, MaxInt);
    BeforeFrag := Copy(BeforeFrag, 1, QPos - 1);
  end;
  if SchemeFound and (SchemeKindFor(Scheme) in [gpUrlSchemeData, gpUrlSchemeAbout, gpUrlSchemeJavascript, gpUrlSchemeMailto, gpUrlSchemeBlob, gpUrlSchemeCustom, gpUrlSchemeWss, gpUrlSchemeWs]) then
  begin
    if not BeforeFrag.StartsWith('//') then
    begin
      AReference.CannotBeABase := True;
      AReference.Opaque := BeforeFrag;
      if AReference.HasQuery then
        AReference.Opaque := AReference.Opaque + '?' + AReference.Query;
      AReference.Path := '';
      AReference.IsValid := True;
      Exit(True);
    end;
  end;
  if BeforeFrag.StartsWith('//') then
  begin
    AReference.HasAuthority := True;
    P := Pos('/', Copy(BeforeFrag, 3, MaxInt));
    if P > 0 then
    begin
      if not ParseAuthority(Copy(BeforeFrag, 3, P - 1), AReference) then
        Exit(False);
      AReference.Path := Copy(BeforeFrag, P + 2, MaxInt);
    end
    else
    begin
      if not ParseAuthority(Copy(BeforeFrag, 3, MaxInt), AReference) then
        Exit(False);
      AReference.Path := '';
    end;
  end
  else
  begin
    AReference.HasAuthority := False;
    AReference.Path := BeforeFrag;
  end;
  if AReference.HasAuthority and (AReference.Path = '') then
  begin
    if (AReference.Host <> '') or
       (TGpUrl.SchemeKindFor(AReference.Scheme) in
         [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFile, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss]) then
      AReference.Path := '/';
  end;
  ValidAuthority := True;
  AReference.IsValid := ValidAuthority;
  Result := ValidAuthority;
end;

{ WHATWG userinfo percent-encode: UTF-8 percent-encode non-ASCII code points
  (e.g. 'é' -> '%C3%A9'); ASCII, including the ':' user:password separator, is
  preserved. }
function EncodeUserInfo(const AValue: string): string;
var
  I: Integer;
  CP: Cardinal;
  U8: UTF8String;
  Ch: AnsiChar;
begin
  Result := '';
  I := 1;
  while I <= Length(AValue) do
  begin
    CP := Ord(AValue[I]);
    if (CP >= $D800) and (CP <= $DBFF) and (I < Length(AValue)) then
    begin
      CP := $10000 + ((CP - $D800) shl 10) + (Ord(AValue[I + 1]) - $DC00);
      Inc(I);
    end;
    if CP <= $7F then
      Result := Result + Char(CP)
    else
    begin
      U8 := TGpUtf8.Encode(TGpUnicode.CodePointToString(CP));
      for Ch in U8 do
        Result := Result + '%' + IntToHex(Byte(Ch), 2);
    end;
    Inc(I);
  end;
end;

function ParseAuthority(const AAuthority: string; var AReference: TGpUrlParts): Boolean;
var
  Auth, UserInfo, HostPort, Host, PortStr, NormalizedHost, Ipv6Host: string;
  P, BracketEnd: Integer;
  PortValue: UInt64;
  PortNumber: Integer;
  Ipv4Result: TGpIpv4ParseResult;
  HasUserInfo: Boolean;
begin
  Auth := AAuthority;
  P := LastDelimiter('@', Auth);
  HasUserInfo := P > 0;
  if P > 0 then
  begin
    UserInfo := Copy(Auth, 1, P - 1);
    HostPort := Copy(Auth, P + 1, MaxInt);
    { WHATWG userinfo percent-encode: UTF-8 percent-encode non-ASCII
      (e.g. 'é' -> '%C3%A9'); ASCII, incl. the ':' user:password separator,
      is preserved. }
    UserInfo := EncodeUserInfo(UserInfo);
  end
  else
  begin
    UserInfo := '';
    HostPort := Auth;
  end;
  AReference.UserInfo := UserInfo;

  if HostPort.StartsWith('[') then
  begin
    BracketEnd := Pos(']', HostPort);
    if BracketEnd = 0 then
      Exit(False);
    if not TryNormalizeIPv6(Copy(HostPort, 2, BracketEnd - 2), Ipv6Host) then
      Exit(False);
    Host := '[' + Ipv6Host + ']';
    PortStr := '';
    if Length(HostPort) > BracketEnd then
    begin
      if HostPort[BracketEnd + 1] <> ':' then
        Exit(False);
      PortStr := Copy(HostPort, BracketEnd + 2, MaxInt);
    end;
  end
  else
  begin
    P := LastDelimiter(':', HostPort);
    if P > 0 then
    begin
      Host := Copy(HostPort, 1, P - 1);
      PortStr := Copy(HostPort, P + 1, MaxInt);
    end
    else
    begin
      Host := HostPort;
      PortStr := '';
    end;
    if Host = '' then
    begin
      if (TGpUrl.SchemeKindFor(AReference.Scheme) in
           [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss]) or
         HasUserInfo or (P > 0) or (PortStr <> '') then
        Exit(False);
    end
    else
    begin
      if ContainsForbiddenHostCodePoint(Host) or (Pos(':', Host) > 0) then
        Exit(False);
      if (Pos('%', Host) > 0) and
         (TGpUrl.SchemeKindFor(AReference.Scheme) in
           [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFile, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss]) then
      begin
        var PercentDecodedHost: string;
        if not TGpPercent.TryDecode(Host, PercentDecodedHost) then
          Exit(False);
        if ContainsForbiddenHostCodePoint(PercentDecodedHost) then
          Exit(False);
        Host := PercentDecodedHost;
        { A percent-decoded host must not contain a literal ':' (e.g. from
          %3A) or a bare '%' (e.g. from %25), as those are invalid in a host. }
        if (Pos(':', Host) > 0) or (Pos('%', Host) > 0) then
          Exit(False);
      end;
      Host := LowerCase(Host);
      { IDNA2008 ToASCII for non-ASCII hosts in special schemes (RFC 5891). }
      if (TGpUrl.SchemeKindFor(AReference.Scheme) in
           [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFile, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss]) then
      begin
        var HasNonAscii: Boolean := False;
        var Ch: Char;
        for Ch in Host do
        begin
          if Ord(Ch) > $7F then
          begin
            HasNonAscii := True;
            Break;
          end;
        end;
        if HasNonAscii then
        begin
          var AsciiHost: UnicodeString;
          var IdnaError: TGpIdnaError;
          AsciiHost := TGpIdna.ToAscii(Host, IdnaError);
          if IdnaError <> gieNone then
            Exit(False);
          Host := AsciiHost;
        end;
      end;
      { WHATWG: file://localhost/... is equivalent to file:///... (empty host). }
      if (TGpUrl.SchemeKindFor(AReference.Scheme) = gpUrlSchemeFile) and
         (Host = 'localhost') then
        Host := '';
      Ipv4Result := ParseIpv4Host(Host, NormalizedHost);
      if Ipv4Result = gpIpv4Invalid then
        Exit(False);
      if Ipv4Result = gpIpv4Valid then
        Host := NormalizedHost;
    end;
  end;

  if PortStr <> '' then
  begin
    if not AllDecimal(PortStr) then
      Exit(False);
    if not ParseIpv4NumberDigits(PortStr, 10, PortValue) then
      Exit(False);
    if PortValue > 65535 then
      Exit(False);
    PortNumber := Integer(PortValue);
    AReference.HasPort := True;
    AReference.Port := PortNumber;
  end
  else
  begin
    AReference.HasPort := False;
    AReference.Port := -1;
  end;

  AReference.Host := Host;
  Result := True;
end;

class function TGpUrl.TryParse(const AInput: string; out AUrl: TGpUrl): Boolean;
var
  R: TGpUrlParts;
begin
  AUrl.Clear;
  if not TryParseReference(AInput, R) then
    Exit(False);
  if R.Scheme = '' then
    Exit(False);
  if not R.IsValid then
    Exit(False);
  if R.CannotBeABase then
  begin
    AUrl.FParts := R;
    Exit(True);
  end;
  if SchemeKindFor(R.Scheme) in [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFile, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss] then
  begin
    if not R.HasAuthority then
    begin
      if SchemeKindFor(R.Scheme) = gpUrlSchemeFile then
        R.HasAuthority := True
      else
        Exit(False);
    end;
    R.Path := RemoveDotSegments(R.Path);
    if R.Path = '' then
      R.Path := '/';
  end;
  if (SchemeKindFor(R.Scheme) = gpUrlSchemeFile) and (R.Path = '') then
    R.Path := '/';
  AUrl.FParts := R;
  Result := True;
end;

class function TGpUrl.TryParseAbsolute(const AInput: string; out AUrl: TGpUrl): Boolean;
begin
  Result := TryParse(AInput, AUrl);
end;

class function TGpUrl.Parse(const AInput: string): TGpUrl;
begin
  if not TryParse(AInput, Result) then
    raise EGpUrlException.Create('Invalid absolute URL: ' + AInput);
end;

class function TGpUrl.RemoveDotSegments(const APath: string): string;
var
  SL: TStringList;
  Segments: TStringList;
  S: string;
  TrailingSlash: Boolean;
  I, C: Integer;
  HadLeadingSlash: Boolean;
begin
  SL := TStringList.Create;
  Segments := TStringList.Create;
  try
    SL.StrictDelimiter := True;
    SL.Delimiter := '/';
    SL.DelimitedText := APath;
    HadLeadingSlash := APath.StartsWith('/');
    TrailingSlash := APath.EndsWith('/') or APath.EndsWith('/.') or APath.EndsWith('/..');
    for I := 0 to SL.Count - 1 do
    begin
      S := SL[I];
      if (S = '') or (S = '.') then
        Continue;
      if S = '..' then
      begin
        if Segments.Count > 0 then
          Segments.Delete(Segments.Count - 1);
      end
      else
        Segments.Add(S);
    end;
    Result := '';
    if HadLeadingSlash then
      Result := '/';
    for I := 0 to Segments.Count - 1 do
    begin
      Result := Result + Segments[I];
      if I < Segments.Count - 1 then
        Result := Result + '/';
    end;
    if TrailingSlash and (Segments.Count > 0) then
      Result := Result + '/';
    if (Result = '') and HadLeadingSlash then
      Result := '/';
  finally
    SL.Free;
    Segments.Free;
  end;
end;

function TGpUrl.Resolve(const AReference: string): TGpUrl;
begin
  Result := Resolve(Self, AReference);
end;

class function TGpUrl.Resolve(const ABase: TGpUrl; const AReference: string): TGpUrl;
begin
  if not TryResolve(ABase, AReference, Result) then
    raise EGpUrlException.Create('Cannot resolve URL reference: ' + AReference);
end;

class function TGpUrl.Resolve(const ABase, AReference: TGpUrl): TGpUrl;
begin
  if not TryResolve(ABase, AReference, Result) then
    raise EGpUrlException.Create('Cannot resolve URL reference');
end;

class function TGpUrl.TryResolve(const ABase: TGpUrl; const AReference: string; out AResolved: TGpUrl): Boolean;
var
  R: TGpUrlParts;
  Ref: TGpUrl;
begin
  AResolved.Clear;
  if ABase.CannotBeABase then
  begin
    if AReference = '' then
    begin
      AResolved := ABase;
      AResolved.FParts.HasFragment := False;
      AResolved.FParts.Fragment := '';
      Exit(True);
    end;
    if AReference.StartsWith('#') then
    begin
      AResolved := ABase;
      AResolved.FParts.HasFragment := True;
      AResolved.FParts.Fragment := Copy(AReference, 2, MaxInt);
      Exit(True);
    end;
    if TGpUrl.TryParse(AReference, Ref) then
    begin
      AResolved := Ref;
      Exit(True);
    end;
    Exit(False);
  end;
  if TryParse(AReference, Ref) then
  begin
    AResolved := Ref;
    Exit(True);
  end;
  if not TryParseReference(AReference, R) then
    Exit(False);
  if not R.IsValid then
    Exit(False);
  Ref.FParts := R;
  Result := TryResolve(ABase, Ref, AResolved);
end;

class function TGpUrl.TryResolve(const ABase, AReference: TGpUrl; out AResolved: TGpUrl): Boolean;
var
  R: TGpUrlParts;
  BasePath, MergedPath, RefPath: string;
  P: Integer;
begin
  AResolved.Clear;
  if AReference.Scheme <> '' then
  begin
    AResolved := AReference;
    Exit(True);
  end;
  if ABase.Scheme = '' then
    Exit(False);
  AResolved.FParts := ABase.FParts;
  AResolved.FParts.HasFragment := AReference.HasFragment;
  AResolved.FParts.Fragment := AReference.Fragment;
  if not AReference.HasQuery and not AReference.HasFragment and not AReference.HasAuthority and
     (AReference.Path = '') and (AReference.Opaque = '') then
  begin
    if not ABase.CannotBeABase then
      Exit(True);
  end;
  if AReference.HasAuthority then
  begin
    AResolved.FParts.UserInfo := AReference.UserInfo;
    AResolved.FParts.Host := AReference.Host;
    AResolved.FParts.Port := AReference.Port;
    AResolved.FParts.HasPort := AReference.HasPort;
    AResolved.FParts.HasAuthority := True;
    RefPath := AReference.Path;
    if RefPath = '' then
      RefPath := '/';
    AResolved.FParts.Path := RemoveDotSegments(RefPath);
    AResolved.FParts.HasQuery := AReference.HasQuery;
    AResolved.FParts.Query := AReference.Query;
    Exit(True);
  end;
  if AReference.Path = '' then
  begin
    if AReference.HasQuery then
    begin
      AResolved.FParts.HasQuery := True;
      AResolved.FParts.Query := AReference.Query;
    end;
    Exit(True);
  end;
  RefPath := AReference.Path;
  if RefPath.StartsWith('/') then
    MergedPath := RefPath
  else
  begin
    BasePath := ABase.Path;
    if BasePath = '' then
      MergedPath := '/' + RefPath
    else
    begin
      P := LastDelimiter('/', BasePath);
      if P > 0 then
        MergedPath := Copy(BasePath, 1, P) + RefPath
      else
        MergedPath := '/' + RefPath;
    end;
  end;
  AResolved.FParts.Path := RemoveDotSegments(MergedPath);
  AResolved.FParts.HasQuery := AReference.HasQuery;
  AResolved.FParts.Query := AReference.Query;
  Result := True;
end;

function TGpUrl.GetOrigin: TGpUrlOrigin;
var
  K: TGpUrlSchemeKind;
begin
  Result := TGpUrlOrigin.OpaqueOrigin;
  K := SchemeKindFor(FParts.Scheme);
  if K in [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFtp, gpUrlSchemeWs, gpUrlSchemeWss] then
  begin
    Result.Scheme := FParts.Scheme;
    Result.Host := FParts.Host;
    Result.IsOpaque := False;
    if FParts.HasPort and (FParts.Port >= 0) then
    begin
      Result.HasPort := FParts.Port <> DefaultPort(FParts.Scheme);
      Result.Port := FParts.Port;
    end
    else
      Result.HasPort := False;
    if Result.HasPort then
      Result.Port := FParts.Port
    else
      Result.Port := -1; // normalized: explicit default port == no port
  end;
end;

function TGpUrl.OriginString: string;
begin
  Result := Origin.Serialize;
end;

function TGpUrl.GetSchemeKind: TGpUrlSchemeKind;
begin
  Result := SchemeKindFor(FParts.Scheme);
end;

function TGpUrl.GetAuthority: string;
begin
  Result := '';
  if not FParts.HasAuthority then
    Exit;
  if FParts.UserInfo <> '' then
    Result := FParts.UserInfo + '@';
  Result := Result + FParts.Host;
  if FParts.HasPort and (FParts.Port >= 0) then
    Result := Result + ':' + IntToStr(FParts.Port);
end;

function TGpUrl.GetPathAndQuery: string;
begin
  if FParts.CannotBeABase then
  begin
    Result := FParts.Opaque;
    if FParts.HasQuery then
      Result := Result + '?' + FParts.Query;
    Exit;
  end;
  Result := FParts.Path;
  if FParts.HasQuery then
    Result := Result + '?' + FParts.Query;
end;

function TGpUrl.PathAndQuery: string;
begin
  Result := GetPathAndQuery;
end;

function TGpUrl.Authority: string;
begin
  Result := GetAuthority;
end;

function TGpUrl.GetUser: string;
var
  P: Integer;
begin
  P := Pos(':', FParts.UserInfo);
  if P > 0 then
    Result := Copy(FParts.UserInfo, 1, P - 1)
  else
    Result := FParts.UserInfo;
end;

function TGpUrl.GetPassword: string;
var
  P: Integer;
begin
  P := Pos(':', FParts.UserInfo);
  if P > 0 then
    Result := Copy(FParts.UserInfo, P + 1, MaxInt)
  else
    Result := '';
end;

function TGpUrl.User: string;
begin
  Result := GetUser;
end;

function TGpUrl.Password: string;
begin
  Result := GetPassword;
end;

function TGpUrl.GetHostName: string;
begin
  Result := FParts.Host;
  if Result.StartsWith('[') and Result.EndsWith(']') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function TGpUrl.HostName: string;
begin
  Result := GetHostName;
end;

function TGpUrl.GetIsIPv6: Boolean;
begin
  Result := FParts.Host.StartsWith('[') and FParts.Host.EndsWith(']');
end;

function TGpUrl.IsIPv6: Boolean;
begin
  Result := GetIsIPv6;
end;

function TGpUrl.GetEffectivePort: Integer;
begin
  if FParts.HasPort and (FParts.Port >= 0) then
    Result := FParts.Port
  else
    Result := DefaultPort(FParts.Scheme);
end;

function TGpUrl.EffectivePort: Integer;
begin
  Result := GetEffectivePort;
end;

function TGpUrl.GetPathDecoded: string;
begin
  Result := TGpPercent.Decode(FParts.Path);
end;

function TGpUrl.GetQueryDecoded: string;
begin
  Result := TGpPercent.Decode(FParts.Query);
end;

function TGpUrl.GetFragmentDecoded: string;
begin
  Result := TGpPercent.Decode(FParts.Fragment);
end;

function TGpUrl.GetFilePath: string;
var
  P: string;
begin
  Result := '';
  if SchemeKindFor(FParts.Scheme) <> gpUrlSchemeFile then
    Exit;
  P := TGpPercent.Decode(FParts.Path);
  if FParts.HasAuthority and (FParts.Host <> '') and (FParts.Host <> 'localhost') then
  begin
    Result := '\\' + FParts.Host + StringReplace(P, '/', '\', [rfReplaceAll]);
    Exit;
  end;
  if (Length(P) >= 3) and (P[1] = '/') and (P[3] = ':') then
    P := Copy(P, 2, MaxInt);
  Result := StringReplace(P, '/', '\', [rfReplaceAll]);
end;

function TGpUrl.GetCannotBeABase: Boolean;
begin
  Result := FParts.CannotBeABase;
end;

function TGpUrl.GetIsHttp: Boolean;
begin
  Result := SchemeKindFor(FParts.Scheme) = gpUrlSchemeHttp;
end;

function TGpUrl.GetIsHttps: Boolean;
begin
  Result := SchemeKindFor(FParts.Scheme) = gpUrlSchemeHttps;
end;

function TGpUrl.GetIsSecure: Boolean;
begin
  Result := SchemeKindFor(FParts.Scheme) in [gpUrlSchemeHttps, gpUrlSchemeWss];
end;

function TGpUrl.GetIsFile: Boolean;
begin
  Result := SchemeKindFor(FParts.Scheme) = gpUrlSchemeFile;
end;

function TGpUrl.GetIsData: Boolean;
begin
  Result := SchemeKindFor(FParts.Scheme) = gpUrlSchemeData;
end;

function TGpUrl.GetIsAbout: Boolean;
begin
  Result := SchemeKindFor(FParts.Scheme) = gpUrlSchemeAbout;
end;

function TGpUrl.IsHttp: Boolean;
begin
  Result := GetIsHttp;
end;

function TGpUrl.IsHttps: Boolean;
begin
  Result := GetIsHttps;
end;

function TGpUrl.IsSecure: Boolean;
begin
  Result := GetIsSecure;
end;

function TGpUrl.IsFile: Boolean;
begin
  Result := GetIsFile;
end;

function TGpUrl.IsData: Boolean;
begin
  Result := GetIsData;
end;

function TGpUrl.IsAbout: Boolean;
begin
  Result := GetIsAbout;
end;

function TGpUrl.CannotBeABase: Boolean;
begin
  Result := GetCannotBeABase;
end;

function TGpUrl.IsValid: Boolean;
begin
  Result := FParts.IsValid;
end;

procedure TGpUrl.Clear;
begin
  FParts.Clear;
end;

procedure TGpUrl.Normalize;
begin
  if FParts.HasAuthority then
    FParts.Path := RemoveDotSegments(FParts.Path);
  FParts.Host := LowerCase(FParts.Host);
end;

function TGpUrl.Serialize: string;
begin
  Result := FParts.Scheme + ':';
  if FParts.CannotBeABase then
  begin
    Result := Result + FParts.Opaque;
    if FParts.HasQuery then
      Result := Result + '?' + FParts.Query;
    if FParts.HasFragment then
      Result := Result + '#' + FParts.Fragment;
    Exit;
  end;
  if FParts.HasAuthority then
  begin
    Result := Result + '//';
    if FParts.UserInfo <> '' then
      Result := Result + FParts.UserInfo + '@';
    Result := Result + FParts.Host;
    if FParts.HasPort and (FParts.Port >= 0) then
      Result := Result + ':' + IntToStr(FParts.Port);
  end;
  Result := Result + FParts.Path;
  if FParts.HasQuery then
    Result := Result + '?' + FParts.Query;
  if FParts.HasFragment then
    Result := Result + '#' + FParts.Fragment;
end;

function TGpUrl.ToString: string;
begin
  Result := Serialize;
end;

function TGpUrl.Parts: TGpUrlParts;
begin
  Result := FParts;
end;

class operator TGpUrl.Initialize(out Dest: TGpUrl);
begin
  Dest.Clear;
end;

class operator TGpUrl.Finalize(var Dest: TGpUrl);
begin
end;

class operator TGpUrl.Assign(var Dest: TGpUrl; const [Ref] Src: TGpUrl);
begin
  Dest.FParts := Src.FParts;
end;

class operator TGpUrl.Implicit(const AInput: string): TGpUrl;
begin
  if not TryParse(AInput, Result) then
    Result.Clear;
end;

class operator TGpUrl.Implicit(const AUrl: TGpUrl): string;
begin
  Result := AUrl.Serialize;
end;

class operator TGpUrl.Equal(const ALeft, ARight: TGpUrl): Boolean;
begin
  Result := ALeft.Serialize = ARight.Serialize;
end;

class operator TGpUrl.NotEqual(const ALeft, ARight: TGpUrl): Boolean;
begin
  Result := not (ALeft = ARight);
end;

class function TGpUrl.PercentEncode(const S: string): string;
begin
  Result := TGpPercent.Encode(S);
end;

class function TGpUrl.PercentDecode(const S: string): string;
begin
  Result := TGpPercent.Decode(S);
end;

class function TGpUrl.TryDecodeData(const AInput: string; out AMimeType: string; out AData: TBytes; out AIsBase64: Boolean): Boolean;
var
  S, Meta, Payload: string;
  Comma, HashPos: Integer;
  B: TBytes;
begin
  Result := False;
  AMimeType := '';
  AData := nil;
  AIsBase64 := False;
  S := AInput;
  if (Length(S) >= 5) and (LowerCase(Copy(S, 1, 5)) = 'data:') then
    S := Copy(S, 6, MaxInt)
  else
  begin
    var U: TGpUrl;
    if TGpUrl.TryParse(AInput, U) and (U.SchemeKind = gpUrlSchemeData) then
      S := U.Opaque
    else
      Exit;
  end;
  Comma := Pos(',', S);
  if Comma <= 0 then
    Exit;
  Meta := Copy(S, 1, Comma - 1);
  Payload := Copy(S, Comma + 1, MaxInt);
  HashPos := Pos('#', Payload);
  if HashPos > 0 then
    Payload := Copy(Payload, 1, HashPos - 1);
  if Meta.EndsWith(';base64') then
  begin
    AIsBase64 := True;
    Meta := Copy(Meta, 1, Length(Meta) - Length(';base64'));
  end
  else if Meta.ToLower.EndsWith(';base64') then
  begin
    AIsBase64 := True;
    Meta := Copy(Meta, 1, Length(Meta) - Length(';base64'));
  end;
  if Meta = '' then
    AMimeType := 'text/plain;charset=US-ASCII'
  else
    AMimeType := Meta;
  if AIsBase64 then
  begin
    try
      B := TNetEncoding.Base64.DecodeStringToBytes(Payload);
    except
      on E: Exception do
        Exit;
    end;
    AData := B;
  end
  else
  begin
    if not TGpPercent.TryDecodeBytes(Payload, B) then
      B := TEncoding.UTF8.GetBytes(TGpPercent.Decode(Payload));
    AData := B;
  end;
  Result := True;
end;

function TGpUrl.TryDecodeData(out AMimeType: string; out AData: TBytes; out AIsBase64: Boolean): Boolean;
begin
  Result := TryDecodeData(Serialize, AMimeType, AData, AIsBase64);
end;

end.

