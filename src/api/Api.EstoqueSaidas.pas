unit Api.EstoqueSaidas;

interface

uses
  Api.Config, Api.Database;

procedure RegisterEstoqueSaidaRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);

implementation

uses
  System.SysUtils, System.JSON, System.Generics.Collections, System.IOUtils,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Error, FireDAC.Stan.Param, Horse,
  Api.CodeGenerator;

type
  EEstoqueSaidaApiError = class(Exception)
  public
    Status: Integer;
    Code: string;
    constructor Create(AStatus: Integer; const ACode, AMessage: string);
  end;

var
  GConfig: TApiConfig;
  GDatabase: TApiDatabase;

constructor EEstoqueSaidaApiError.Create(AStatus: Integer; const ACode, AMessage: string);
begin
  inherited Create(AMessage);
  Status := AStatus;
  Code := ACode;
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

procedure LogError(const Message: string);
begin
  try
    ForceDirectories(GConfig.LogPath);
    TFile.AppendAllText(TPath.Combine(GConfig.LogPath, 'api-errors.log'), Message + sLineBreak, TEncoding.UTF8);
  except
    { Logging must not break a request. }
  end;
end;

function JsonObject(Req: THorseRequest): TJSONObject;
begin
  Result := Req.Body<TJSONObject>;
  if not Assigned(Result) then
    raise EEstoqueSaidaApiError.Create(400, 'INVALID_JSON', 'A JSON object body is required');
end;

function JsonValue(O: TJSONObject; const Name: string): TJSONValue;
begin
  Result := O.GetValue(Name);
end;

procedure RequireValue(O: TJSONObject; const Name: string);
var
  Value: TJSONValue;
begin
  Value := JsonValue(O, Name);
  if (not Assigned(Value)) or (Value is TJSONNull) or Value.Value.Trim.IsEmpty then
    raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', Name + ' is required');
end;

function RequiredInteger(O: TJSONObject; const Name: string; AllowZero: Boolean = False): Integer;
begin
  RequireValue(O, Name);
  if not TryStrToInt(JsonValue(O, Name).Value, Result) or ((not AllowZero) and (Result <= 0)) or
     (AllowZero and (Result < 0)) then
    raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', Name + ' is invalid');
end;

function RequiredNumber(O: TJSONObject; const Name: string; AllowZero: Boolean = True): Double;
begin
  RequireValue(O, Name);
  if not TryStrToFloat(JsonValue(O, Name).Value, Result, TFormatSettings.Invariant) or
     (AllowZero and (Result < 0)) or ((not AllowZero) and (Result <= 0)) then
    raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', Name + ' is invalid');
end;

function RequiredDate(O: TJSONObject; const Name: string): TDateTime;
var
  S: string;
  Year, Month, Day: Integer;
begin
  RequireValue(O, Name);
  S := JsonValue(O, Name).Value;
  if (Length(S) <> 10) or (S[5] <> '-') or (S[8] <> '-') or
     not TryStrToInt(Copy(S, 1, 4), Year) or not TryStrToInt(Copy(S, 6, 2), Month) or
     not TryStrToInt(Copy(S, 9, 2), Day) or not TryEncodeDate(Year, Month, Day, Result) then
    raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', Name + ' must use YYYY-MM-DD');
end;

function QueryExists(C: TFDConnection; const Sql: string; Company, Branch, Code: Integer): Boolean;
var
  Q: TFDQuery;
begin
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := C;
    Q.SQL.Text := Sql;
    Q.ParamByName('COD_EMPRESA').AsInteger := Company;
    Q.ParamByName('COD_FILIAL').AsInteger := Branch;
    Q.ParamByName('CODIGO').AsInteger := Code;
    Q.Open;
    Result := not Q.IsEmpty;
  finally
    Q.Free;
  end;
end;

