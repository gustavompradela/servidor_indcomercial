unit Api.Routes;

interface

uses Api.Config, Api.Database;

procedure RegisterApiRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);

implementation

uses
  System.SysUtils, System.StrUtils, System.JSON, System.NetEncoding, System.IOUtils, System.Diagnostics,
    Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Error, FireDAC.Stan.Param, Horse, Horse.CORS,
    Horse.Commons, Api.CodeGenerator, Api.Colaboradores, Api.EstoqueEntradas, Api.EstoqueSaidas;

type
  EApiError = class(Exception)
  public
    Code: string; Status: Integer;
    constructor Create(AStatus: Integer; const ACode, AMessage: string);
  end;
  TResource = record
    Path, TableName, KeyFields, Fields, RequiredOnPost, Allocator: string;
    ScopedAllocator, ReadOnly: Boolean;
  end;

var
  GConfig: TApiConfig;
  GDatabase: TApiDatabase;
  GLogLock: TObject;

constructor EApiError.Create(AStatus: Integer; const ACode, AMessage: string);
begin inherited Create(AMessage); Status := AStatus; Code := ACode end;

function Names(const S: string): TArray<string>;
begin Result := S.Split([','], TStringSplitOptions.ExcludeEmpty) end;

function Resource(const APath, ATable, AKeys, AFields, ARequired, AAllocator: string;
  AScoped: Boolean = False; AReadOnly: Boolean = False): TResource;
begin
  Result.Path := APath; Result.TableName := ATable; Result.KeyFields := AKeys;
  Result.Fields := AFields; Result.RequiredOnPost := ARequired; Result.Allocator := AAllocator;
  Result.ScopedAllocator := AScoped; Result.ReadOnly := AReadOnly;
end;

function ErrorJson(const Code, Message: string): TJSONObject;
var E: TJSONObject;
begin
  Result := TJSONObject.Create; Result.AddPair('success', TJSONFalse.Create); E := TJSONObject.Create;
  E.AddPair('code', Code); E.AddPair('message', Message); Result.AddPair('error', E);
end;

procedure SendError(Res: THorseResponse; Status: Integer; const Code, Message: string);
begin Res.ContentType('application/json').Status(Status).Send(ErrorJson(Code, Message)) end;

procedure SendJson(Res: THorseResponse; Status: Integer; AJson: TJSONValue);
begin Res.ContentType('application/json').Status(Status).Send(AJson) end;

function LogEnabled(const Level: string): Boolean;
begin
  if SameText(GConfig.LogLevel, 'error') then Exit(SameText(Level, 'error'));
  if SameText(GConfig.LogLevel, 'warn') then Exit(not SameText(Level, 'info'));
  Result := True;
end;

procedure WriteRequestLog(Req: THorseRequest; Res: THorseResponse; Elapsed: Int64);
var FileName, Ip, Level, ErrorCode: string;
begin
  if Res.Status >= 500 then begin Level := 'error'; ErrorCode := 'server_error' end
  else if Res.Status >= 400 then begin Level := 'warn'; ErrorCode := 'request_error' end
  else begin Level := 'info'; ErrorCode := '' end;
  if not LogEnabled(Level) then Exit;
  try
    ForceDirectories(GConfig.LogPath); Ip := Req.RawWebRequest.RemoteAddr;
    FileName := TPath.Combine(GConfig.LogPath, 'api-' + FormatDateTime('yyyymmdd', Date) + '.log');
    TMonitor.Enter(GLogLock);
    try
      TFile.AppendAllText(FileName, Format('%s level=%s method=%s path=%s status=%d elapsedMs=%d ip=%s error=%s'#13#10,
        [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now), Level, Req.RawWebRequest.Method,
         Req.PathInfo, Res.Status, Elapsed, Ip, ErrorCode]), TEncoding.UTF8);
    finally TMonitor.Exit(GLogLock) end;
  except
    { Logging must not break a request. }
  end;
end;

