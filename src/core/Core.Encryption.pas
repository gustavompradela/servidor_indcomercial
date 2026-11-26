unit Core.Encryption;

interface

uses
  System.SysUtils;

const
  C_ENCRYPT_KEY = 2;
  cCharset: string = '.,/?;''"~ABCDEFGHIJKLMNOP-=_+][{}QRSTUVWXYZ0987654321abcdefghij`!@#$%^&*()klmnopqrstuvwxyz';
  cCharsetWithSpace: string = '.,/?;''"~ABCDEFGHIJKLMNOP-=_+][{}QRSTUVWXYZ�0987654321abcdefghij`!@#$%^&*()klmnopqrstuvwxyz';

function BasicEncrypt(aTexto: string; aKey: integer; const aCharSet: string = ''): string;
function TrocaCaracter(const vTexto, vOld, vNew: string): string;

implementation

function TrocaCaracter(const vTexto, vOld, vNew: string): string;
var
  i, vPosAtual, vPosAnterior: Integer;
begin
  Result := '';
  if Length(vOld) = 1 then
  begin
    for i := 1 to Length(vTexto) do
      if vTexto[i] <> vOld then
        Result := Result + vTexto[i]
      else
        Result := Result + vNew;
  end
  else
  begin
    Result := vTexto;
    vPosAnterior := -1;
    vPosAtual := Pos(LowerCase(vOld), LowerCase(Result));
    while (vPosAtual > 0) and (vPosAnterior <> vPosAtual) do
    begin
      Result := Copy(Result, 1, vPosAtual - 1) + vNew + Copy(Result, vPosAtual + Length(vOld), Length(Result));
      vPosAnterior := vPosAtual;
      vPosAtual := Pos(LowerCase(vOld), LowerCase(Result));
    end;
  end;
end;

function BasicEncrypt(aTexto: string; aKey: integer; const aCharSet: string = ''): string;
var
  vLoop, vEncPos: Integer;
  vCharSet: string;
begin
  Result := '';
  if aCharSet = '' then
    vCharset := cCharset
  else
  begin
    if aCharset = cCharsetWithSpace then
      aTexto := TrocaCaracter(aTexto, ' ', '�');
    vCharset := aCharset;
  end;
  for vLoop := 1 to Length(aTexto) do
  begin
    vEncPos := Pos(aTexto[vLoop], vCharset);
    if vEncPos = 0 then
    begin
      Result := '';
      raise Exception.Create('A informacao contem caracter(es) invalido(s) ' + aTexto[vLoop]);
    end;
    vEncPos := vEncPos + aKey;
    if vEncPos > Length(vCharset) then
      vEncPos := vEncPos - Length(vCharset);
    if vEncPos <= 0 then
      vEncPos := vEncPos + Length(vCharset);
    Result := Result + vCharset[vEncPos];
  end;
end;

end.
