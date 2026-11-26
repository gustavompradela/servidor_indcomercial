unit TabelaPrecoRepository;

interface

uses System.SysUtils, System.JSON, System.Generics.Collections, Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param, Core.Connection, Core.QueryBuilder, Core.RepositoryIntf, Core.BaseRepository, Core.JsonHelpers;

type
  TTabelaPrecoRepository = class(TBaseRepository, IRepository<Int64>)
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorId(const AId: Int64): TDataSet;
    function Inserir(const AJson: TJSONObject): TDataSet;
    function Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
    function Excluir(const AId: Int64): Boolean;
    function Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
  end;

implementation

uses DataSet.Serialize, Core.Helpers;

function TTabelaPrecoRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT TP.COD_EMPRESA, TP.COD_TABELA_PRECO, TP.COD_TABELA_PRECO_ORIGEM,'+
    ' TP.NOME, TP.COD_FILIAL, TP.TIPO_ATUALIZACAO, TP.PERCENTUAL_ATUALIZACAO, TP.TIPO, TP.ATUALIZAR,'+
    ' TP.SITUACAO, TP.EXPORTAR_FORCA_VENDA, TP.DESCONTO_MINIMO, TP.DESCONTO_MAXIMO, TP2.NOME AS TABELA_ORIGEM',
    'TABELA_PRECO TP');
  try
    LBuilder.Join('LEFT JOIN TABELA_PRECO TP2 ON TP2.COD_TABELA_PRECO = TP.COD_TABELA_PRECO_ORIGEM');
    if ContainsKeyCI(AParams, 'NOME') then LBuilder.AndWhereLike('UPPER(TP.NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME'));
    if ContainsKeyCI(AParams, 'COD_TABELA_PRECO') then LBuilder.AndWhereEquals('TP.COD_TABELA_PRECO = :COD_TABELA_PRECO', 'COD_TABELA_PRECO', GetValueCI(AParams, 'COD_TABELA_PRECO'));
    if ContainsKeyCI(AParams, 'COD_EMPRESA') then LBuilder.AndWhereEquals('TP.COD_EMPRESA = :COD_EMPRESA', 'COD_EMPRESA', GetValueCI(AParams, 'COD_EMPRESA'));
    if ContainsKeyCI(AParams, 'COD_FILIAL') then LBuilder.AndWhereEquals('TP.COD_FILIAL = :COD_FILIAL', 'COD_FILIAL', GetValueCI(AParams, 'COD_FILIAL'));
    if ContainsKeyCI(AParams, 'TIPO') then LBuilder.AndWhereEquals('TP.TIPO = :TIPO', 'TIPO', GetValueCI(AParams, 'TIPO'));
    if ContainsKeyCI(AParams, 'SITUACAO') then LBuilder.AndWhereEquals('TP.SITUACAO = :SITUACAO', 'SITUACAO', GetValueCI(AParams, 'SITUACAO'));
    LBuilder.OrderBy('TP.COD_TABELA_PRECO');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TTabelaPrecoRepository.ObterPorId(const AId: Int64): TDataSet;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT TP.COD_EMPRESA, TP.COD_TABELA_PRECO, TP.COD_TABELA_PRECO_ORIGEM, '+
      ' TP.NOME, TP.COD_FILIAL, TP.TIPO_ATUALIZACAO, TP.PERCENTUAL_ATUALIZACAO, TP.TIPO,'+
      ' TP.ATUALIZAR, TP.SITUACAO, TP.EXPORTAR_FORCA_VENDA, TP.DESCONTO_MINIMO,'+
      ' TP.DESCONTO_MAXIMO, TP2.NOME AS TABELA_ORIGEM FROM TABELA_PRECO TP'+
      ' LEFT JOIN TABELA_PRECO TP2 ON TP2.COD_TABELA_PRECO = TP.COD_TABELA_PRECO_ORIGEM'+
      ' WHERE TP.COD_TABELA_PRECO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.Open;
    Result := LQry;
  except LQry.Free; raise; end;
end;

