unit Api.Colaboradores;

interface

uses
  Api.Config, Api.Database;

procedure RegisterColaboradorRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);

implementation

uses
  System.SysUtils, System.StrUtils, System.JSON, System.IOUtils, System.Diagnostics,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Error, FireDAC.Stan.Param, Horse, Horse.Commons,
  Api.CodeGenerator;

const
  C_COLABORADOR_FIELDS =
    'COD_PAIS,COD_ESTADO,COD_MUNICIPIO,COD_BAIRRO,COD_TIPO_ATIVIDADE,NATUREZA,NOME,FANTASIA,' +
    'CEP,CELULAR,FONE,FONE_1,COD_LOGRADOURO_TIPO,COD_LOGRADOURO,NUMERO,COMPLEMENTO,CGC,IES,' +
    'EMAIL,CONTATO,SITUACAO,CAIXA_POSTAL,EMAIL2,EMAIL_NFE,SITE';

type
  EColaboradorApiError = class(Exception)
  public
    Code: string;
    Status: Integer;
    constructor Create(AStatus: Integer; const ACode, AMessage: string);
  end;

var
  GConfig: TApiConfig;
  GDatabase: TApiDatabase;
  GLogLock: TObject;

constructor EColaboradorApiError.Create(AStatus: Integer; const ACode, AMessage: string);
begin
  inherited Create(AMessage);
  Status := AStatus;
  Code := ACode;
end;

function Names(const S: string): TArray<string>;
begin
  Result := S.Split([','], TStringSplitOptions.ExcludeEmpty);
end;

function ErrorJson(const Code, Message: string): TJSONObject;
var
  ErrorObject: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('success', TJSONFalse.Create);
  ErrorObject := TJSONObject.Create;
  ErrorObject.AddPair('code', Code);
  ErrorObject.AddPair('message', Message);
  Result.AddPair('error', ErrorObject);
end;

procedure SendError(Res: THorseResponse; Status: Integer; const Code, Message: string);
begin
  Res.ContentType('application/json').Status(Status).Send(ErrorJson(Code, Message));
end;

procedure SendJson(Res: THorseResponse; Status: Integer; AJson: TJSONValue);
begin
  Res.ContentType('application/json').Status(Status).Send(AJson);
end;

procedure LogError(const Message: string);
begin
  try
    ForceDirectories(GConfig.LogPath);
    TMonitor.Enter(GLogLock);
    try
      TFile.AppendAllText(TPath.Combine(GConfig.LogPath, 'api-errors.log'), Message + sLineBreak, TEncoding.UTF8);
    finally
      TMonitor.Exit(GLogLock);
    end;
  except
    { Logging must not break a request. }
  end;
end;

procedure LogCodeRetry(Code, Attempt: Integer);
var
  FileName: string;
begin
  try
    ForceDirectories(GConfig.LogPath);
    FileName := TPath.Combine(GConfig.LogPath, 'api-' + FormatDateTime('yyyymmdd', Date) + '.log');
    TMonitor.Enter(GLogLock);
    try
      TFile.AppendAllText(FileName,
        Format('%s level=warn event=duplicate_key_retry table=COLABORADOR key=COD_COLABORADOR code=%d attempt=%d/3'#13#10,
          [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now), Code, Attempt]), TEncoding.UTF8);
    finally
      TMonitor.Exit(GLogLock);
    end;
  except
    { Logging must not break a request. }
  end;
end;

function JsonObject(Req: THorseRequest): TJSONObject;
begin
  Result := Req.Body<TJSONObject>;
  if not Assigned(Result) then
    raise EColaboradorApiError.Create(400, 'INVALID_JSON', 'A JSON object body is required');
end;

function JsonValue(O: TJSONObject; const Name: string): TJSONValue;
begin
  Result := O.GetValue(Name);
end;

procedure BindJsonValue(Q: TFDQuery; const Name: string; Value: TJSONValue);
begin
  if (not Assigned(Value)) or (Value is TJSONNull) then
    Q.ParamByName(Name).Clear
  else
    Q.ParamByName(Name).AsString := Value.Value;
end;

