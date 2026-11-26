unit InventarioRepository;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections, System.DateUtils,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Core.Connection, Core.QueryBuilder, Core.BaseRepository, Core.JsonHelpers;

type
  TInventarioRepository = class(TBaseRepository)
  private
    function GetNextId(const ACodEmpresa, ACodFilial: Integer): Integer;
    function GetNextItemId(const ACodEmpresa, ACodFilial, ACodRecontagem: Integer): Integer;
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function Gravar(const AJson: TJSONObject): TJSONObject;
    function ObterPorId(const ACodEmpresa, ACodFilial, AId: Integer): TJSONObject;
  end;

implementation

uses
  DataSet.Serialize, Core.Helpers;

function TInventarioRepository.GetNextId(const ACodEmpresa, ACodFilial: Integer): Integer;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_ESTOQUE_RECONTAGEM), 0) + 1 FROM ESTOQUE_RECONTAGEM'+
    ' WHERE COD_EMPRESA = :COD_EMPRESA AND COD_FILIAL = :COD_FILIAL';
    LQry.ParamByName('COD_EMPRESA').AsInteger := ACodEmpresa;
    LQry.ParamByName('COD_FILIAL').AsInteger := ACodFilial;
    LQry.Open;
    Result := LQry.Fields[0].AsInteger;
  finally
    LQry.Free;
  end;
end;

function TInventarioRepository.GetNextItemId(const ACodEmpresa, ACodFilial, ACodRecontagem: Integer): Integer;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_ESTOQUE_RECONTAGEM_ITEM), 0) + 1 FROM ESTOQUE_RECONTAGEM_ITEM WHERE COD_EMPRESA = :COD_EMPRESA AND COD_FILIAL = :COD_FILIAL AND COD_ESTOQUE_RECONTAGEM = :COD_ESTOQUE_RECONTAGEM';
    LQry.ParamByName('COD_EMPRESA').AsInteger := ACodEmpresa;
    LQry.ParamByName('COD_FILIAL').AsInteger := ACodFilial;
    LQry.ParamByName('COD_ESTOQUE_RECONTAGEM').AsInteger := ACodRecontagem;
    LQry.Open;
    Result := LQry.Fields[0].AsInteger;
  finally
    LQry.Free;
  end;
end;

function TInventarioRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT COD_EMPRESA, COD_FILIAL, COD_ESTOQUE_RECONTAGEM, COD_ALMOXARIFADO, ' +
    'DATA, TIPO, DT_CORRECAO, OBSERVACAO, DT_FINALIZACAO, ' +
    'HORA_FINALIZACAO, COD_USUARIO_FINALIZACAO, SITUACAO',
    'ESTOQUE_RECONTAGEM');
  try
    if ContainsKeyCI(AParams, 'COD_EMPRESA') then
      LBuilder.AndWhere('COD_EMPRESA = :COD_EMPRESA', 'COD_EMPRESA', StrToIntDef(GetValueCI(AParams, 'COD_EMPRESA'), 0));
    if ContainsKeyCI(AParams, 'COD_FILIAL') then
      LBuilder.AndWhere('COD_FILIAL = :COD_FILIAL', 'COD_FILIAL', StrToIntDef(GetValueCI(AParams, 'COD_FILIAL'), 0));
    if ContainsKeyCI(AParams, 'SITUACAO') then
      LBuilder.AndWhere('SITUACAO = :SITUACAO', 'SITUACAO', StrToIntDef(GetValueCI(AParams, 'SITUACAO'), 0));
    LBuilder.OrderBy('COD_EMPRESA, COD_FILIAL, COD_ESTOQUE_RECONTAGEM');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TInventarioRepository.Gravar(const AJson: TJSONObject): TJSONObject;
var
  LQry: TFDQuery;
  LItens: TJSONArray;
  LItem: TJSONValue;
  LItemObj: TJSONObject;
  LCodEmpresa, LCodFilial, LCodRecontagem, LCodItem: Integer;
  LResult: TJSONObject;
