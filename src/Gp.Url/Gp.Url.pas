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
    // No Finalize operator: only managed record/string fields, finalized by the RTL.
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

type
  TGpUrlEncodeSet = (gpUrlEncC0, gpUrlEncFragment, gpUrlEncQuery,
    gpUrlEncSpecialQuery, gpUrlEncPath, gpUrlEncUserinfo);
  TGpBasicUrlState = (bpasSchemeStart, bpasScheme, bpasNoScheme,
    bpasSpecialRelativeOrAuthority, bpasPathOrAuthority, bpasRelative,
    bpasRelativeSlash, bpasSpecialAuthoritySlashes,
    bpasSpecialAuthorityIgnoreSlashes, bpasAuthority, bpasHost, bpasPort,
    bpasFile, bpasFileSlash, bpasFileHost, bpasPathStart, bpasPath,
    bpasOpaquePath, bpasQuery, bpasFragment);

const
  gpUrlEofCodePoint = Cardinal($110000);

function IsAsciiAlphaCP(const CP: Cardinal): Boolean;
begin
  Result := ((CP >= Ord('A')) and (CP <= Ord('Z'))) or
    ((CP >= Ord('a')) and (CP <= Ord('z')));
end;

function IsAsciiDigitCP(const CP: Cardinal): Boolean;
begin
  Result := (CP >= Ord('0')) and (CP <= Ord('9'));
end;

function IsAsciiAlnumCP(const CP: Cardinal): Boolean;
begin
  Result := IsAsciiAlphaCP(CP) or IsAsciiDigitCP(CP);
end;

function IsHexDigitCP(const CP: Cardinal): Boolean;
begin
  Result := IsAsciiDigitCP(CP) or
    ((CP >= Ord('A')) and (CP <= Ord('F'))) or
    ((CP >= Ord('a')) and (CP <= Ord('f')));
end;

function HexDigitValueCP(const CP: Cardinal): Integer;
begin
  Result := -1;
  if IsAsciiDigitCP(CP) then
    Result := Integer(CP - Ord('0'))
  else if (CP >= Ord('A')) and (CP <= Ord('F')) then
    Result := Integer(CP - Ord('A') + 10)
  else if (CP >= Ord('a')) and (CP <= Ord('f')) then
    Result := Integer(CP - Ord('a') + 10);
end;

function IsSpecialSchemeName(const S: string): Boolean;
begin
  Result := (S = 'ftp') or (S = 'file') or (S = 'http') or (S = 'https') or
    (S = 'ws') or (S = 'wss');
end;

procedure AppendByteToArray(var AValues: TArray<Byte>; const B: Byte);
begin
  SetLength(AValues, Length(AValues) + 1);
  AValues[High(AValues)] := B;
end;

procedure AppendUtf8Bytes(const CPIn: Cardinal; var AValues: TArray<Byte>);
var
  CP: Cardinal;
begin
  CP := CPIn;
  if (CP >= $D800) and (CP <= $DFFF) then
    CP := $FFFD;
  if CP < $80 then
    AppendByteToArray(AValues, Byte(CP))
  else if CP < $800 then
  begin
    AppendByteToArray(AValues, Byte($C0 or (CP shr 6)));
    AppendByteToArray(AValues, Byte($80 or (CP and $3F)));
  end
  else if CP < $10000 then
  begin
    AppendByteToArray(AValues, Byte($E0 or (CP shr 12)));
    AppendByteToArray(AValues, Byte($80 or ((CP shr 6) and $3F)));
    AppendByteToArray(AValues, Byte($80 or (CP and $3F)));
  end
  else
  begin
    AppendByteToArray(AValues, Byte($F0 or (CP shr 18)));
    AppendByteToArray(AValues, Byte($80 or ((CP shr 12) and $3F)));
    AppendByteToArray(AValues, Byte($80 or ((CP shr 6) and $3F)));
    AppendByteToArray(AValues, Byte($80 or (CP and $3F)));
  end;
end;

function PercentEncodeCodePoint(const CP: Cardinal;
  ASet: TGpUrlEncodeSet): string;
var
  Bytes: TArray<Byte>;
  B: Byte;
  InSet: Boolean;
begin
  Bytes := nil;
  AppendUtf8Bytes(CP, Bytes);
  Result := '';
  for B in Bytes do
  begin
    InSet := (B <= $1F) or (B >= $7F);
    if not InSet then
      case ASet of
        gpUrlEncFragment:
          InSet := (B = 32) or (B = 34) or (B = 60) or (B = 62) or (B = 96);
        gpUrlEncQuery:
          InSet := (B = 32) or (B = 34) or (B = 35) or (B = 60) or (B = 62);
        gpUrlEncSpecialQuery:
          InSet := (B = 32) or (B = 34) or (B = 35) or (B = 39) or
            (B = 60) or (B = 62);
        gpUrlEncPath:
          InSet := (B = 32) or (B = 34) or (B = 35) or (B = 60) or (B = 62) or
            (B = 63) or (B = 94) or (B = 96) or (B = 123) or (B = 125);
        gpUrlEncUserinfo:
          InSet := (B = 32) or (B = 34) or (B = 35) or (B = 47) or (B = 58) or
            (B = 59) or (B = 60) or (B = 61) or (B = 62) or (B = 63) or
            (B = 64) or ((B >= 91) and (B <= 93)) or (B = 94) or (B = 96) or
            (B = 123) or (B = 124) or (B = 125);
      else
        InSet := False;
      end;
    if InSet then
      Result := Result + '%' + IntToHex(B, 2)
    else
      Result := Result + Char(B);
  end;
end;

function PercentEncodeText(const S: string; ASet: TGpUrlEncodeSet): string;
var
  CP: Cardinal;
begin
  Result := '';
  for CP in TGpUnicode.CodePoints(S) do
    Result := Result + PercentEncodeCodePoint(CP, ASet);
end;

function SplitOnSlashStrict(const P: string): TArray<string>;
var
  Start, I, L: Integer;