function NativeFieldJson(F: TField): TJSONValue;
begin
  if F.IsNull then
    Exit(TJSONNull.Create);
  case F.DataType of
    ftSmallint, ftInteger, ftWord, ftAutoInc, ftLargeint, ftLongWord:
      Result := TJSONNumber.Create(F.AsLargeInt);
    ftFloat, ftCurrency, ftBCD, ftFMTBcd:
      Result := TJSONNumber.Create(FloatToStr(F.AsFloat, TFormatSettings.Invariant));
    ftBoolean:
      if F.AsBoolean then Result := TJSONTrue.Create else Result := TJSONFalse.Create;
  else
    Result := TJSONString.Create(F.AsString);
  end;
end;

function ColaboradorJson(Q: TFDQuery): TJSONObject;
var
  I: Integer;
  Types: TJSONObject;
begin
  Result := TJSONObject.Create;
  for I := 0 to Q.FieldCount - 1 do
    if not Q.Fields[I].FieldName.StartsWith('TEM_') then
      Result.AddPair(Q.Fields[I].FieldName, NativeFieldJson(Q.Fields[I]));

  Types := TJSONObject.Create;
  if Q.FieldByName('TEM_CLIENTE').AsInteger <> 0 then Types.AddPair('CLIENTE', TJSONTrue.Create) else Types.AddPair('CLIENTE', TJSONFalse.Create);
  if Q.FieldByName('TEM_FORNECEDOR').AsInteger <> 0 then Types.AddPair('FORNECEDOR', TJSONTrue.Create) else Types.AddPair('FORNECEDOR', TJSONFalse.Create);
  if Q.FieldByName('TEM_REPRESENTANTE').AsInteger <> 0 then Types.AddPair('REPRESENTANTE', TJSONTrue.Create) else Types.AddPair('REPRESENTANTE', TJSONFalse.Create);
  if Q.FieldByName('TEM_FUNCIONARIO').AsInteger <> 0 then Types.AddPair('FUNCIONARIO', TJSONTrue.Create) else Types.AddPair('FUNCIONARIO', TJSONFalse.Create);
  Result.AddPair('TIPOS', Types);
end;

function BaseSelect: string;
begin
  Result :=
    'SELECT C.COD_COLABORADOR,C.' + C_COLABORADOR_FIELDS.Replace(',', ',C.') + ',' +
    ' P.NOME AS PAIS, UF.NOME AS ESTADO, M.NOME AS MUNICIPIO, B.NOME AS BAIRRO,' +
    ' LT.NOME AS LOGRADOURO_TIPO, L.NOME AS LOGRADOURO,' +
    ' CASE WHEN EXISTS(SELECT 1 FROM CLIENTE CL WHERE CL.COD_CLIENTE=C.COD_COLABORADOR) THEN 1 ELSE 0 END AS TEM_CLIENTE,' +
    ' CASE WHEN EXISTS(SELECT 1 FROM FORNECEDOR F WHERE F.COD_FORNECEDOR=C.COD_COLABORADOR) THEN 1 ELSE 0 END AS TEM_FORNECEDOR,' +
    ' CASE WHEN EXISTS(SELECT 1 FROM REPRESENTANTE R WHERE R.COD_REPRESENTANTE=C.COD_COLABORADOR) THEN 1 ELSE 0 END AS TEM_REPRESENTANTE,' +
    ' CASE WHEN EXISTS(SELECT 1 FROM FUNCIONARIO FU WHERE FU.COD_FUNCIONARIO=C.COD_COLABORADOR) THEN 1 ELSE 0 END AS TEM_FUNCIONARIO ' +
    'FROM COLABORADOR C ' +
    'LEFT JOIN PAIS P ON P.COD_PAIS=C.COD_PAIS ' +
    'LEFT JOIN ESTADO UF ON UF.COD_PAIS=C.COD_PAIS AND UF.COD_ESTADO=C.COD_ESTADO ' +
    'LEFT JOIN MUNICIPIO M ON M.COD_PAIS=C.COD_PAIS AND M.COD_MUNICIPIO=C.COD_MUNICIPIO ' +
    'LEFT JOIN BAIRRO B ON B.COD_PAIS=C.COD_PAIS AND B.COD_BAIRRO=C.COD_BAIRRO ' +
    'LEFT JOIN LOGRADOURO_TIPO LT ON LT.COD_PAIS=C.COD_PAIS AND LT.COD_LOGRADOURO_TIPO=C.COD_LOGRADOURO_TIPO ' +
    'LEFT JOIN LOGRADOURO L ON L.COD_PAIS=C.COD_PAIS AND L.COD_LOGRADOURO=C.COD_LOGRADOURO';