begin
  LCodEmpresa := JsonInt(AJson, 'cod_empresa');
  LCodFilial := JsonInt(AJson, 'cod_filial');

  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LCodRecontagem := GetNextId(LCodEmpresa, LCodFilial);

    LQry.SQL.Text :=
      'INSERT INTO ESTOQUE_RECONTAGEM ' +
      '(COD_EMPRESA, COD_FILIAL, COD_ESTOQUE_RECONTAGEM, COD_ALMOXARIFADO, ' +
      'DATA, TIPO, DT_CORRECAO, OBSERVACAO, DT_FINALIZACAO, ' +
      'HORA_FINALIZACAO, COD_USUARIO_FINALIZACAO, SITUACAO) ' +
      'VALUES ' +
      '(:COD_EMPRESA, :COD_FILIAL, :COD_ESTOQUE_RECONTAGEM, :COD_ALMOXARIFADO, ' +
      ':DATA, :TIPO, :DT_CORRECAO, :OBSERVACAO, :DT_FINALIZACAO, ' +
      ':HORA_FINALIZACAO, :COD_USUARIO_FINALIZACAO, :SITUACAO)';

    LQry.ParamByName('COD_EMPRESA').AsInteger := LCodEmpresa;
    LQry.ParamByName('COD_FILIAL').AsInteger := LCodFilial;
    LQry.ParamByName('COD_ESTOQUE_RECONTAGEM').AsInteger := LCodRecontagem;
    LQry.ParamByName('COD_ALMOXARIFADO').AsInteger := JsonInt(AJson, 'cod_almoxarifado');

    if IsNotNull(AJson, 'data') then
      LQry.ParamByName('DATA').AsDateTime := ISO8601ToDate(JsonStr(AJson, 'data'))
    else
      LQry.ParamByName('DATA').Clear;

    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'tipo');

    if IsNotNull(AJson, 'dt_correcao') then
      LQry.ParamByName('DT_CORRECAO').AsDateTime := ISO8601ToDate(JsonStr(AJson, 'dt_correcao'))
    else
      LQry.ParamByName('DT_CORRECAO').Clear;

    LQry.ParamByName('OBSERVACAO').AsString := JsonStr(AJson, 'observacao');

    if IsNotNull(AJson, 'dt_finalizacao') then
      LQry.ParamByName('DT_FINALIZACAO').AsDateTime := ISO8601ToDate(JsonStr(AJson, 'dt_finalizacao'))
    else
      LQry.ParamByName('DT_FINALIZACAO').Clear;

    if IsNotNull(AJson, 'hora_finalizacao') then
      LQry.ParamByName('HORA_FINALIZACAO').AsDateTime := ISO8601ToDate(JsonStr(AJson, 'hora_finalizacao'))
    else
      LQry.ParamByName('HORA_FINALIZACAO').Clear;

    if IsNotNull(AJson, 'cod_usuario_finalizacao') then
      LQry.ParamByName('COD_USUARIO_FINALIZACAO').AsInteger := JsonInt(AJson, 'cod_usuario_finalizacao')
    else
      LQry.ParamByName('COD_USUARIO_FINALIZACAO').Clear;

    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'situacao');

    LItens := nil;
    if AJson.GetValue('itens') is TJSONArray then
      LItens := AJson.GetValue('itens') as TJSONArray;

    FConn.StartTransaction;
    try
      LQry.ExecSQL;

      if Assigned(LItens) then
      begin
        for LItem in LItens do
        begin
          LItemObj := LItem as TJSONObject;
          LCodItem := GetNextItemId(LCodEmpresa, LCodFilial, LCodRecontagem);

          LQry.SQL.Text :=
            'INSERT INTO ESTOQUE_RECONTAGEM_ITEM ' +
            '(COD_ESTOQUE_RECONTAGEM_ITEM, COD_EMPRESA, COD_FILIAL, ' +
            'COD_ESTOQUE_RECONTAGEM, COD_PRODUTO, COD_UNIDADE_ENTRADA, ' +
            'COD_ALMOXARIFADO, QUANTIDADE, PRECO_COMPRA, TIPO_CONVERSAO, ' +
            'CONVERSAO, QUANTIDADE_ENTRADA) ' +
            'VALUES ' +
            '(:COD_ESTOQUE_RECONTAGEM_ITEM, :COD_EMPRESA, :COD_FILIAL, ' +
            ':COD_ESTOQUE_RECONTAGEM, :COD_PRODUTO, :COD_UNIDADE_ENTRADA, ' +
            ':COD_ALMOXARIFADO, :QUANTIDADE, :PRECO_COMPRA, :TIPO_CONVERSAO, ' +
            ':CONVERSAO, :QUANTIDADE_ENTRADA)';

          LQry.ParamByName('COD_ESTOQUE_RECONTAGEM_ITEM').AsInteger := LCodItem;
          LQry.ParamByName('COD_EMPRESA').AsInteger := LCodEmpresa;
          LQry.ParamByName('COD_FILIAL').AsInteger := LCodFilial;
          LQry.ParamByName('COD_ESTOQUE_RECONTAGEM').AsInteger := LCodRecontagem;
          LQry.ParamByName('COD_PRODUTO').AsInteger := JsonInt(LItemObj, 'cod_produto');
          LQry.ParamByName('COD_UNIDADE_ENTRADA').AsString := JsonStr(LItemObj, 'cod_unidade_entrada');
          LQry.ParamByName('COD_ALMOXARIFADO').AsInteger := JsonInt(LItemObj, 'cod_almoxarifado');
          LQry.ParamByName('QUANTIDADE').AsFloat := JsonFloat(LItemObj, 'quantidade');
          LQry.ParamByName('PRECO_COMPRA').AsFloat := JsonFloat(LItemObj, 'preco_compra');
          LQry.ParamByName('TIPO_CONVERSAO').AsString := JsonStr(LItemObj, 'tipo_conversao');
          LQry.ParamByName('CONVERSAO').AsFloat := JsonFloat(LItemObj, 'conversao');
          LQry.ParamByName('QUANTIDADE_ENTRADA').AsFloat := JsonFloat(LItemObj, 'quantidade_entrada');
          LQry.ExecSQL;
        end;
      end;

      FConn.Commit;
    except
      FConn.Rollback;
      raise;
    end;

    LQry.SQL.Text := 'SELECT * FROM ESTOQUE_RECONTAGEM WHERE COD_EMPRESA = :COD_EMPRESA AND COD_FILIAL = :COD_FILIAL AND COD_ESTOQUE_RECONTAGEM = :COD_ESTOQUE_RECONTAGEM';
    LQry.ParamByName('COD_EMPRESA').AsInteger := LCodEmpresa;
    LQry.ParamByName('COD_FILIAL').AsInteger := LCodFilial;
    LQry.ParamByName('COD_ESTOQUE_RECONTAGEM').AsInteger := LCodRecontagem;
    LQry.Open;

    LResult := LQry.ToJSONObject();
    LResult.AddPair('itens', TJSONArray.Create);
    Result := LResult;
  finally
    LQry.Free;
  end;