procedure WriteCodeRetryLog(const TableName, KeyField: string; Code, Attempt: Integer);
var FileName: string;
begin
  if not LogEnabled('warn') then Exit;
  try
    ForceDirectories(GConfig.LogPath);
    FileName := TPath.Combine(GConfig.LogPath, 'api-' + FormatDateTime('yyyymmdd', Date) + '.log');
    TMonitor.Enter(GLogLock);
    try
      TFile.AppendAllText(FileName, Format('%s level=warn event=duplicate_key_retry table=%s key=%s code=%d attempt=%d/3'#13#10,
        [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now), TableName, KeyField, Code, Attempt]), TEncoding.UTF8);
    finally TMonitor.Exit(GLogLock) end;
  except
    { Logging must not break a request. }
  end;
end;

function JsonObject(Req: THorseRequest): TJSONObject;
begin
  Result := Req.Body<TJSONObject>;
  if not Assigned(Result) then raise EApiError.Create(400, 'INVALID_JSON', 'A JSON object body is required');
end;

function JsonValue(O: TJSONObject; const Name: string): TJSONValue;
begin Result := O.GetValue(Name) end;

procedure BindJsonValue(Q: TFDQuery; const Name: string; V: TJSONValue);
begin
  if (not Assigned(V)) or (V is TJSONNull) then Q.ParamByName(Name).Clear
  else Q.ParamByName(Name).AsString := V.Value;
end;

function ContainsName(const NamesText, Name: string): Boolean;
var N: string;
begin
  Result := False;
  for N in Names(NamesText) do if SameText(N, Name) then Exit(True);
end;

function NativeFieldJson(F: TField): TJSONValue;
begin
  if F.IsNull then Exit(TJSONNull.Create);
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

function RowJson(Q: TFDQuery): TJSONObject;
var I: Integer;
begin
  Result := TJSONObject.Create;
  for I := 0 to Q.FieldCount - 1 do Result.AddPair(Q.Fields[I].FieldName, NativeFieldJson(Q.Fields[I]));
end;

function ListJson(Q: TFDQuery; Page, PageSize, Total: Integer): TJSONObject;
var A: TJSONArray; P: TJSONObject;
begin
  Result := TJSONObject.Create; A := TJSONArray.Create;
  while not Q.Eof do begin A.AddElement(RowJson(Q)); Q.Next end;
  P := TJSONObject.Create; P.AddPair('page', TJSONNumber.Create(Page));
  P.AddPair('pageSize', TJSONNumber.Create(PageSize)); P.AddPair('total', TJSONNumber.Create(Total));
  Result.AddPair('success', TJSONTrue.Create); Result.AddPair('data', A); Result.AddPair('pagination', P);
end;

procedure BindKeys(Q: TFDQuery; const R: TResource; Req: THorseRequest);
var N, V: string;
begin
  for N in Names(R.KeyFields) do begin
    if not Req.Params.Dictionary.TryGetValue(LowerCase(N), V) then
      raise EApiError.Create(400, 'INVALID_KEY', 'A route key is invalid');
    Q.ParamByName(N).AsString := V;
  end;
end;

function WhereKeys(const R: TResource): string;
var N: string;
begin
  Result := '';
  for N in Names(R.KeyFields) do begin
    if Result <> '' then Result := Result + ' AND ';
    Result := Result + N + '=:' + N;
  end;
end;

function QueryValue(Req: THorseRequest; const Name: string): string;
begin
  Result := '';
  Req.Query.Dictionary.TryGetValue(Name, Result);
end;

function ListWhere(const R: TResource; Req: THorseRequest): string;
  procedure Add(const Clause: string);
  begin if Result <> '' then Result := Result + ' AND '; Result := Result + Clause end;
var V: string;
begin
  Result := '';
  V := QueryValue(Req, 'nome');
  if (V <> '') and ContainsName(R.Fields, 'NOME') then Add('UPPER(NOME) LIKE :F_NOME');
  V := QueryValue(Req, 'paisId');
  if (V <> '') and ContainsName(R.KeyFields, 'COD_PAIS') then Add('COD_PAIS=:F_PAIS');
  V := QueryValue(Req, 'situacao');
  if (V <> '') and ((R.TableName = 'ALMOXARIFADO') or (R.TableName = 'MUNICIPIO')) then Add('SITUACAO=:F_SITUACAO');
  V := QueryValue(Req, 'estado');
  if (V <> '') and (R.TableName = 'MUNICIPIO') then Add('COD_ESTADO=:F_ESTADO');