end;

function QueryValue(Req: THorseRequest; const Name: string): string;
begin
  Result := '';
  Req.Query.Dictionary.TryGetValue(Name, Result);
end;

function ListWhere(Req: THorseRequest): string;
var
  Value: string;
begin
  Result := '';
  Value := QueryValue(Req, 'nome');
  if Value <> '' then
    Result := 'UPPER(C.NOME) LIKE :F_NOME';
  Value := QueryValue(Req, 'cpfCnpj');
  if Value <> '' then
    Result := Result + IfThen(Result <> '', ' AND ', '') + 'C.CGC=:F_CGC';
  Value := QueryValue(Req, 'codigo');
  if Value <> '' then
    Result := Result + IfThen(Result <> '', ' AND ', '') + 'C.COD_COLABORADOR=:F_CODIGO';
  Value := QueryValue(Req, 'ativo');
  if Value <> '' then
    Result := Result + IfThen(Result <> '', ' AND ', '') + 'C.SITUACAO=:F_SITUACAO';
end;

procedure BindListFilters(Req: THorseRequest; Q: TFDQuery);
var
  Value: string;
begin
  Value := QueryValue(Req, 'nome');
  if Value <> '' then Q.ParamByName('F_NOME').AsString := '%' + UpperCase(Value) + '%';
  Value := QueryValue(Req, 'cpfCnpj');
  if Value <> '' then Q.ParamByName('F_CGC').AsString := Value;
  Value := QueryValue(Req, 'codigo');
  if Value <> '' then Q.ParamByName('F_CODIGO').AsString := Value;
  Value := QueryValue(Req, 'ativo');
  if Value <> '' then Q.ParamByName('F_SITUACAO').AsString := Value;
end;

function CodeExists(C: TFDConnection; Code: Integer): Boolean;
var
  Q: TFDQuery;
begin
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := C;
    Q.SQL.Text := 'SELECT 1 FROM COLABORADOR WHERE COD_COLABORADOR=:COD_COLABORADOR';
    Q.ParamByName('COD_COLABORADOR').AsInteger := Code;
    Q.Open;
    Result := not Q.IsEmpty;
  finally
    Q.Free;
    if C.InTransaction then C.Commit;
  end;
end;

procedure ValidateForInsert(O: TJSONObject);
var
  Value: TJSONValue;
begin
  Value := JsonValue(O, 'NOME');
  if (not Assigned(Value)) or (Value is TJSONNull) or Value.Value.Trim.IsEmpty then
    raise EColaboradorApiError.Create(400, 'VALIDATION_ERROR', 'NOME is required');
end;

procedure BuildInsert(Q: TFDQuery; O: TJSONObject; Code: Integer);
var
  FieldName: string;
  Fields: string;
  Values: string;
  Value: TJSONValue;
begin
  Fields := 'COD_COLABORADOR';
  Values := ':COD_COLABORADOR';
  for FieldName in Names(C_COLABORADOR_FIELDS) do
  begin
    Value := JsonValue(O, FieldName);
    if Assigned(Value) then
    begin
      Fields := Fields + ',' + FieldName;
      Values := Values + ',:' + FieldName;
    end;
  end;
  Q.SQL.Text := 'INSERT INTO COLABORADOR (' + Fields + ') VALUES (' + Values + ')';
  Q.ParamByName('COD_COLABORADOR').AsInteger := Code;
  for FieldName in Names(C_COLABORADOR_FIELDS) do
  begin
    Value := JsonValue(O, FieldName);
    if Assigned(Value) then
      BindJsonValue(Q, FieldName, Value);
  end;