procedure ValidateHeaderReferences(C: TFDConnection; Company, Branch, Warehouse, Reason, Operation: Integer);
begin
  if not QueryExists(C, 'SELECT 1 FROM EMPRESA WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL AND COD_EMPRESA=:CODIGO', Company, Branch, Company) then
    raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Empresa ou filial not found');
  if not QueryExists(C, 'SELECT 1 FROM ALMOXARIFADO_EMPRESA WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL AND COD_ALMOXARIFADO=:CODIGO', Company, Branch, Warehouse) then
    raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Almoxarifado not found for empresa/filial');
  if not QueryExists(C, 'SELECT 1 FROM ESTOQUE_MOTIVO WHERE COD_ESTOQUE_MOTIVO=:CODIGO AND :COD_EMPRESA=:COD_EMPRESA AND :COD_FILIAL=:COD_FILIAL', Company, Branch, Reason) then
    raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Estoque motivo not found');
  if not QueryExists(C, 'SELECT 1 FROM ESTOQUE_OPERACAO WHERE COD_OPERACAO=:CODIGO AND :COD_EMPRESA=:COD_EMPRESA AND :COD_FILIAL=:COD_FILIAL', Company, Branch, Operation) then
    raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Estoque operacao not found');
end;

procedure ValidateItem(C: TFDConnection; Item: TJSONObject; Company, Branch, DefaultWarehouse: Integer;
  Products: TDictionary<Integer, Boolean>; out Product, Warehouse: Integer; out Quantity, UnitValue: Double);
var
  Q: TFDQuery;
begin
  Product := RequiredInteger(Item, 'COD_PRODUTO');
  if Products.ContainsKey(Product) then
    raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', 'COD_PRODUTO cannot be duplicated in ITENS');
  Products.Add(Product, True);
  if Assigned(JsonValue(Item, 'COD_ALMOXARIFADO')) then
    Warehouse := RequiredInteger(Item, 'COD_ALMOXARIFADO')
  else
    Warehouse := DefaultWarehouse;
  Quantity := RequiredNumber(Item, 'QUANTIDADE', False);
  UnitValue := RequiredNumber(Item, 'VL_UNITARIO');
  if not QueryExists(C, 'SELECT 1 FROM ALMOXARIFADO_EMPRESA WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL AND COD_ALMOXARIFADO=:CODIGO', Company, Branch, Warehouse) then
    raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Item almoxarifado not found for empresa/filial');
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := C;
    Q.SQL.Text := 'SELECT SITUACAO FROM PRODUTO WHERE COD_PRODUTO=:COD_PRODUTO';
    Q.ParamByName('COD_PRODUTO').AsInteger := Product;
    Q.Open;
    if Q.IsEmpty then
      raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Produto not found')
    else if Q.FieldByName('SITUACAO').AsInteger <> 1 then
      raise EEstoqueSaidaApiError.Create(409, 'CONFLICT', 'Produto is inactive');
  finally
    Q.Free;
  end;
end;

function FieldJson(F: TField): TJSONValue;
begin
  if F.IsNull then
    Exit(TJSONNull.Create);
  case F.DataType of
    ftSmallint, ftInteger, ftWord, ftAutoInc, ftLargeint, ftLongWord:
      Result := TJSONNumber.Create(F.AsLargeInt);
    ftFloat, ftCurrency, ftBCD, ftFMTBcd:
      Result := TJSONNumber.Create(FloatToStr(F.AsFloat, TFormatSettings.Invariant));
  else
    Result := TJSONString.Create(F.AsString);
  end;
end;

function QueryJson(Q: TFDQuery): TJSONObject;
var
  I: Integer;
begin
  Result := TJSONObject.Create;
  for I := 0 to Q.FieldCount - 1 do
    Result.AddPair(Q.Fields[I].FieldName, FieldJson(Q.Fields[I]));
end;

procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  HeaderQuery, ItemQuery: TFDQuery;
  Header, Item: TJSONObject;
  Items: TJSONArray;
  ItemsValue, ItemValue: TJSONValue;
  Products: TDictionary<Integer, Boolean>;
  Company, Branch, Warehouse, Reason, Operation, EntryCode, Product, ItemWarehouse, Attempt: Integer;
  MovementDate: TDateTime;
  Quantity, UnitValue, MerchandiseValue, TotalValue: Double;
  Response, ResponseItem: TJSONObject;
  ResponseItems: TJSONArray;