end;

function TInventarioRepository.ObterPorId(const ACodEmpresa, ACodFilial, AId: Integer): TJSONObject;
var
  LQry: TFDQuery;
  LQryItens: TFDQuery;
  LResult: TJSONObject;
begin
  Result := nil;

  LQry := TFDQuery.Create(nil);
  LQryItens := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQryItens.Connection := FConn;

    LQry.SQL.Text := 'SELECT * FROM ESTOQUE_RECONTAGEM WHERE COD_EMPRESA = :COD_EMPRESA'+
      ' AND COD_FILIAL = :COD_FILIAL AND COD_ESTOQUE_RECONTAGEM = :COD_ESTOQUE_RECONTAGEM';
    LQry.ParamByName('COD_EMPRESA').AsInteger := ACodEmpresa;
    LQry.ParamByName('COD_FILIAL').AsInteger := ACodFilial;
    LQry.ParamByName('COD_ESTOQUE_RECONTAGEM').AsInteger := AId;
    LQry.Open;

    if LQry.IsEmpty then
      Exit(nil);

    LResult := LQry.ToJSONObject();

    LQryItens.SQL.Text :=
      'SELECT ERI.COD_EMPRESA, ERI.COD_FILIAL, ERI.COD_ESTOQUE_RECONTAGEM,'+
      'ERI.COD_ESTOQUE_RECONTAGEM_ITEM, ERI.COD_PRODUTO, ERI.COD_ALMOXARIFADO,'+
      '(ERI.QUANTIDADE+0) AS QUANTIDADE, P.COD_BARRAS, P.NOME AS PRODUTO, P.COD_UNIDADE_SAIDA,'+
      '(ERI.QUANTIDADE_ENTRADA+0) AS QUANTIDADE_ENTRADA, ERI.COD_UNIDADE_ENTRADA,'+
      'ERI.TIPO_CONVERSAO, (ERI.CONVERSAO+0) AS CONVERSAO, (ERI.PRECO_COMPRA+0) AS PRECO_COMPRA,'+
      'P.COD_REFERENCIA, GN.NCM FROM ESTOQUE_RECONTAGEM_ITEM ERI '+
      'INNER JOIN PRODUTO P ON P.COD_PRODUTO = ERI.COD_PRODUTO '+
      'LEFT JOIN GRUPO_NCM GN ON GN.COD_GRUPO_NCM = P.COD_GRUPO_NCM '+
      'WHERE ERI.COD_EMPRESA = :COD_EMPRESA AND ERI.COD_FILIAL = :COD_FILIAL '+
      'AND ERI.COD_ESTOQUE_RECONTAGEM = :COD_ESTOQUE_RECONTAGEM '+
      'ORDER BY ERI.COD_ESTOQUE_RECONTAGEM_ITEM';
    LQryItens.ParamByName('COD_EMPRESA').AsInteger := ACodEmpresa;
    LQryItens.ParamByName('COD_FILIAL').AsInteger := ACodFilial;
    LQryItens.ParamByName('COD_ESTOQUE_RECONTAGEM').AsInteger := AId;
    LQryItens.Open;

    LResult.AddPair('itens', LQryItens.ToJSONArray());
    Result := LResult;
  finally
    LQryItens.Free;
    LQry.Free;
  end;
end;

end.