end;

function BuildUpdate(Q: TFDQuery; O: TJSONObject): Boolean;
var
  FieldName: string;
  Value: TJSONValue;
  SetClause: string;
begin
  if Assigned(JsonValue(O, 'COD_COLABORADOR')) then
    raise EColaboradorApiError.Create(400, 'VALIDATION_ERROR', 'Primary-key fields cannot be changed');
  SetClause := '';
  for FieldName in Names(C_COLABORADOR_FIELDS) do
  begin
    Value := JsonValue(O, FieldName);
    if Assigned(Value) then
    begin
      if SetClause <> '' then SetClause := SetClause + ',';
      SetClause := SetClause + FieldName + '=:' + FieldName;
    end;
  end;
  if SetClause = '' then
    raise EColaboradorApiError.Create(400, 'VALIDATION_ERROR', 'At least one mutable field is required');
  Q.SQL.Text := 'UPDATE COLABORADOR SET ' + SetClause + ' WHERE COD_COLABORADOR=:COD_COLABORADOR';
  for FieldName in Names(C_COLABORADOR_FIELDS) do
  begin
    Value := JsonValue(O, FieldName);
    if Assigned(Value) then
      BindJsonValue(Q, FieldName, Value);
  end;
  Result := True;
end;

procedure SelectById(Q: TFDQuery; Code: Integer);
begin
  Q.Close;
  Q.SQL.Text := BaseSelect + ' WHERE C.COD_COLABORADOR=:COD_COLABORADOR';
  Q.ParamByName('COD_COLABORADOR').AsInteger := Code;
  Q.Open;
end;

procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  Q, CountQ: TFDQuery;
  Where: string;
  Page, PageSize, Total: Integer;
  Data: TJSONArray;
  Pagination: TJSONObject;
  Response: TJSONObject;
begin
  C := GDatabase.NewConnection;
  Q := TFDQuery.Create(nil);
  CountQ := TFDQuery.Create(nil);
  try
    try
      C.Connected := True;
      Q.Connection := C;
      CountQ.Connection := C;
      Page := StrToIntDef(QueryValue(Req, 'page'), 1);
      PageSize := StrToIntDef(QueryValue(Req, 'pageSize'), 50);
      if Page < 1 then Page := 1;
      if PageSize < 1 then PageSize := 1;
      if PageSize > 500 then PageSize := 500;
      Where := ListWhere(Req);
      CountQ.SQL.Text := 'SELECT COUNT(*) FROM COLABORADOR C' + IfThen(Where <> '', ' WHERE ' + Where, '');
      BindListFilters(Req, CountQ);
      CountQ.Open;
      Total := CountQ.Fields[0].AsInteger;
      Q.SQL.Text := BaseSelect + IfThen(Where <> '', ' WHERE ' + Where, '') +
        ' ORDER BY C.COD_COLABORADOR ROWS ' + (((Page - 1) * PageSize) + 1).ToString + ' TO ' + (Page * PageSize).ToString;
      BindListFilters(Req, Q);
      Q.Open;
      Data := TJSONArray.Create;
      while not Q.Eof do
      begin
        Data.AddElement(ColaboradorJson(Q));
        Q.Next;
      end;
      Pagination := TJSONObject.Create;
      Pagination.AddPair('page', TJSONNumber.Create(Page));
      Pagination.AddPair('pageSize', TJSONNumber.Create(PageSize));
      Pagination.AddPair('total', TJSONNumber.Create(Total));
      Response := TJSONObject.Create;
      Response.AddPair('success', TJSONTrue.Create);
      Response.AddPair('data', Data);
      Response.AddPair('pagination', Pagination);
      SendJson(Res, 200, Response);
    except
      on E: EColaboradorApiError do SendError(Res, E.Status, E.Code, E.Message);
      on E: Exception do
      begin
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    CountQ.Free;
    Q.Free;
    C.Free;
  end;
end;