begin
  Result := nil;
  Start := 1;
  L := Length(P);
  for I := 1 to L + 1 do
    if (I > L) or (P[I] = '/') then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(P, Start, I - Start);
      Start := I + 1;
    end;
end;

function PathListFromPathString(const P: string): TArray<string>;
begin
  Result := nil;
  if P <> '' then
  begin
    if P[1] = '/' then
      Result := SplitOnSlashStrict(Copy(P, 2, MaxInt))
    else
      Result := SplitOnSlashStrict(P);
  end;
end;

function PathStringFromList(const AList: TArray<string>): string;
var
  Seg: string;
begin
  Result := '';
  for Seg in AList do
    Result := Result + '/' + Seg;
end;

procedure AppendPathSegment(var AList: TArray<string>; const ASeg: string);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := ASeg;
end;

function ClonePathList(const AList: TArray<string>): TArray<string>;
var
  Seg: string;
begin
  Result := nil;
  for Seg in AList do
    AppendPathSegment(Result, Seg);
end;

function IsSingleDotSegment(const S: string): Boolean;
begin
  Result := (S = '.') or SameText(S, '%2e');
end;

function IsDoubleDotSegment(const S: string): Boolean;
begin
  Result := (S = '..') or SameText(S, '.%2e') or SameText(S, '%2e.') or
    SameText(S, '%2e%2e');
end;

function IsNormalizedDriveSegment(const S: string): Boolean;
var
  CPs: TArray<Cardinal>;
begin
  Result := False;
  CPs := TGpUnicode.CodePoints(S);
  if Length(CPs) = 2 then
    Result := IsAsciiAlphaCP(CPs[0]) and (CPs[1] = Ord(':'));
end;

function IsWindowsDriveString(const S: string): Boolean;
var
  CPs: TArray<Cardinal>;
begin
  Result := False;
  CPs := TGpUnicode.CodePoints(S);
  if Length(CPs) = 2 then
    Result := IsAsciiAlphaCP(CPs[0]) and
      ((CPs[1] = Ord(':')) or (CPs[1] = Ord('|')));
end;

procedure NormalizeDriveString(var S: string);
begin
  if Length(S) >= 2 then
    S[2] := ':';
end;

function StartsWithWindowsDriveLetter(const CPs: TArray<Cardinal>;
  AStart: Integer): Boolean;
var
  Remaining: Integer;