begin
  C := GDatabase.NewConnection;
  HeaderQuery := TFDQuery.Create(nil);
  ItemQuery := TFDQuery.Create(nil);
  Products := TDictionary<Integer, Boolean>.Create;
  ResponseItems := nil;
  try
    try
      C.Connected := True;
      HeaderQuery.Connection := C;
      ItemQuery.Connection := C;
      Header := JsonObject(Req);
      Company := RequiredInteger(Header, 'COD_EMPRESA');
      Branch := RequiredInteger(Header, 'COD_FILIAL', True);
      Warehouse := RequiredInteger(Header, 'COD_ALMOXARIFADO');
      Reason := RequiredInteger(Header, 'COD_ESTOQUE_MOTIVO');
      Operation := RequiredInteger(Header, 'COD_OPERACAO');
      MovementDate := RequiredDate(Header, 'DATA');
      ItemsValue := JsonValue(Header, 'ITENS');
      if not (ItemsValue is TJSONArray) or ((ItemsValue as TJSONArray).Count = 0) then
        raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', 'ITENS must contain at least one item');
      Items := ItemsValue as TJSONArray;
      C.StartTransaction;
      try
        ValidateHeaderReferences(C, Company, Branch, Warehouse, Reason, Operation);
        for ItemValue in Items do
        begin
          if not (ItemValue is TJSONObject) then
            raise EEstoqueSaidaApiError.Create(400, 'VALIDATION_ERROR', 'Each ITENS entry must be an object');
          Item := ItemValue as TJSONObject;
          ValidateItem(C, Item, Company, Branch, Warehouse, Products, Product, ItemWarehouse, Quantity, UnitValue);
        end;
        for Attempt := 1 to 3 do
        begin
          EntryCode := TApiCodeGenerator.NextCodeForCompanyBranch(C, 'ESTOQUE_SAIDA', 'COD_ESTOQUE_SAIDA', Company, Branch, 0);
          try
            HeaderQuery.SQL.Text :=
              'INSERT INTO ESTOQUE_SAIDA (COD_EMPRESA,COD_FILIAL,COD_ESTOQUE_SAIDA,COD_ALMOXARIFADO,COD_ESTOQUE_MOTIVO,' +
              'COD_OPERACAO,DATA,DOCUMENTO,OBSERVACAO,GERA_FINANCEIRO,VL_MERCADORIA,VL_TOTAL) VALUES ' +
              '(:COD_EMPRESA,:COD_FILIAL,:COD_ESTOQUE_SAIDA,:COD_ALMOXARIFADO,:COD_ESTOQUE_MOTIVO,' +
              ':COD_OPERACAO,:DATA,:DOCUMENTO,:OBSERVACAO,2,0,0)';
            HeaderQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
            HeaderQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
            HeaderQuery.ParamByName('COD_ESTOQUE_SAIDA').AsInteger := EntryCode;
            HeaderQuery.ParamByName('COD_ALMOXARIFADO').AsInteger := Warehouse;
            HeaderQuery.ParamByName('COD_ESTOQUE_MOTIVO').AsInteger := Reason;
            HeaderQuery.ParamByName('COD_OPERACAO').AsInteger := Operation;
            HeaderQuery.ParamByName('DATA').AsDateTime := MovementDate;
            if Assigned(JsonValue(Header, 'DOCUMENTO')) then HeaderQuery.ParamByName('DOCUMENTO').AsString := JsonValue(Header, 'DOCUMENTO').Value else HeaderQuery.ParamByName('DOCUMENTO').Clear;
            if Assigned(JsonValue(Header, 'OBSERVACAO')) then HeaderQuery.ParamByName('OBSERVACAO').AsString := JsonValue(Header, 'OBSERVACAO').Value else HeaderQuery.ParamByName('OBSERVACAO').Clear;
            HeaderQuery.ExecSQL;
            Break;
          except
            on E: EFDDBEngineException do
              if TApiCodeGenerator.IsUniqueKeyViolation(E) and (Attempt < 3) then
                Continue
              else
                raise;
          end;
        end;
        TotalValue := 0;
        ResponseItems := TJSONArray.Create;
        for ItemValue in Items do
        begin
          Item := ItemValue as TJSONObject;
          Product := RequiredInteger(Item, 'COD_PRODUTO');
          if Assigned(JsonValue(Item, 'COD_ALMOXARIFADO')) then ItemWarehouse := RequiredInteger(Item, 'COD_ALMOXARIFADO') else ItemWarehouse := Warehouse;
          Quantity := RequiredNumber(Item, 'QUANTIDADE', False);
          UnitValue := RequiredNumber(Item, 'VL_UNITARIO');
          MerchandiseValue := Quantity * UnitValue;
          ItemQuery.SQL.Text :=
            'INSERT INTO ESTOQUE_SAIDA_ITEM (COD_EMPRESA,COD_FILIAL,COD_ESTOQUE_SAIDA,COD_PRODUTO,COD_ALMOXARIFADO,' +
            'QUANTIDADE,DATA,MOTIVO,VL_UNITARIO,VL_MERCADORIA,VL_TOTAL,COD_UNIDADE_MEDIDA,MEIOS) VALUES ' +
            '(:COD_EMPRESA,:COD_FILIAL,:COD_ESTOQUE_SAIDA,:COD_PRODUTO,:COD_ALMOXARIFADO,' +
            ':QUANTIDADE,:DATA,:MOTIVO,:VL_UNITARIO,:VL_MERCADORIA,:VL_TOTAL,:COD_UNIDADE_MEDIDA,:MEIOS)';
          ItemQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
          ItemQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
          ItemQuery.ParamByName('COD_ESTOQUE_SAIDA').AsInteger := EntryCode;
          ItemQuery.ParamByName('COD_PRODUTO').AsInteger := Product;
          ItemQuery.ParamByName('COD_ALMOXARIFADO').AsInteger := ItemWarehouse;
          ItemQuery.ParamByName('QUANTIDADE').AsFloat := Quantity;
          ItemQuery.ParamByName('DATA').AsDateTime := MovementDate;
          ItemQuery.ParamByName('VL_UNITARIO').AsFloat := UnitValue;
          ItemQuery.ParamByName('VL_MERCADORIA').AsFloat := MerchandiseValue;
          ItemQuery.ParamByName('VL_TOTAL').AsFloat := MerchandiseValue;
          if Assigned(JsonValue(Item, 'MOTIVO')) then ItemQuery.ParamByName('MOTIVO').AsString := JsonValue(Item, 'MOTIVO').Value else ItemQuery.ParamByName('MOTIVO').Clear;
          if Assigned(JsonValue(Item, 'COD_UNIDADE_MEDIDA')) then ItemQuery.ParamByName('COD_UNIDADE_MEDIDA').AsString := JsonValue(Item, 'COD_UNIDADE_MEDIDA').Value else ItemQuery.ParamByName('COD_UNIDADE_MEDIDA').Clear;
          if Assigned(JsonValue(Item, 'MEIOS')) then ItemQuery.ParamByName('MEIOS').AsString := JsonValue(Item, 'MEIOS').Value else ItemQuery.ParamByName('MEIOS').Clear;
          ItemQuery.ExecSQL;
          TotalValue := TotalValue + MerchandiseValue;
          ResponseItem := TJSONObject.Create;
          ResponseItem.AddPair('COD_PRODUTO', TJSONNumber.Create(Product));
          ResponseItem.AddPair('QUANTIDADE', TJSONNumber.Create(FloatToStr(Quantity, TFormatSettings.Invariant)));
          ResponseItems.AddElement(ResponseItem);
        end;
        HeaderQuery.SQL.Text := 'UPDATE ESTOQUE_SAIDA SET VL_MERCADORIA=:VL_TOTAL, VL_TOTAL=:VL_TOTAL WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL AND COD_ESTOQUE_SAIDA=:COD_ESTOQUE_SAIDA';
        HeaderQuery.ParamByName('VL_TOTAL').AsFloat := TotalValue;
        HeaderQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
        HeaderQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
        HeaderQuery.ParamByName('COD_ESTOQUE_SAIDA').AsInteger := EntryCode;
        HeaderQuery.ExecSQL;
        C.Commit;
        Response := TJSONObject.Create;
        Response.AddPair('COD_EMPRESA', TJSONNumber.Create(Company));
        Response.AddPair('COD_FILIAL', TJSONNumber.Create(Branch));
        Response.AddPair('COD_ESTOQUE_SAIDA', TJSONNumber.Create(EntryCode));
        Response.AddPair('ITENS', ResponseItems);
        ResponseItems := nil;
        Res.ContentType('application/json').Status(201).Send(Response);
      except
        if C.InTransaction then C.Rollback;
        raise;
      end;
    except
      on E: EEstoqueSaidaApiError do SendError(Res, E.Status, E.Code, E.Message);
      on E: EFDDBEngineException do
      begin
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 409, 'CONFLICT', 'Database integrity constraint prevents this operation');
      end;
      on E: Exception do
      begin
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    ResponseItems.Free;
    Products.Free;
    ItemQuery.Free;
    HeaderQuery.Free;
    C.Free;
  end;