procedure Obter(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  Q: TFDQuery;
  Code: Integer;
begin
  Code := StrToIntDef(Req.Params.Items['id'], 0);
  if Code <= 0 then
  begin
    SendError(Res, 400, 'INVALID_KEY', 'A route key is invalid');
    Exit;
  end;
  C := GDatabase.NewConnection;
  Q := TFDQuery.Create(nil);
  try
    try
      C.Connected := True;
      Q.Connection := C;
      SelectById(Q, Code);
      if Q.IsEmpty then
        raise EColaboradorApiError.Create(404, 'NOT_FOUND', 'Colaborador not found');
      SendJson(Res, 200, ColaboradorJson(Q));
    except
      on E: EColaboradorApiError do SendError(Res, E.Status, E.Code, E.Message);
      on E: Exception do
      begin
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    Q.Free;
    C.Free;
  end;
end;

procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  Q: TFDQuery;
  O: TJSONObject;
  Code, Attempt: Integer;
begin
  C := GDatabase.NewConnection;
  Q := TFDQuery.Create(nil);
  Code := 0;
  try
    try
      C.Connected := True;
      Q.Connection := C;
      O := JsonObject(Req);
      ValidateForInsert(O);
      for Attempt := 1 to 3 do
      begin
        C.StartTransaction;
        try
          Code := TApiCodeGenerator.NextCode(C, 'COLABORADOR', 'COD_COLABORADOR');
          BuildInsert(Q, O, Code);
          Q.ExecSQL;
          C.Commit;
          SelectById(Q, Code);
          SendJson(Res, 201, ColaboradorJson(Q));
          Exit;
        except
          on E: EFDDBEngineException do
          begin
            if C.InTransaction then C.Rollback;
            if TApiCodeGenerator.IsUniqueKeyViolation(E) and CodeExists(C, Code) and (Attempt < 3) then
            begin
              LogCodeRetry(Code, Attempt + 1);
              Continue;
            end;
            raise;
          end;
        end;
      end;
    except
      on E: EColaboradorApiError do
      begin
        if C.InTransaction then C.Rollback;
        SendError(Res, E.Status, E.Code, E.Message);
      end;
      on E: EFDDBEngineException do
      begin
        if C.InTransaction then C.Rollback;
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 409, 'CONFLICT', 'Database integrity constraint prevents this operation');
      end;
      on E: Exception do
      begin
        if C.InTransaction then C.Rollback;
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    Q.Free;
    C.Free;
  end;
end;

procedure Alterar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  Q: TFDQuery;
  O: TJSONObject;
  Code: Integer;
begin
  Code := StrToIntDef(Req.Params.Items['id'], 0);
  if Code <= 0 then
  begin
    SendError(Res, 400, 'INVALID_KEY', 'A route key is invalid');
    Exit;
  end;
  C := GDatabase.NewConnection;
  Q := TFDQuery.Create(nil);
  try
    try
      C.Connected := True;
      Q.Connection := C;
      O := JsonObject(Req);
      BuildUpdate(Q, O);
      Q.ParamByName('COD_COLABORADOR').AsInteger := Code;
      C.StartTransaction;
      Q.ExecSQL;
      if Q.RowsAffected = 0 then
        raise EColaboradorApiError.Create(404, 'NOT_FOUND', 'Colaborador not found');
      C.Commit;
      SelectById(Q, Code);
      SendJson(Res, 200, ColaboradorJson(Q));
    except
      on E: EColaboradorApiError do
      begin
        if C.InTransaction then C.Rollback;
        SendError(Res, E.Status, E.Code, E.Message);
      end;
      on E: EFDDBEngineException do
      begin
        if C.InTransaction then C.Rollback;
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 409, 'CONFLICT', 'Database integrity constraint prevents this operation');
      end;
      on E: Exception do
      begin
        if C.InTransaction then C.Rollback;
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    Q.Free;
    C.Free;
  end;
end;

procedure RegisterColaboradorRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);
begin
  GConfig := AConfig;
  GDatabase := ADatabase;
  GLogLock := TObject.Create;
  THorse.Get('/api/v1/colaboradores', Listar);
  THorse.Get('/api/v1/colaboradores/:id', Obter);
  THorse.Post('/api/v1/colaboradores', Criar);
  THorse.Put('/api/v1/colaboradores/:id', Alterar);
end;

end.