function TTabelaPrecoRepository.Inserir(const AJson: TJSONObject): TDataSet;
var LQry: TFDQuery; LId: Int64;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_TABELA_PRECO), 0) + 1 FROM TABELA_PRECO';
    LQry.Open; LId := LQry.Fields[0].AsLargeInt;
    LQry.SQL.Text := 'INSERT INTO TABELA_PRECO (COD_EMPRESA, COD_TABELA_PRECO, NOME, COD_FILIAL,'+
    ' TIPO_ATUALIZACAO, PERCENTUAL_ATUALIZACAO, TIPO, SITUACAO, EXPORTAR_FORCA_VENDA, DESCONTO_MINIMO,'+
     ' DESCONTO_MAXIMO) VALUES (:COD_EMPRESA, :ID, :NOME, :COD_FILIAL, :TIPO_ATUALIZACAO, :PERCENTUAL_ATUALIZACAO, :TIPO, :SITUACAO, :EXPORTAR_FORCA_VENDA, :DESCONTO_MINIMO, :DESCONTO_MAXIMO)';
    LQry.ParamByName('COD_EMPRESA').AsInteger := JsonInt(AJson, 'COD_EMPRESA');
    LQry.ParamByName('ID').AsLargeInt := LId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('COD_FILIAL').AsInteger := JsonInt(AJson, 'COD_FILIAL');
    LQry.ParamByName('TIPO_ATUALIZACAO').AsInteger := JsonInt(AJson, 'TIPO_ATUALIZACAO');
    LQry.ParamByName('PERCENTUAL_ATUALIZACAO').AsFloat := JsonFloat(AJson, 'PERCENTUAL_ATUALIZACAO');
    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'TIPO');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);
    LQry.ParamByName('EXPORTAR_FORCA_VENDA').AsInteger := JsonInt(AJson, 'EXPORTAR_FORCA_VENDA');
    LQry.ParamByName('DESCONTO_MINIMO').AsFloat := JsonFloat(AJson, 'DESCONTO_MINIMO');
    LQry.ParamByName('DESCONTO_MAXIMO').AsFloat := JsonFloat(AJson, 'DESCONTO_MAXIMO');
    FConn.StartTransaction;
    try LQry.ExecSQL; FConn.Commit; except FConn.Rollback; raise; end;
    Result := ObterPorId(LId);
  except LQry.Free; raise; end;
end;

function TTabelaPrecoRepository.Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'UPDATE TABELA_PRECO SET NOME = :NOME, TIPO_ATUALIZACAO = :TIPO_ATUALIZACAO,'+
    ' PERCENTUAL_ATUALIZACAO = :PERCENTUAL_ATUALIZACAO, TIPO = :TIPO, SITUACAO = :SITUACAO,'+
    ' EXPORTAR_FORCA_VENDA = :EXPORTAR_FORCA_VENDA, DESCONTO_MINIMO = :DESCONTO_MINIMO, DESCONTO_MAXIMO = :DESCONTO_MAXIMO'+
    ' WHERE COD_TABELA_PRECO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('TIPO_ATUALIZACAO').AsInteger := JsonInt(AJson, 'TIPO_ATUALIZACAO');
    LQry.ParamByName('PERCENTUAL_ATUALIZACAO').AsFloat := JsonFloat(AJson, 'PERCENTUAL_ATUALIZACAO');
    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'TIPO');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);
    LQry.ParamByName('EXPORTAR_FORCA_VENDA').AsInteger := JsonInt(AJson, 'EXPORTAR_FORCA_VENDA');
    LQry.ParamByName('DESCONTO_MINIMO').AsFloat := JsonFloat(AJson, 'DESCONTO_MINIMO');
    LQry.ParamByName('DESCONTO_MAXIMO').AsFloat := JsonFloat(AJson, 'DESCONTO_MAXIMO');
    FConn.StartTransaction;
    try LQry.ExecSQL; FConn.Commit; Result := LQry.RowsAffected > 0; except FConn.Rollback; raise; end;
  finally LQry.Free; end;
end;

function TTabelaPrecoRepository.Excluir(const AId: Int64): Boolean;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'DELETE FROM TABELA_PRECO WHERE COD_TABELA_PRECO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    FConn.StartTransaction;
    try LQry.ExecSQL; FConn.Commit; Result := LQry.RowsAffected > 0; except FConn.Rollback; raise; end;
  finally LQry.Free; end;
end;

function TTabelaPrecoRepository.Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
var LErros: TList<string>;
begin
  LErros := TList<string>.Create;
  try
    if not Assigned(AJson) then begin LErros.Add('Body e obrigatorio'); AErros := LErros.ToArray; Exit(False); end;
    if JsonStr(AJson, 'NOME').Trim.IsEmpty then LErros.Add('NOME e obrigatorio');
    AErros := LErros.ToArray;
    Result := LErros.Count = 0;
  finally LErros.Free; end;
end;

end.