end;

procedure Obter(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  HeaderQuery, ItemQuery: TFDQuery;
  Company, Branch, EntryCode: Integer;
  CompanyText, BranchText: string;
  Response: TJSONObject;
  Items: TJSONArray;
begin
  CompanyText := '';
  BranchText := '';
  Req.Query.Dictionary.TryGetValue('codEmpresa', CompanyText);
  Req.Query.Dictionary.TryGetValue('codFilial', BranchText);
  if not TryStrToInt(CompanyText, Company) or not TryStrToInt(BranchText, Branch) or (Company <= 0) or (Branch < 0) then
  begin
    SendError(Res, 400, 'INVALID_KEY', 'codEmpresa and codFilial are required');
    Exit;
  end;
  EntryCode := StrToIntDef(Req.Params.Items['id'], 0);
  if EntryCode <= 0 then
  begin
    SendError(Res, 400, 'INVALID_KEY', 'A route key is invalid');
    Exit;
  end;
  C := GDatabase.NewConnection;
  HeaderQuery := TFDQuery.Create(nil);
  ItemQuery := TFDQuery.Create(nil);
  try
    try
      C.Connected := True;
      HeaderQuery.Connection := C;
      ItemQuery.Connection := C;
      HeaderQuery.SQL.Text := 'SELECT COD_EMPRESA,COD_FILIAL,COD_ESTOQUE_SAIDA,COD_ALMOXARIFADO,COD_ESTOQUE_MOTIVO,COD_OPERACAO,DATA,DOCUMENTO,OBSERVACAO,VL_MERCADORIA,VL_TOTAL FROM ESTOQUE_SAIDA WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL AND COD_ESTOQUE_SAIDA=:COD_ESTOQUE_SAIDA';
      HeaderQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
      HeaderQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
      HeaderQuery.ParamByName('COD_ESTOQUE_SAIDA').AsInteger := EntryCode;
      HeaderQuery.Open;
      if HeaderQuery.IsEmpty then
        raise EEstoqueSaidaApiError.Create(404, 'NOT_FOUND', 'Estoque saida not found');
      Response := QueryJson(HeaderQuery);
      Items := TJSONArray.Create;
      ItemQuery.SQL.Text := 'SELECT COD_PRODUTO,COD_ALMOXARIFADO,QUANTIDADE,DATA,MOTIVO,VL_UNITARIO,VL_MERCADORIA,VL_TOTAL,COD_UNIDADE_MEDIDA,MEIOS FROM ESTOQUE_SAIDA_ITEM WHERE COD_EMPRESA=:COD_EMPRESA AND COD_FILIAL=:COD_FILIAL AND COD_ESTOQUE_SAIDA=:COD_ESTOQUE_SAIDA ORDER BY COD_PRODUTO';
      ItemQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
      ItemQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
      ItemQuery.ParamByName('COD_ESTOQUE_SAIDA').AsInteger := EntryCode;
      ItemQuery.Open;
      while not ItemQuery.Eof do
      begin
        Items.AddElement(QueryJson(ItemQuery));
        ItemQuery.Next;
      end;
      Response.AddPair('ITENS', Items);
      Res.ContentType('application/json').Status(200).Send(Response);
    except
      on E: EEstoqueSaidaApiError do SendError(Res, E.Status, E.Code, E.Message);
      on E: Exception do
      begin
        LogError(E.ClassName + ': ' + E.Message);
        SendError(Res, 500, 'INTERNAL_ERROR', 'An unexpected server error occurred');
      end;
    end;
  finally
    ItemQuery.Free;
    HeaderQuery.Free;
    C.Free;
  end;
end;

procedure RegisterEstoqueSaidaRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);
begin
  GConfig := AConfig;
  GDatabase := ADatabase;
  THorse.Post('/api/v1/estoque/saidas', Criar);
  THorse.Get('/api/v1/estoque/saidas/:id', Obter);
end;

end.
