unit Api.CodeGenerator;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, FireDAC.Stan.Error, FireDAC.Stan.Param;

type
  TApiCodeGenerator = class
  public
    class function NextCode(AConnection: TFDConnection; const ATableName, AKeyField: string): Integer; static;
    class function NextCodeForCountry(AConnection: TFDConnection; const ATableName, AKeyField, ACountry: string): Integer; static;
    class function NextCodeForCompanyBranch(AConnection: TFDConnection; const ATableName, AKeyField: string;
      ACompany, ABranch, AEntryCode: Integer): Integer; static;
    class function IsUniqueKeyViolation(E: EFDDBEngineException): Boolean; static;
  end;

implementation

procedure ValidateTarget(const ATableName, AKeyField: string; AScopedByCountry: Boolean);
begin
  if AScopedByCountry then
  begin
    if (SameText(ATableName, 'BAIRRO') and SameText(AKeyField, 'COD_BAIRRO')) or
       (SameText(ATableName, 'MUNICIPIO') and SameText(AKeyField, 'COD_MUNICIPIO')) then
      Exit;
  end
  else if (SameText(ATableName, 'ALMOXARIFADO') and SameText(AKeyField, 'COD_ALMOXARIFADO')) or
          (SameText(ATableName, 'MARCA') and SameText(AKeyField, 'COD_MARCA')) or
           (SameText(ATableName, 'COLABORADOR') and SameText(AKeyField, 'COD_COLABORADOR')) or
           (SameText(ATableName, 'ESTOQUE_ENTRADA') and SameText(AKeyField, 'COD_ESTOQUE_ENTRADA')) or
           (SameText(ATableName, 'ESTOQUE_ENTRADA_ITEM') and SameText(AKeyField, 'COD_ESTOQUE_ENTRADA_ITEM')) or
           (SameText(ATableName, 'ESTOQUE_SAIDA') and SameText(AKeyField, 'COD_ESTOQUE_SAIDA')) then
    Exit;
  raise EArgumentException.Create('Unsupported code generator target');
end;

class function TApiCodeGenerator.NextCodeForCompanyBranch(AConnection: TFDConnection; const ATableName,
  AKeyField: string; ACompany, ABranch, AEntryCode: Integer): Integer;
var
  Q: TFDQuery;
begin
  ValidateTarget(ATableName, AKeyField, False);
  if not ((SameText(ATableName, 'ESTOQUE_ENTRADA') and SameText(AKeyField, 'COD_ESTOQUE_ENTRADA')) or
          (SameText(ATableName, 'ESTOQUE_ENTRADA_ITEM') and SameText(AKeyField, 'COD_ESTOQUE_ENTRADA_ITEM')) or
          (SameText(ATableName, 'ESTOQUE_SAIDA') and SameText(AKeyField, 'COD_ESTOQUE_SAIDA'))) then
    raise EArgumentException.Create('Unsupported company and branch code generator target');
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := AConnection;
    Q.SQL.Text := 'SELECT COALESCE(MAX(' + AKeyField + '), 0) + 1 AS PROXIMO_CODIGO FROM ' + ATableName +
      ' WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL';
    if SameText(ATableName, 'ESTOQUE_ENTRADA_ITEM') then
      Q.SQL.Text := Q.SQL.Text + ' AND COD_ESTOQUE_ENTRADA=:COD_ESTOQUE_ENTRADA';
    Q.ParamByName('COD_EMPRESA').AsInteger := ACompany;
    Q.ParamByName('COD_FILIAL').AsInteger := ABranch;
    if SameText(ATableName, 'ESTOQUE_ENTRADA_ITEM') then
      Q.ParamByName('COD_ESTOQUE_ENTRADA').AsInteger := AEntryCode;
    Q.Open;
    Result := Q.FieldByName('PROXIMO_CODIGO').AsInteger;
  finally
    Q.Free;
  end;
end;

class function TApiCodeGenerator.NextCode(AConnection: TFDConnection; const ATableName, AKeyField: string): Integer;
var
  Q: TFDQuery;
begin
  ValidateTarget(ATableName, AKeyField, False);
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := AConnection;
    Q.SQL.Text := 'SELECT COALESCE(MAX(' + AKeyField + '), 0) + 1 AS PROXIMO_CODIGO FROM ' + ATableName;
    Q.Open;
    Result := Q.FieldByName('PROXIMO_CODIGO').AsInteger;
  finally
    Q.Free;
  end;
end;

class function TApiCodeGenerator.NextCodeForCountry(AConnection: TFDConnection; const ATableName, AKeyField, ACountry: string): Integer;
var
  Q: TFDQuery;
begin
  ValidateTarget(ATableName, AKeyField, True);
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := AConnection;
    Q.SQL.Text := 'SELECT COALESCE(MAX(' + AKeyField + '), 0) + 1 AS PROXIMO_CODIGO FROM ' + ATableName + ' WHERE COD_PAIS=:COD_PAIS';
    Q.ParamByName('COD_PAIS').AsString := ACountry;
    Q.Open;
    Result := Q.FieldByName('PROXIMO_CODIGO').AsInteger;
  finally
    Q.Free;
  end;
end;

class function TApiCodeGenerator.IsUniqueKeyViolation(E: EFDDBEngineException): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to E.ErrorCount - 1 do
    if E.Errors[I].Kind = ekUKViolated then
      Exit(True);
end;

end.