end;

procedure BindListFilters(const R: TResource; Req: THorseRequest; Q: TFDQuery);
var V: string;
begin
  V := QueryValue(Req, 'nome');
  if (V <> '') and ContainsName(R.Fields, 'NOME') then Q.ParamByName('F_NOME').AsString := '%' + UpperCase(V) + '%';
  V := QueryValue(Req, 'paisId');
  if (V <> '') and ContainsName(R.KeyFields, 'COD_PAIS') then Q.ParamByName('F_PAIS').AsString := V;
  V := QueryValue(Req, 'situacao');
  if (V <> '') and ((R.TableName = 'ALMOXARIFADO') or (R.TableName = 'MUNICIPIO')) then Q.ParamByName('F_SITUACAO').AsString := V;
  V := QueryValue(Req, 'estado');
  if (V <> '') and (R.TableName = 'MUNICIPIO') then Q.ParamByName('F_ESTADO').AsString := V;
end;

function ProximoCodigo(C: TFDConnection; const R: TResource; O: TJSONObject): Integer;
var Country: string; CountryValue: TJSONValue;
begin
  // Resource metadata is defined only by RegisterApiRoutes, never by HTTP input.
  if R.Allocator = '' then
    raise EApiError.Create(500, 'INTERNAL_ERROR', 'A numeric key field is required');
  if R.ScopedAllocator then begin
    CountryValue := JsonValue(O, 'COD_PAIS');
    if not Assigned(CountryValue) then raise EApiError.Create(400, 'VALIDATION_ERROR', 'COD_PAIS is required');
    Country := CountryValue.Value;
    if Country = '' then raise EApiError.Create(400, 'VALIDATION_ERROR', 'COD_PAIS is required');
  end;
  if R.ScopedAllocator then
    Result := TApiCodeGenerator.NextCodeForCountry(C, R.TableName, R.Allocator, Country)
  else
    Result := TApiCodeGenerator.NextCode(C, R.TableName, R.Allocator);
end;

function IsUniqueKeyViolation(E: EFDDBEngineException): Boolean;
begin
  Result := TApiCodeGenerator.IsUniqueKeyViolation(E);
end;

function GeneratedKeyExists(C: TFDConnection; const R: TResource; O: TJSONObject): Boolean;
var Q: TFDQuery; N: string;
begin
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := C;
    Q.SQL.Text := 'SELECT 1 FROM ' + R.TableName + ' WHERE ' + WhereKeys(R);
    for N in Names(R.KeyFields) do
      BindJsonValue(Q, N, JsonValue(O, N));
    Q.Open;
    Result := not Q.IsEmpty;
  finally
    Q.Free;
    if C.InTransaction then C.Commit;
  end;
end;

procedure SetAllocatedKey(O: TJSONObject; const Name: string; Value: Integer);
var P: TJSONPair;
begin
  P := O.RemovePair(Name); P.Free; O.AddPair(Name, TJSONNumber.Create(Value));
end;

procedure BindInsert(Q: TFDQuery; const R: TResource; O: TJSONObject);
var N: string; V: TJSONValue;
begin
  for N in Names(R.Fields) do begin
    V := JsonValue(O, N);
    if (not Assigned(V)) and ContainsName(R.RequiredOnPost, N) then
      raise EApiError.Create(400, 'VALIDATION_ERROR', N + ' is required');
    BindJsonValue(Q, N, V);
  end;
end;