begin
  Result := False;
  Remaining := Length(CPs) - AStart;
  if Remaining >= 2 then
    if IsAsciiAlphaCP(CPs[AStart]) and
      ((CPs[AStart + 1] = Ord(':')) or (CPs[AStart + 1] = Ord('|'))) then
    begin
      Result := (Remaining = 2);
      if Remaining > 2 then
        Result := (CPs[AStart + 2] = Ord('/')) or (CPs[AStart + 2] = Ord('\')) or
          (CPs[AStart + 2] = Ord('?')) or (CPs[AStart + 2] = Ord('#'));
    end;
end;

procedure ShortenPathList(var AList: TArray<string>; const AScheme: string);
begin
  if (AScheme = 'file') and (Length(AList) = 1) and
    IsNormalizedDriveSegment(AList[0]) then
  begin
    { Keep the drive segment. }
  end
  else if Length(AList) > 0 then
    SetLength(AList, Length(AList) - 1);
end;

function Ipv4NumberIsValid(const S: string): Boolean;
var
  Text: string;
  CPs: TArray<Cardinal>;
  CP: Cardinal;
  R: Integer;
  Digit: Integer;
begin
  Result := False;
  if S = '' then
    Exit;
  Text := S;
  R := 10;
  if (Length(Text) >= 2) and (Text[1] = '0') and
    ((Text[2] = 'x') or (Text[2] = 'X')) then
  begin
    R := 16;
    Text := Copy(Text, 3, MaxInt);
  end
  else if (Length(Text) >= 2) and (Text[1] = '0') then
  begin
    R := 8;
    Text := Copy(Text, 2, MaxInt);
  end;
  if Text = '' then
  begin
    Result := True;
    Exit;
  end;
  Result := True;
  CPs := TGpUnicode.CodePoints(Text);
  for CP in CPs do
  begin
    Digit := HexDigitValueCP(CP);
    if (Digit < 0) or (Digit >= R) then
      Result := False;
  end;
end;

function EndsInNumberChecker(const S: string): Boolean;
var
  Parts: TArray<string>;
  Last: string;
  CP: Cardinal;
  AllDigits: Boolean;
begin
  Result := False;
  if S = '' then
    Exit;
  Parts := SplitOnSlashStrict(StringReplace(S, '.', '/', [rfReplaceAll]));
  if Length(Parts) > 0 then
    if Parts[High(Parts)] = '' then
      SetLength(Parts, Length(Parts) - 1);
  if Length(Parts) = 0 then
    Exit;
  Last := Parts[High(Parts)];
  if Last = '' then
    Exit;
  AllDigits := True;
  for CP in TGpUnicode.CodePoints(Last) do
    if not IsAsciiDigitCP(CP) then
      AllDigits := False;
  if AllDigits then
    Result := True
  else
    Result := Ipv4NumberIsValid(Last);
end;

function IsForbiddenHostCodePoint(const CP: Cardinal): Boolean;
begin
  Result := (CP = 0) or (CP = 9) or (CP = 10) or (CP = 13) or (CP = 32) or
    (CP = 35) or (CP = 47) or (CP = 58) or (CP = 60) or (CP = 62) or
    (CP = 63) or (CP = 64) or (CP = 91) or (CP = 92) or (CP = 93) or
    (CP = 94) or (CP = 124);
end;

function IsForbiddenDomainCodePoint(const CP: Cardinal): Boolean;
begin
  Result := (CP <= $1F) or (CP = 32) or (CP = 35) or (CP = 37) or
    (CP = 47) or (CP = 58) or (CP = 60) or (CP = 62) or (CP = 63) or
    (CP = 64) or (CP = 91) or (CP = 92) or (CP = 93) or (CP = 94) or
    (CP = 124) or (CP = 127);
end;

function ParseIPv6Value(const S: string; out ANormalized: string): Boolean;
var
  CPs: TArray<Cardinal>;
  Address: TArray<Word>;
  P, PieceIndex, Compress, Value, Len2, NumbersSeen, IPv4Piece, Num: Integer;
  Swaps, TmpWord: Integer;
  Failed, Done: Boolean;
  C: Cardinal;
  TmpW: Word;

  function At(const Index: Integer): Cardinal;
  begin
    Result := gpUrlEofCodePoint;
    if (Index >= 0) and (Index < Length(CPs)) then
      Result := CPs[Index];
  end;

begin
  Result := False;
  ANormalized := '';
  CPs := TGpUnicode.CodePoints(S);
  SetLength(Address, 8);
  P := 0;
  PieceIndex := 0;
  Compress := -1;
  Failed := False;
  Done := False;
  C := At(P);
  if C = Ord(':') then
  begin
    if At(P + 1) <> Ord(':') then
      Failed := True
    else
    begin
      P := P + 2;
      PieceIndex := 1;
      Compress := PieceIndex;
    end;
  end;
  while (not Failed) and (not Done) and (At(P) <> gpUrlEofCodePoint) do
  begin
    if PieceIndex = 8 then
    begin
      Failed := True;
      Break;
    end;
    if At(P) = Ord(':') then
    begin
      if Compress >= 0 then
      begin
        Failed := True;
        Break;
      end;
      Inc(P);
      Inc(PieceIndex);
      Compress := PieceIndex;
      Continue;
    end;
    Value := 0;
    Len2 := 0;
    while (Len2 < 4) and IsHexDigitCP(At(P)) do
    begin
      Value := (Value * 16) + HexDigitValueCP(At(P));
      Inc(P);
      Inc(Len2);
    end;
    if At(P) = Ord('.') then
    begin
      if Len2 = 0 then
        Failed := True
      else
      begin
        Dec(P, Len2);
        if PieceIndex > 6 then
          Failed := True
        else
        begin
          NumbersSeen := 0;
          while (At(P) <> gpUrlEofCodePoint) and (not Failed) do
          begin
            IPv4Piece := -1;
            if NumbersSeen > 0 then
            begin
              if (At(P) = Ord('.')) and (NumbersSeen < 4) then
                Inc(P)
              else
                Failed := True;
            end;
            if (not Failed) and (not IsAsciiDigitCP(At(P))) then
              Failed := True;
            while (not Failed) and IsAsciiDigitCP(At(P)) do
            begin
              Num := Integer(At(P) - Ord('0'));
              if IPv4Piece < 0 then
                IPv4Piece := Num
              else if IPv4Piece = 0 then
                Failed := True
              else
                IPv4Piece := (IPv4Piece * 10) + Num;
              if IPv4Piece > 255 then
                Failed := True
              else
                Inc(P);
            end;
            if not Failed then
            begin
              Address[PieceIndex] := Word((Address[PieceIndex] * 256) + IPv4Piece);
              Inc(NumbersSeen);
              if (NumbersSeen = 2) or (NumbersSeen = 4) then
                Inc(PieceIndex);
            end;
          end;
          if NumbersSeen <> 4 then
            Failed := True;
        end;
      end;
      Done := True;
    end
    else
    begin
      if At(P) = Ord(':') then
      begin
        Inc(P);
        if At(P) = gpUrlEofCodePoint then
          Failed := True;
      end
      else if At(P) <> gpUrlEofCodePoint then
        Failed := True;
      if not Failed then
      begin
        Address[PieceIndex] := Word(Value);
        Inc(PieceIndex);
      end;
    end;
  end;
  if Failed then
    Exit;
  if Compress >= 0 then
  begin
    Swaps := PieceIndex - Compress;
    PieceIndex := 7;
    while (PieceIndex <> 0) and (Swaps > 0) do
    begin
      TmpWord := Compress + Swaps - 1;
      TmpW := Address[PieceIndex];
      Address[PieceIndex] := Address[TmpWord];
      Address[TmpWord] := TmpW;
      Dec(PieceIndex);
      Dec(Swaps);
    end;
  end
  else if PieceIndex <> 8 then
    Exit;
  ANormalized := Ipv6ToString(Address);
  Result := True;
end;

function PercentDecodeHostBytes(const AInput: string): TBytes;
var
  CPs: TArray<Cardinal>;
  Acc: TArray<Byte>;
  Bytes: TArray<Byte>;
  I: Integer;
  B: Byte;
begin
  CPs := TGpUnicode.CodePoints(AInput);
  Acc := nil;
  I := 0;
  while I < Length(CPs) do
  begin
    if (CPs[I] = Ord('%')) and (I + 2 < Length(CPs)) and
      IsHexDigitCP(CPs[I + 1]) and IsHexDigitCP(CPs[I + 2]) then
    begin
      AppendByteToArray(Acc, Byte((HexDigitValueCP(CPs[I + 1]) * 16) +
        HexDigitValueCP(CPs[I + 2])));
      Inc(I, 3);
    end
    else
    begin
      Bytes := nil;
      AppendUtf8Bytes(CPs[I], Bytes);
      for B in Bytes do
        AppendByteToArray(Acc, B);
      Inc(I);
    end;
  end;
  SetLength(Result, Length(Acc));
  if Length(Acc) > 0 then
    Move(Acc[0], Result[0], Length(Acc));
end;

function DecodeUtf8NoBomBytes(const ABytes: TBytes): string;
var
  Slice: TBytes;
  Start, I: Integer;
begin
  Start := 0;
  if (Length(ABytes) >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and
    (ABytes[2] = $BF) then
    Start := 3;
  SetLength(Slice, Length(ABytes) - Start);
  for I := Start to High(ABytes) do
    Slice[I - Start] := ABytes[I];
  Result := DecodeUtf8Replacement(Slice);
end;

function IsAsciiText(const S: string): Boolean;
var
  CP: Cardinal;
begin
  Result := True;
  for CP in TGpUnicode.CodePoints(S) do
    if CP > 127 then
      Result := False;
end;

function LowerAsciiText(const S: string): string;
var
  CPs: TArray<Cardinal>;
  CP: Cardinal;
  I: Integer;
begin
  Result := '';
  CPs := TGpUnicode.CodePoints(S);
  for I := 0 to High(CPs) do
  begin
    CP := CPs[I];
    if (CP >= Ord('A')) and (CP <= Ord('Z')) then
      CP := CP + 32;
    Result := Result + TGpUnicode.CodePointToString(CP);
  end;
end;

function ParseHostValue(const AInput: string; AIsOpaque: Boolean;
  out AHost: string): Boolean;
var
  CP: Cardinal;
  Domain, AsciiDomain, Normalized: string;
  IdnaError: TGpIdnaError;
  Ipv4Result: TGpIpv4ParseResult;
begin
  Result := False;
  AHost := '';
  try
    if AInput.StartsWith('[') then
    begin
      if not AInput.EndsWith(']') then
        Exit;
      if not ParseIPv6Value(Copy(AInput, 2, Length(AInput) - 2), Normalized) then
        Exit;
      AHost := '[' + Normalized + ']';
      Result := True;
    end
    else if AIsOpaque then
    begin
      for CP in TGpUnicode.CodePoints(AInput) do
        if IsForbiddenHostCodePoint(CP) then
          Exit;
      AHost := PercentEncodeText(AInput, gpUrlEncC0);
      Result := True;
    end
    else
    begin
      Domain := DecodeUtf8NoBomBytes(PercentDecodeHostBytes(AInput));
      if IsAsciiText(Domain) then
        AsciiDomain := LowerAsciiText(Domain)
      else
      begin
        AsciiDomain := TGpIdna.ToAscii(Domain, IdnaError);
        if IdnaError <> gieNone then
          Exit;
      end;
      if AsciiDomain = '' then
        Exit;
      for CP in TGpUnicode.CodePoints(AsciiDomain) do
        if IsForbiddenDomainCodePoint(CP) then
          Exit;
      if EndsInNumberChecker(AsciiDomain) then
      begin
        Ipv4Result := ParseIpv4Host(AsciiDomain, Normalized);
        if Ipv4Result <> gpIpv4Valid then
          Exit;
        AHost := Normalized;
      end
      else
        AHost := AsciiDomain;
      Result := True;
    end;
  except
    Result := False;
  end;
end;

function TryParseBasicUrl(const AInput: string; AHasBase: Boolean;
  const ABase: TGpUrlParts; out AParts: TGpUrlParts): Boolean;
var
  RawCPs, CPs: TArray<Cardinal>;
  CP: Cardinal;
  First, Last, LenCP, Ptr: Integer;
  State: TGpBasicUrlState;
  Failed: Boolean;
  C: Cardinal;
  Buffer: string;
  BufferCpCount: Integer;
  SchemeS, UsernameS, PasswordS, HostS, QueryS, FragmentS, OpaqueS: string;
  HasHost, PasswordSeen, AtSignSeen, InsideBrackets: Boolean;
  PortVal: Integer;
  PathList: TArray<string>;
  IsOpaque: Boolean;
  HasQuery, HasFragment: Boolean;
  BaseScheme, BaseUser, BasePass: string;
  BasePasswordSeen: Boolean;
  BasePathList: TArray<string>;
  Enc: string;
  P: Integer;
  PortBig: Boolean;
  PortNum: UInt64;

  function RemainingStartsWith(const Ch: Cardinal): Boolean;
  begin
    Result := (Ptr + 1 < LenCP) and (CPs[Ptr + 1] = Ch);
  end;

  function IsSpecialNow: Boolean;
  begin
    Result := IsSpecialSchemeName(SchemeS);
  end;

begin
  Result := False;
  AParts.Clear;
  RawCPs := TGpUnicode.CodePoints(AInput);
  CPs := nil;
  for CP in RawCPs do
    if (CP <> 9) and (CP <> 10) and (CP <> 13) then
    begin
      SetLength(CPs, Length(CPs) + 1);
      CPs[High(CPs)] := CP;
    end;
  First := 0;
  Last := High(CPs);
  while (First <= Last) and (CPs[First] <= 32) do
    Inc(First);
  while (Last >= First) and (CPs[Last] <= 32) do
    Dec(Last);
  if Last >= First then
  begin
    SetLength(RawCPs, Last - First + 1);
    Move(CPs[First], RawCPs[0], (Last - First + 1) * SizeOf(Cardinal));
    CPs := RawCPs;
  end
  else
    CPs := nil;
  LenCP := Length(CPs);

  BaseScheme := '';
  BaseUser := '';
  BasePass := '';
  BasePasswordSeen := False;
  BasePathList := nil;
  if AHasBase then
  begin
    BaseScheme := LowerAsciiText(ABase.Scheme);
    P := Pos(':', ABase.UserInfo);
    if P > 0 then
    begin
      BaseUser := Copy(ABase.UserInfo, 1, P - 1);
      BasePass := Copy(ABase.UserInfo, P + 1, MaxInt);
      BasePasswordSeen := True;
    end
    else
      BaseUser := ABase.UserInfo;
    if not ABase.CannotBeABase then
      BasePathList := PathListFromPathString(ABase.Path);
  end;

  Ptr := 0;
  State := bpasSchemeStart;
  Failed := False;
  Buffer := '';
  BufferCpCount := 0;
  SchemeS := '';
  UsernameS := '';
  PasswordS := '';
  HostS := '';
  QueryS := '';
  FragmentS := '';
  OpaqueS := '';
  HasHost := False;
  PasswordSeen := False;
  AtSignSeen := False;
  InsideBrackets := False;
  PortVal := -1;
  PathList := nil;
  IsOpaque := False;
  HasQuery := False;
  HasFragment := False;

  while not Failed do
  begin
    C := gpUrlEofCodePoint;
    if (Ptr >= 0) and (Ptr < LenCP) then
      C := CPs[Ptr];
    case State of
      bpasSchemeStart:
        begin
          if IsAsciiAlphaCP(C) then
          begin
            Buffer := Buffer + Char(C);
            Inc(BufferCpCount);
            if (C >= Ord('A')) and (C <= Ord('Z')) then
              Buffer[Length(Buffer)] := Char(C + 32);
            State := bpasScheme;
          end
          else
          begin
            State := bpasNoScheme;
            Dec(Ptr);
          end;
        end;
      bpasScheme:
        begin
          if IsAsciiAlnumCP(C) or (C = Ord('+')) or (C = Ord('-')) or (C = Ord('.')) then
          begin
            Buffer := Buffer + TGpUnicode.CodePointToString(C);
            Inc(BufferCpCount);
            if (C >= Ord('A')) and (C <= Ord('Z')) then
              Buffer[Length(Buffer)] := Char(C + 32);
          end
          else if C = Ord(':') then
          begin
            SchemeS := Buffer;
            Buffer := '';
            BufferCpCount := 0;
            if SchemeS = 'file' then
              State := bpasFile
            else if IsSpecialSchemeName(SchemeS) and AHasBase and
              (BaseScheme = SchemeS) then
              State := bpasSpecialRelativeOrAuthority
            else if IsSpecialSchemeName(SchemeS) then
              State := bpasSpecialAuthoritySlashes
            else if RemainingStartsWith(Ord('/')) then
            begin
              State := bpasPathOrAuthority;
              Inc(Ptr);
            end
            else
            begin
              IsOpaque := True;
              OpaqueS := '';
              State := bpasOpaquePath;
            end;
          end
          else
          begin
            Buffer := '';
            BufferCpCount := 0;
            State := bpasNoScheme;
            Ptr := -1;
          end;
        end;
      bpasNoScheme:
        begin
          if (not AHasBase) or (ABase.CannotBeABase and (C <> Ord('#'))) then
            Failed := True
          else if ABase.CannotBeABase and (C = Ord('#')) then
          begin
            SchemeS := BaseScheme;
            IsOpaque := True;
            OpaqueS := ABase.Opaque;
            QueryS := ABase.Query;
            HasQuery := ABase.HasQuery;
            FragmentS := '';
            HasFragment := True;
            State := bpasFragment;
          end
          else if BaseScheme <> 'file' then
          begin
            State := bpasRelative;
            Dec(Ptr);
          end
          else
          begin
            State := bpasFile;
            Dec(Ptr);
          end;
        end;
      bpasSpecialRelativeOrAuthority:
        begin
          if (C = Ord('/')) and RemainingStartsWith(Ord('/')) then
          begin
            State := bpasSpecialAuthorityIgnoreSlashes;
            Inc(Ptr);
          end
          else
          begin
            State := bpasRelative;
            Dec(Ptr);
          end;
        end;
      bpasPathOrAuthority:
        begin
          if C = Ord('/') then
            State := bpasAuthority
          else
          begin
            State := bpasPath;
            Dec(Ptr);
          end;
        end;
      bpasRelative:
        begin
          SchemeS := BaseScheme;
          if C = Ord('/') then
            State := bpasRelativeSlash
          else if IsSpecialNow and (C = Ord('\')) then
            State := bpasRelativeSlash
          else
          begin
            UsernameS := BaseUser;
            PasswordS := BasePass;
            PasswordSeen := BasePasswordSeen;
            HostS := ABase.Host;
            HasHost := ABase.HasAuthority;
            if ABase.HasPort then
              PortVal := ABase.Port
            else
              PortVal := -1;
            PathList := ClonePathList(BasePathList);
            QueryS := ABase.Query;
            HasQuery := ABase.HasQuery;
            if C = Ord('?') then
            begin
              QueryS := '';
              HasQuery := True;
              State := bpasQuery;
            end
            else if C = Ord('#') then
            begin
              FragmentS := '';
              HasFragment := True;
              State := bpasFragment;
            end
            else if C <> gpUrlEofCodePoint then
            begin
              HasQuery := False;
              QueryS := '';
              ShortenPathList(PathList, SchemeS);
              State := bpasPath;
              Dec(Ptr);
            end;
          end;
        end;
      bpasRelativeSlash:
        begin
          if IsSpecialNow and ((C = Ord('/')) or (C = Ord('\'))) then
            State := bpasSpecialAuthorityIgnoreSlashes
          else if C = Ord('/') then
            State := bpasAuthority
          else
          begin
            UsernameS := BaseUser;
            PasswordS := BasePass;
            PasswordSeen := BasePasswordSeen;
            HostS := ABase.Host;
            HasHost := ABase.HasAuthority;
            if ABase.HasPort then
              PortVal := ABase.Port
            else
              PortVal := -1;
            State := bpasPath;
            Dec(Ptr);
          end;
        end;
      bpasSpecialAuthoritySlashes:
        begin
          if (C = Ord('/')) and RemainingStartsWith(Ord('/')) then
          begin
            State := bpasSpecialAuthorityIgnoreSlashes;
            Inc(Ptr);
          end
          else
          begin
            State := bpasSpecialAuthorityIgnoreSlashes;
            Dec(Ptr);
          end;
        end;
      bpasSpecialAuthorityIgnoreSlashes:
        begin
          if (C <> Ord('/')) and (C <> Ord('\')) then
          begin
            State := bpasAuthority;
            Dec(Ptr);
          end;
        end;
      bpasAuthority:
        begin
          if C = Ord('@') then
          begin
            if AtSignSeen then
              Buffer := '%40' + Buffer;
            AtSignSeen := True;
            for CP in TGpUnicode.CodePoints(Buffer) do
            begin
              if (CP = Ord(':')) and (not PasswordSeen) then
                PasswordSeen := True
              else
              begin
                Enc := PercentEncodeCodePoint(CP, gpUrlEncUserinfo);
                if PasswordSeen then
                  PasswordS := PasswordS + Enc
                else
                  UsernameS := UsernameS + Enc;
              end;
            end;
            Buffer := '';
            BufferCpCount := 0;
          end
          else if (C = gpUrlEofCodePoint) or (C = Ord('/')) or (C = Ord('?')) or
            (C = Ord('#')) or (IsSpecialNow and (C = Ord('\'))) then
          begin
            if AtSignSeen and (Buffer = '') then
              Failed := True
            else
            begin
              Dec(Ptr, BufferCpCount + 1);
              Buffer := '';
              BufferCpCount := 0;
              State := bpasHost;
            end;
          end
          else
          begin
            Buffer := Buffer + TGpUnicode.CodePointToString(C);
            Inc(BufferCpCount);
          end;
        end;
      bpasHost:
        begin
          if (C = Ord(':')) and (not InsideBrackets) then
          begin
            if Buffer = '' then
              Failed := True
            else if not ParseHostValue(Buffer, not IsSpecialSchemeName(SchemeS), HostS) then
              Failed := True
            else
            begin
              HasHost := True;
              Buffer := '';
              BufferCpCount := 0;
              State := bpasPort;
            end;
          end
          else if (C = gpUrlEofCodePoint) or (C = Ord('/')) or (C = Ord('?')) or
            (C = Ord('#')) or (IsSpecialNow and (C = Ord('\'))) then
          begin
            Dec(Ptr);
            if IsSpecialSchemeName(SchemeS) and (Buffer = '') then
              Failed := True
            else if not ParseHostValue(Buffer, not IsSpecialSchemeName(SchemeS), HostS) then
              Failed := True
            else
            begin
              HasHost := True;
              Buffer := '';
              BufferCpCount := 0;
              State := bpasPathStart;
            end;
          end
          else
          begin
            if C = Ord('[') then
              InsideBrackets := True;
            if C = Ord(']') then
              InsideBrackets := False;
            Buffer := Buffer + TGpUnicode.CodePointToString(C);
            Inc(BufferCpCount);
          end;
        end;
      bpasPort:
        begin
          if IsAsciiDigitCP(C) then
          begin
            Buffer := Buffer + Char(C);
            Inc(BufferCpCount);
          end
          else if (C = gpUrlEofCodePoint) or (C = Ord('/')) or (C = Ord('?')) or
            (C = Ord('#')) or (IsSpecialNow and (C = Ord('\'))) then
          begin
            if Buffer <> '' then
            begin
              PortNum := 0;
              PortBig := False;
              for CP in TGpUnicode.CodePoints(Buffer) do
              begin
                if not PortBig then
                begin
                  PortNum := (PortNum * 10) + UInt64(CP - Ord('0'));
                  if PortNum > 65535 then
                    PortBig := True;
                end;
              end;
              if PortBig then
                Failed := True
              else if Integer(PortNum) = TGpUrl.DefaultPort(SchemeS) then
                PortVal := -1
              else
                PortVal := Integer(PortNum);
              Buffer := '';
              BufferCpCount := 0;
            end;
            if not Failed then
            begin
              State := bpasPathStart;
              Dec(Ptr);
            end;
          end
          else
            Failed := True;
        end;
      bpasFile:
        begin
          SchemeS := 'file';
          HostS := '';
          HasHost := True;
          if (C = Ord('/')) or (C = Ord('\')) then
            State := bpasFileSlash
          else if AHasBase and (BaseScheme = 'file') then
          begin
            HostS := ABase.Host;
            HasHost := ABase.HasAuthority;
            PathList := ClonePathList(BasePathList);
            QueryS := ABase.Query;
            HasQuery := ABase.HasQuery;
            if C = Ord('?') then
            begin
              QueryS := '';
              HasQuery := True;
              State := bpasQuery;
            end
            else if C = Ord('#') then
            begin
              FragmentS := '';
              HasFragment := True;
              State := bpasFragment;
            end
            else if C <> gpUrlEofCodePoint then
            begin
              HasQuery := False;
              QueryS := '';
              if StartsWithWindowsDriveLetter(CPs, Ptr) then
                PathList := nil
              else
                ShortenPathList(PathList, SchemeS);
              State := bpasPath;
              Dec(Ptr);
            end;
          end
          else
          begin
            State := bpasPath;
            Dec(Ptr);
          end;
        end;
      bpasFileSlash:
        begin
          if (C = Ord('/')) or (C = Ord('\')) then
            State := bpasFileHost
          else
          begin
            if AHasBase and (BaseScheme = 'file') then
            begin
              HostS := ABase.Host;
              HasHost := ABase.HasAuthority;
              if (not StartsWithWindowsDriveLetter(CPs, Ptr)) and
                (Length(BasePathList) > 0) and
                IsNormalizedDriveSegment(BasePathList[0]) then
                AppendPathSegment(PathList, BasePathList[0]);
            end;
            State := bpasPath;
            Dec(Ptr);
          end;
        end;
      bpasFileHost:
        begin
          if (C = gpUrlEofCodePoint) or (C = Ord('/')) or (C = Ord('\')) or
            (C = Ord('?')) or (C = Ord('#')) then
          begin
            Dec(Ptr);
            if IsWindowsDriveString(Buffer) then
              State := bpasPath
            else if Buffer = '' then
            begin
              HostS := '';
              HasHost := True;
              Buffer := '';
              BufferCpCount := 0;
              State := bpasPathStart;
            end
            else if not ParseHostValue(Buffer, False, HostS) then
              Failed := True
            else
            begin
              if HostS = 'localhost' then
                HostS := '';
              HasHost := True;
              Buffer := '';
              BufferCpCount := 0;
              State := bpasPathStart;
            end;
          end
          else
          begin
            Buffer := Buffer + TGpUnicode.CodePointToString(C);
            Inc(BufferCpCount);
          end;
        end;
      bpasPathStart:
        begin
          if IsSpecialSchemeName(SchemeS) then
          begin
            State := bpasPath;
            if (C <> Ord('/')) and (C <> Ord('\')) then
              Dec(Ptr);
          end
          else if C = Ord('?') then
          begin
            QueryS := '';
            HasQuery := True;
            State := bpasQuery;
          end
          else if C = Ord('#') then
          begin
            FragmentS := '';
            HasFragment := True;
            State := bpasFragment;
          end
          else if C <> gpUrlEofCodePoint then
          begin
            State := bpasPath;
            if C <> Ord('/') then
              Dec(Ptr);
          end;
        end;
      bpasPath:
        begin
          if (C = gpUrlEofCodePoint) or (C = Ord('/')) or
            (IsSpecialSchemeName(SchemeS) and (C = Ord('\'))) or
            (C = Ord('?')) or (C = Ord('#')) then
          begin
            if IsDoubleDotSegment(Buffer) then
            begin
              ShortenPathList(PathList, SchemeS);
              if not ((C = Ord('/')) or
                (IsSpecialSchemeName(SchemeS) and (C = Ord('\')))) then
                AppendPathSegment(PathList, '');
            end
            else if IsSingleDotSegment(Buffer) then
            begin
              if not ((C = Ord('/')) or
                (IsSpecialSchemeName(SchemeS) and (C = Ord('\')))) then
                AppendPathSegment(PathList, '');
            end
            else
            begin
              if (SchemeS = 'file') and (Length(PathList) = 0) and
                IsWindowsDriveString(Buffer) then
                NormalizeDriveString(Buffer);
              AppendPathSegment(PathList, Buffer);
            end;
            Buffer := '';
            BufferCpCount := 0;
            if C = Ord('?') then
            begin
              QueryS := '';
              HasQuery := True;
              State := bpasQuery;
            end;
            if C = Ord('#') then
            begin
              FragmentS := '';
              HasFragment := True;
              State := bpasFragment;
            end;
          end
          else
          begin
            Buffer := Buffer + PercentEncodeCodePoint(C, gpUrlEncPath);
            Inc(BufferCpCount);
          end;
        end;
      bpasOpaquePath:
        begin
          if C = Ord('?') then
          begin
            QueryS := '';
            HasQuery := True;
            State := bpasQuery;
          end
          else if C = Ord('#') then
          begin
            FragmentS := '';
            HasFragment := True;
            State := bpasFragment;
          end
          else if C = 32 then
          begin
            if RemainingStartsWith(Ord('?')) or RemainingStartsWith(Ord('#')) then
              OpaqueS := OpaqueS + '%20'
            else
              OpaqueS := OpaqueS + ' ';
          end
          else if C <> gpUrlEofCodePoint then
            OpaqueS := OpaqueS + PercentEncodeCodePoint(C, gpUrlEncC0);
        end;
      bpasQuery:
        begin
          if (C = Ord('#')) or (C = gpUrlEofCodePoint) then
          begin
            if IsSpecialSchemeName(SchemeS) then
              QueryS := QueryS + PercentEncodeText(Buffer, gpUrlEncSpecialQuery)
            else
              QueryS := QueryS + PercentEncodeText(Buffer, gpUrlEncQuery);
            Buffer := '';
            BufferCpCount := 0;
            if C = Ord('#') then
            begin
              FragmentS := '';
              HasFragment := True;
              State := bpasFragment;
            end;
          end
          else if C <> gpUrlEofCodePoint then
          begin
            Buffer := Buffer + TGpUnicode.CodePointToString(C);
            Inc(BufferCpCount);
          end;
        end;
      bpasFragment:
        begin
          if C <> gpUrlEofCodePoint then
            FragmentS := FragmentS + PercentEncodeCodePoint(C, gpUrlEncFragment);
        end;
    end;
    if Failed then
      Break;
    if Ptr >= LenCP then
      Break;
    Inc(Ptr);
  end;
  if Failed then
    Exit;
  if SchemeS = '' then
    Exit;
  AParts.Clear;
  AParts.Scheme := SchemeS;
  if PasswordSeen then
    AParts.UserInfo := UsernameS + ':' + PasswordS
  else
    AParts.UserInfo := UsernameS;
  AParts.Host := HostS;
  AParts.HasAuthority := HasHost;
  AParts.Port := PortVal;
  AParts.HasPort := PortVal >= 0;
  if IsOpaque then
  begin
    AParts.CannotBeABase := True;
    AParts.Opaque := OpaqueS;
    AParts.Path := '';
  end
  else
  begin
    AParts.CannotBeABase := False;
    AParts.Opaque := '';
    AParts.Path := PathStringFromList(PathList);
  end;
  AParts.Query := QueryS;
  AParts.HasQuery := HasQuery;
  AParts.Fragment := FragmentS;
  AParts.HasFragment := HasFragment;
  AParts.IsValid := True;
  Result := True;
end;

class function TGpUrl.TryParseReference(const AInput: string;
  out AReference: TGpUrlParts): Boolean;
begin
  Result := TryParseBasicUrl(AInput, False, Default(TGpUrlParts), AReference);
end;

class function TGpUrl.TryParse(const AInput: string; out AUrl: TGpUrl): Boolean;
var
  R: TGpUrlParts;
begin
  AUrl.Clear;
  Result := False;
  if TryParseBasicUrl(AInput, False, Default(TGpUrlParts), R) then
  begin
    AUrl.FParts := R;
    Result := True;
  end;
end;

class function TGpUrl.TryParseAbsolute(const AInput: string;
  out AUrl: TGpUrl): Boolean;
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
  List, OutList: TArray<string>;
  Seg: string;
  Leading, TrailingSlash: Boolean;
begin
  Result := '';
  if APath = '' then
    Exit;
  Leading := APath[1] = '/';
  List := PathListFromPathString(APath);
  OutList := nil;
  for Seg in List do
  begin
    if IsSingleDotSegment(Seg) then
      Continue;
    if IsDoubleDotSegment(Seg) then
    begin
      if Length(OutList) > 0 then
        SetLength(OutList, Length(OutList) - 1);
    end
    else
      AppendPathSegment(OutList, Seg);
  end;
  TrailingSlash := False;
  if Length(List) > 0 then
    TrailingSlash := IsSingleDotSegment(List[High(List)]) or
      IsDoubleDotSegment(List[High(List)]) or APath.EndsWith('/');
  Result := PathStringFromList(OutList);
  if not Leading then
  begin
    if Result.StartsWith('/') then
      Result := Copy(Result, 2, MaxInt);
  end;
  if TrailingSlash and ((Result <> '') or Leading) and
    (not Result.EndsWith('/')) then
    Result := Result + '/';
  if Leading and (Result = '') then
    Result := '/';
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

class function TGpUrl.TryResolve(const ABase: TGpUrl;
  const AReference: string; out AResolved: TGpUrl): Boolean;
var
  R: TGpUrlParts;
begin
  AResolved.Clear;
  Result := False;
  if ABase.Scheme = '' then
    Exit;
  if TryParseBasicUrl(AReference, True, ABase.FParts, R) then
  begin
    AResolved.FParts := R;
    Result := True;
  end;
end;

class function TGpUrl.TryResolve(const ABase, AReference: TGpUrl;
  out AResolved: TGpUrl): Boolean;
var
  Ref: TGpUrlParts;
  Merged: string;
  P: Integer;
begin
  AResolved.Clear;
  Result := False;
  Ref := AReference.FParts;
  if Ref.Scheme <> '' then
  begin
    if TryParse(AReference.Serialize, AResolved) then
      Result := True
    else
    begin
      AResolved := AReference;
      Result := True;
    end;
    Exit;
  end;
  if ABase.Scheme = '' then
    Exit;
  AResolved.FParts := ABase.FParts;
  AResolved.FParts.HasFragment := Ref.HasFragment;
  AResolved.FParts.Fragment := Ref.Fragment;
  AResolved.FParts.CannotBeABase := ABase.FParts.CannotBeABase;
  AResolved.FParts.Opaque := ABase.FParts.Opaque;
  if Ref.HasAuthority then
  begin
    AResolved.FParts.UserInfo := Ref.UserInfo;
    AResolved.FParts.Host := Ref.Host;
    AResolved.FParts.Port := Ref.Port;
    AResolved.FParts.HasPort := Ref.HasPort;
    AResolved.FParts.HasAuthority := True;
    AResolved.FParts.CannotBeABase := False;
    AResolved.FParts.Opaque := '';
    AResolved.FParts.Path := RemoveDotSegments(Ref.Path);
    AResolved.FParts.HasQuery := Ref.HasQuery;
    AResolved.FParts.Query := Ref.Query;
    Result := True;
    Exit;
  end;
  if ABase.CannotBeABase then
  begin
    if Ref.HasQuery then
    begin
      AResolved.FParts.HasQuery := True;
      AResolved.FParts.Query := Ref.Query;
    end;
    Result := True;
    Exit;
  end;
  if Ref.Path = '' then
  begin
    if Ref.HasQuery then
    begin
      AResolved.FParts.HasQuery := True;
      AResolved.FParts.Query := Ref.Query;
    end;
    Result := True;
    Exit;
  end;
  if Ref.Path.StartsWith('/') then
    Merged := Ref.Path
  else
  begin
    P := LastDelimiter('/', ABase.Path);
    if P > 0 then
      Merged := Copy(ABase.Path, 1, P) + Ref.Path
    else
      Merged := '/' + Ref.Path;
  end;
  AResolved.FParts.Path := RemoveDotSegments(Merged);
  AResolved.FParts.HasQuery := Ref.HasQuery;
  AResolved.FParts.Query := Ref.Query;
  Result := True;
end;

function TGpUrl.GetOrigin: TGpUrlOrigin;
var
  K: TGpUrlSchemeKind;
  Inner: TGpUrl;
begin
  Result := TGpUrlOrigin.OpaqueOrigin;
  K := SchemeKindFor(FParts.Scheme);
  if K = gpUrlSchemeBlob then
  begin
    if FParts.CannotBeABase and TryParse(FParts.Opaque, Inner) and
      (Inner.SchemeKind in [gpUrlSchemeHttp, gpUrlSchemeHttps, gpUrlSchemeFile]) then
      Result := Inner.Origin;
    Exit;
  end;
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
var
  U, Pwd: string;
begin
  Result := '';
  if not FParts.HasAuthority then
    Exit;
  U := GetUser;
  Pwd := GetPassword;
  if (U <> '') or (Pwd <> '') then
  begin
    Result := U;
    if Pwd <> '' then
      Result := Result + ':' + Pwd;
    Result := Result + '@';
  end;
  Result := Result + FParts.Host;
  if FParts.HasPort and (FParts.Port >= 0) and
    (FParts.Port <> DefaultPort(FParts.Scheme)) then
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
  if not FParts.CannotBeABase then
    FParts.Path := RemoveDotSegments(FParts.Path);
  if IsSpecialSchemeName(FParts.Scheme) then
    FParts.Host := LowerCase(FParts.Host);
end;

function TGpUrl.Serialize: string;
var
  U, Pwd: string;
  Segs: TArray<string>;
begin
  Result := FParts.Scheme + ':';
  if FParts.HasAuthority then
  begin
    Result := Result + '//';
    U := GetUser;
    Pwd := GetPassword;
    if (U <> '') or (Pwd <> '') then
    begin
      Result := Result + U;
      if Pwd <> '' then
        Result := Result + ':' + Pwd;
      Result := Result + '@';
    end;
    Result := Result + FParts.Host;
    if FParts.HasPort and (FParts.Port >= 0) and
      (FParts.Port <> DefaultPort(FParts.Scheme)) then
      Result := Result + ':' + IntToStr(FParts.Port);
  end
  else if not FParts.CannotBeABase then
  begin
    Segs := PathListFromPathString(FParts.Path);
    if (Length(Segs) > 1) and (Segs[0] = '') then
      Result := Result + '/.';
  end;
  if FParts.CannotBeABase then
    Result := Result + FParts.Opaque
  else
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

