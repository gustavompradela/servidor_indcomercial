unit Api.EstoqueEntradas;

interface

uses
  Api.Config, Api.Database;

procedure RegisterEstoqueEntradaRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);

implementation

uses
  System.SysUtils, System.JSON, System.IOUtils,
  FireDAC.Comp.Client, FireDAC.Stan.Error, FireDAC.Stan.Param, Horse,
  Api.CodeGenerator;

const
  C_HEADER_FIELDS =
    'COD_EMPRESA,COD_FILIAL,DATA,COD_ALMOXARIFADO,COD_OPERACAO,DOCUMENTO,COD_FORNECEDOR,' +
    'GERA_FINANCEIRO,VL_TOTAL,VL_MERCADORIA,OBSERVACAO';
  C_ITEM_FIELDS =
    'COD_PRODUTO,COD_ALMOXARIFADO,COD_OPERACAO,QUANTIDADE,QUANTIDADE_ENTRADA,VL_UNITARIO,' +
    'VL_MERCADORIA,VL_CUSTO_INSUMO,COD_UNIDADE_ENTRADA,COD_UNIDADE_SAIDA,TIPO_CONVERSAO,' +
    'CONVERSAO,LOTE,DT_VENCIMENTO,COD_ORDEM_COMPRA,COD_ORDEM_COMPRA_ITEM,' +
    'ATUALIZA_PRECO_COMPRA,ATUALIZA_PRECO_VENDA,VL_PRECO_VENDA,VL_PRECO_VENDA_2,' +
    'COD_PRODUTO_FORNECEDOR,COD_BARRAS';

type
  EEstoqueEntradaApiError = class(Exception)
  public
    Status: Integer;
    Code: string;
    constructor Create(AStatus: Integer; const ACode, AMessage: string);
  end;

var
  GConfig: TApiConfig;
  GDatabase: TApiDatabase;

constructor EEstoqueEntradaApiError.Create(AStatus: Integer; const ACode, AMessage: string);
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
    raise EEstoqueEntradaApiError.Create(400, 'INVALID_JSON', 'A JSON object body is required');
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
    raise EEstoqueEntradaApiError.Create(400, 'VALIDATION_ERROR', Name + ' is required');
end;

function RequiredInteger(O: TJSONObject; const Name: string; AllowZero: Boolean = False): Integer;
begin
  RequireValue(O, Name);
  if not TryStrToInt(JsonValue(O, Name).Value, Result) or ((not AllowZero) and (Result <= 0)) or
     (AllowZero and (Result < 0)) then
    raise EEstoqueEntradaApiError.Create(400, 'VALIDATION_ERROR', Name + ' is invalid');
end;

procedure RequirePositiveNumber(O: TJSONObject; const Name: string);
var
  Value: Double;
begin
  RequireValue(O, Name);
  if not TryStrToFloat(JsonValue(O, Name).Value, Value, TFormatSettings.Invariant) or (Value <= 0) then
    raise EEstoqueEntradaApiError.Create(400, 'VALIDATION_ERROR', Name + ' must be greater than zero');
end;

procedure BindJsonValue(Q: TFDQuery; const Name: string; Value: TJSONValue);
begin
  if (not Assigned(Value)) or (Value is TJSONNull) then
    Q.ParamByName(Name).Clear
  else
    Q.ParamByName(Name).AsString := Value.Value;
end;

procedure BindFields(Q: TFDQuery; O: TJSONObject; const Fields: string);
var
  FieldName: string;
begin
  for FieldName in Names(Fields) do
    if Assigned(JsonValue(O, FieldName)) then
      BindJsonValue(Q, FieldName, JsonValue(O, FieldName));
end;

function InsertSql(const TableName, Fields: string): string;
begin
  Result := 'INSERT INTO ' + TableName + ' (' + Fields + ') VALUES (:' + Fields.Replace(',', ',:') + ')';
end;

procedure ValidateHeader(O: TJSONObject);
begin
  RequiredInteger(O, 'COD_EMPRESA');
  RequiredInteger(O, 'COD_FILIAL', True);
  RequireValue(O, 'DATA');
  RequiredInteger(O, 'COD_ALMOXARIFADO');
  RequiredInteger(O, 'COD_OPERACAO');
end;

procedure ValidateItem(O: TJSONObject);
begin
  RequiredInteger(O, 'COD_PRODUTO');
  RequiredInteger(O, 'COD_ALMOXARIFADO');
  RequiredInteger(O, 'COD_OPERACAO');
  RequirePositiveNumber(O, 'QUANTIDADE');
  RequirePositiveNumber(O, 'QUANTIDADE_ENTRADA');
  RequirePositiveNumber(O, 'VL_UNITARIO');
  RequirePositiveNumber(O, 'VL_MERCADORIA');
  RequirePositiveNumber(O, 'VL_CUSTO_INSUMO');
end;

procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  C: TFDConnection;
  HeaderQuery, ItemQuery: TFDQuery;
  Header: TJSONObject;
  Items: TJSONArray;
  ItemsValue, ItemValue: TJSONValue;
  Item: TJSONObject;
  Company, Branch, EntryCode, ItemCode, Attempt: Integer;
  Response: TJSONObject;
  ResponseItems: TJSONArray;