function BuildUpdate(const R: TResource; O: TJSONObject): string;
var N: string; V: TJSONValue;
begin
  Result := '';
  for N in Names(R.KeyFields) do
    if Assigned(JsonValue(O, N)) then raise EApiError.Create(400, 'VALIDATION_ERROR', 'Primary-key fields cannot be changed');
  for N in Names(R.Fields) do if not ContainsName(R.KeyFields, N) then begin
    V := JsonValue(O, N);
    if Assigned(V) then begin
      if Result <> '' then Result := Result + ',';
      Result := Result + N + '=:' + N;
    end;
  end;
  if Result = '' then raise EApiError.Create(400, 'VALIDATION_ERROR', 'At least one mutable field is required');
end;

procedure BindUpdate(const R: TResource; O: TJSONObject; Q: TFDQuery);
var N: string; V: TJSONValue;
begin
  for N in Names(R.Fields) do if not ContainsName(R.KeyFields, N) then begin
    V := JsonValue(O, N); if Assigned(V) then BindJsonValue(Q, N, V);
  end;
end;

procedure Handle(const R: TResource; Req: THorseRequest; Res: THorseResponse; Action: Integer);
var C: TFDConnection; Q, CountQ: TFDQuery; O: TJSONObject; Where, N: string; Page, PageSize, Total, Attempt, GeneratedCode: Integer;
begin
  C := GDatabase.NewConnection; Q := TFDQuery.Create(nil); CountQ := nil; GeneratedCode := 0;
  try
    try
      C.Connected := True; Q.Connection := C;
      if Action = 0 then begin
        Page := StrToIntDef(QueryValue(Req, 'page'), 1); PageSize := StrToIntDef(QueryValue(Req, 'pageSize'), 50);
        if Page < 1 then Page := 1; if PageSize < 1 then PageSize := 1; if PageSize > 500 then PageSize := 500;
        CountQ := TFDQuery.Create(nil); CountQ.Connection := C; Where := ListWhere(R, Req);
        CountQ.SQL.Text := 'SELECT COUNT(*) FROM ' + R.TableName + IfThen(Where <> '', ' WHERE ' + Where, ''); BindListFilters(R, Req, CountQ); CountQ.Open; Total := CountQ.Fields[0].AsInteger;
         Q.SQL.Text := 'SELECT ' + R.Fields + ' FROM ' + R.TableName + IfThen(Where <> '', ' WHERE ' + Where, '') +
            ' ORDER BY ' + R.KeyFields + ' ROWS ' + (((Page - 1) * PageSize) + 1).ToString + ' TO ' + (Page * PageSize).ToString; BindListFilters(R, Req, Q); Q.Open;
        SendJson(Res, 200, ListJson(Q, Page, PageSize, Total)); Exit;
      end;
      if Action = 1 then begin
        Q.SQL.Text := 'SELECT ' + R.Fields + ' FROM ' + R.TableName + ' WHERE ' + WhereKeys(R); BindKeys(Q, R, Req); Q.Open;
        if Q.IsEmpty then raise EApiError.Create(404, 'NOT_FOUND', 'Resource not found'); SendJson(Res, 200, RowJson(Q)); Exit;
      end;
      if Action = 2 then begin
        O := JsonObject(Req);
        for Attempt := 1 to 3 do begin
          C.StartTransaction;
          try
            if R.Allocator <> '' then begin
              GeneratedCode := ProximoCodigo(C, R, O);
              SetAllocatedKey(O, R.Allocator, GeneratedCode);
            end;
            Q.SQL.Text := 'INSERT INTO ' + R.TableName + ' (' + R.Fields + ') VALUES (:' + R.Fields.Replace(',', ',:') + ')'; BindInsert(Q, R, O); Q.ExecSQL; C.Commit;
            Q.SQL.Text := 'SELECT ' + R.Fields + ' FROM ' + R.TableName + ' WHERE ' + WhereKeys(R);
            for N in Names(R.KeyFields) do BindJsonValue(Q, N, JsonValue(O, N)); Q.Open; SendJson(Res, 201, RowJson(Q)); Exit;
          except
            on E: EFDDBEngineException do begin
              if C.InTransaction then C.Rollback;
              if (R.Allocator <> '') and IsUniqueKeyViolation(E) and GeneratedKeyExists(C, R, O) and (Attempt < 3) then begin
                WriteCodeRetryLog(R.TableName, R.Allocator, GeneratedCode, Attempt + 1);
                Continue;
              end;
              raise;
            end;
          end;
        end;
      end;
      if Action = 3 then begin
        O := JsonObject(Req);
        Q.SQL.Text := 'UPDATE ' + R.TableName + ' SET ' + BuildUpdate(R, O) + ' WHERE ' + WhereKeys(R); BindUpdate(R, O, Q); BindKeys(Q, R, Req);
        C.StartTransaction; Q.ExecSQL; if Q.RowsAffected = 0 then raise EApiError.Create(404, 'NOT_FOUND', 'Resource not found'); C.Commit; Res.Status(204).Send(''); Exit;
      end;
      C.StartTransaction; Q.SQL.Text := 'DELETE FROM ' + R.TableName + ' WHERE ' + WhereKeys(R); BindKeys(Q, R, Req); Q.ExecSQL;
      if Q.RowsAffected = 0 then raise EApiError.Create(404, 'NOT_FOUND', 'Resource not found'); C.Commit; Res.Status(204).Send('');
    except
      on E: EApiError do begin if C.InTransaction then C.Rollback; SendError(Res, E.Status, E.Code, E.Message) end;
      on E: EFDDBEngineException do
      begin
        if C.InTransaction then C.Rollback;
        TFile.AppendAllText(TPath.Combine(GConfig.LogPath, 'api-errors.log'),
          E.ClassName + ': ' + E.Message + sLineBreak, TEncoding.UTF8);
        SendError(Res, 409, 'CONFLICT', 'Database integrity constraint prevents this operation')
      end;
      on E: Exception do
      begin
        if E is EHorseCallbackInterrupted then
          raise;
        if C.InTransaction then C.Rollback;
        TFile.AppendAllText(TPath.Combine(GConfig.LogPath, 'api-errors.log'),
          E.ClassName + ': ' + E.Message + sLineBreak, TEncoding.UTF8);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    CountQ.Free; Q.Free; C.Free;
  end;