begin
  C := GDatabase.NewConnection;
  HeaderQuery := TFDQuery.Create(nil);
  ItemQuery := TFDQuery.Create(nil);
  ResponseItems := nil;
  try
    try
      C.Connected := True;
      HeaderQuery.Connection := C;
      ItemQuery.Connection := C;
      Header := JsonObject(Req);
      ValidateHeader(Header);
      ItemsValue := Header.GetValue('ITENS');
      if not (ItemsValue is TJSONArray) then
        raise EEstoqueEntradaApiError.Create(400, 'VALIDATION_ERROR', 'ITENS must be an array');
      Items := ItemsValue as TJSONArray;
      if Items.Count = 0 then
        raise EEstoqueEntradaApiError.Create(400, 'VALIDATION_ERROR', 'ITENS must contain at least one item');
      Company := RequiredInteger(Header, 'COD_EMPRESA');
      Branch := RequiredInteger(Header, 'COD_FILIAL', True);
      for Attempt := 1 to 3 do
      begin
        C.StartTransaction;
        try
          EntryCode := TApiCodeGenerator.NextCodeForCompanyBranch(C, 'ESTOQUE_ENTRADA', 'COD_ESTOQUE_ENTRADA', Company, Branch, 0);
          HeaderQuery.SQL.Text := InsertSql('ESTOQUE_ENTRADA', 'COD_EMPRESA,COD_FILIAL,COD_ESTOQUE_ENTRADA,' + C_HEADER_FIELDS.Replace('COD_EMPRESA,COD_FILIAL,', ''));
          HeaderQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
          HeaderQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
          HeaderQuery.ParamByName('COD_ESTOQUE_ENTRADA').AsInteger := EntryCode;
          BindFields(HeaderQuery, Header, C_HEADER_FIELDS);
          HeaderQuery.ExecSQL;
          ResponseItems := TJSONArray.Create;
          for ItemValue in Items do
          begin
            if not (ItemValue is TJSONObject) then
              raise EEstoqueEntradaApiError.Create(400, 'VALIDATION_ERROR', 'Each ITENS entry must be an object');
            Item := ItemValue as TJSONObject;
            ValidateItem(Item);
            ItemCode := TApiCodeGenerator.NextCodeForCompanyBranch(C, 'ESTOQUE_ENTRADA_ITEM', 'COD_ESTOQUE_ENTRADA_ITEM', Company, Branch, EntryCode);
            ItemQuery.SQL.Text := InsertSql('ESTOQUE_ENTRADA_ITEM',
              'COD_EMPRESA,COD_FILIAL,COD_ESTOQUE_ENTRADA,COD_ESTOQUE_ENTRADA_ITEM,DATA,' + C_ITEM_FIELDS);
            ItemQuery.ParamByName('COD_EMPRESA').AsInteger := Company;
            ItemQuery.ParamByName('COD_FILIAL').AsInteger := Branch;
            ItemQuery.ParamByName('COD_ESTOQUE_ENTRADA').AsInteger := EntryCode;
            ItemQuery.ParamByName('COD_ESTOQUE_ENTRADA_ITEM').AsInteger := ItemCode;
            ItemQuery.ParamByName('DATA').AsString := JsonValue(Header, 'DATA').Value;
            BindFields(ItemQuery, Item, C_ITEM_FIELDS);
            ItemQuery.ExecSQL;
            ResponseItems.AddElement(TJSONObject.Create
              .AddPair('COD_ESTOQUE_ENTRADA_ITEM', TJSONNumber.Create(ItemCode)));
          end;
          C.Commit;
          Response := TJSONObject.Create;
          Response.AddPair('COD_EMPRESA', TJSONNumber.Create(Company));
          Response.AddPair('COD_FILIAL', TJSONNumber.Create(Branch));
          Response.AddPair('COD_ESTOQUE_ENTRADA', TJSONNumber.Create(EntryCode));
          Response.AddPair('ITENS', ResponseItems);
          ResponseItems := nil;
          Res.ContentType('application/json').Status(201).Send(Response);
          Exit;
        except
          on E: EFDDBEngineException do
          begin
            if C.InTransaction then C.Rollback;
            ResponseItems.Free;
            ResponseItems := nil;
            if TApiCodeGenerator.IsUniqueKeyViolation(E) and (Attempt < 3) then
              Continue;
            raise;
          end;
          else
          begin
            if C.InTransaction then C.Rollback;
            ResponseItems.Free;
            ResponseItems := nil;
            raise;
          end;
        end;
      end;
    except
      on E: EEstoqueEntradaApiError do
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
    ResponseItems.Free;
    ItemQuery.Free;
    HeaderQuery.Free;
    C.Free;
  end;
end;

procedure RegisterEstoqueEntradaRoutes(AConfig: TApiConfig; ADatabase: TApiDatabase);
begin
  GConfig := AConfig;
  GDatabase := ADatabase;
  THorse.Post('/api/v1/estoque/entradas', Criar);
end;

end.