end;

procedure AddResource(const R: TResource);
var Base, Item, N: string;
begin
  Base := '/api/v1/' + R.Path; Item := Base; for N in Names(R.KeyFields) do Item := Item + '/:' + LowerCase(N);
  THorse.Get(Base, procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin Handle(R, Req, Res, 0) end);
  THorse.Get(Item, procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin Handle(R, Req, Res, 1) end);
  if R.ReadOnly then Exit;
  THorse.Post(Base, procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin Handle(R, Req, Res, 2) end);
  THorse.Put(Item, procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin Handle(R, Req, Res, 3) end);
  THorse.Delete(Item, procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin Handle(R, Req, Res, 4) end);
end;

procedure RegisterApiRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);
var
  Empresa: TResource;
begin
  GConfig := AConfig; GDatabase := ADatabase; GLogLock := TObject.Create;
  HorseCORS.AllowedOrigin(GConfig.CorsOrigin).AllowedHeaders('Authorization, Content-Type').AllowedMethods('GET,POST,PUT,DELETE,OPTIONS'); THorse.Use(CORS);
   THorse.Use(procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
   begin
     try
       Next
     except
       on E: Exception do
       begin
       if E is EHorseCallbackInterrupted then
          raise;
        TFile.AppendAllText(TPath.Combine(GConfig.LogPath, 'api-errors.log'),
          E.ClassName + ': ' + E.Message + sLineBreak, TEncoding.UTF8);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
       end;
     end;
   end);
  THorse.Use(procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) var Watch: TStopwatch; begin Watch := TStopwatch.StartNew; try Next finally Watch.Stop; WriteRequestLog(Req, Res, Watch.ElapsedMilliseconds) end end);
  THorse.Use(procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) var Token, Credentials: string; begin
    if (Req.PathInfo = '/health') or (Req.PathInfo = '/api/v1/info') then begin Next; Exit end;
    Token := Req.Headers['Authorization']; Credentials := ''; try if Token.StartsWith('Basic ') then Credentials := TNetEncoding.Base64.Decode(Token.Substring(6)) except Credentials := '' end;
    if Credentials <> GConfig.BasicUser + ':' + GConfig.BasicPassword then begin Res.AddHeader('WWW-Authenticate', 'Basic realm="IndComercial"'); SendError(Res, 401, 'UNAUTHORIZED', 'Basic authentication is required'); Exit end; Next;
  end);
  THorse.Get('/health', procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin SendJson(Res, 200, TJSONObject.Create.AddPair('success', TJSONTrue.Create).AddPair('status', 'ok')) end);
  THorse.Get('/api/v1/info', procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc) begin SendJson(Res, 200, TJSONObject.Create.AddPair('success', TJSONTrue.Create).AddPair('version', 'v1')) end);
  AddResource(Resource('usuarios', 'PRIV_USUARIO', 'COD_USUARIO',
    'COD_USUARIO,NOME_USUARIO,NOME,MASTER,MASTER_ESTOQUE,GERENTE_VENDA,GERENTE_FINANCEIRO,MOBILE,GERENTE_ESTOQUE,SITUACAO,CANCELAR_VENDA,CANCELAR_VENDA_ITEM,ALTERAR_VENDA_ITEM,PAUSAR_VENDA,CREDIARIO_LIBERAR,GERENTE_COMPRA,VASILHAME_LIBERAR',
    '', '', False, True));
  Empresa := Resource('empresas', 'EMPRESA', 'COD_EMPRESA,COD_FILIAL',
    'COD_EMPRESA,COD_FILIAL,RAZAO,FANTASIA,CGC,IES,IMU,FONE,CPF,EMAIL,DT_CADASTRO,LOJA,SEGMENTO,SITE,RNTRC,SIMPLES,REGIME_TRIBUTARIO,CEP,NUMERO,COD_PAIS,COD_ESTADO,COD_MUNICIPIO,COD_BAIRRO,COMPLEMENTO,ATUALIZAR,USA_FORCA_VENDA,PRODUTOR_RURAL,FABRICANTE',
    '', '', False, True);
  AddResource(Empresa);
  THorse.Get('/api/v1/empresas/:cod_empresa/filiais/:cod_filial',
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    begin
      Handle(Empresa, Req, Res, 1);
    end);
  AddResource(Resource('almoxarifados', 'ALMOXARIFADO', 'COD_ALMOXARIFADO', 'COD_ALMOXARIFADO,NOME,LOCALIZACAO,SITUACAO', '', 'COD_ALMOXARIFADO'));
  AddResource(Resource('marcas', 'MARCA', 'COD_MARCA', 'COD_MARCA,NOME,ATUALIZAR', '', 'COD_MARCA'));
  AddResource(Resource('estados', 'ESTADO', 'COD_PAIS,COD_ESTADO', 'COD_PAIS,COD_ESTADO,NOME,ICMS,REGIAO_ECONOMICA,COD_IBGE,IBSCBS_COMPOR_BASE', 'COD_PAIS,COD_ESTADO', ''));
  AddResource(Resource('bairros', 'BAIRRO', 'COD_PAIS,COD_BAIRRO', 'COD_PAIS,COD_BAIRRO,NOME,COD_REGIAO', 'COD_PAIS', 'COD_BAIRRO', True));
  AddResource(Resource('municipios', 'MUNICIPIO', 'COD_PAIS,COD_MUNICIPIO', 'COD_PAIS,COD_ESTADO,COD_MUNICIPIO,NOME,SITUACAO,CEP,DDD,COD_IBGE,ALIQUOTA_FRETE,ATUALIZAR', 'COD_PAIS,COD_ESTADO', 'COD_MUNICIPIO', True));
  RegisterColaboradorRoutes(AConfig, ADatabase);
  RegisterEstoqueEntradaRoutes(AConfig, ADatabase);
  RegisterEstoqueSaidaRoutes(AConfig, ADatabase);
end;

end.
