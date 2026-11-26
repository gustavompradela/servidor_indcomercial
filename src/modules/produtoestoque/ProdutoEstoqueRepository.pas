unit ProdutoEstoqueRepository;

interface

uses System.SysUtils, System.JSON, System.Generics.Collections, Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param, Core.Connection, Core.QueryBuilder, Core.BaseRepository, Core.JsonHelpers;

type
  TProdutoEstoqueRepository = class(TBaseRepository)
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorProduto(const AId: Int64): TDataSet;
    function ObterPorProdutoEAlmoxarifado(const AIdProduto, ACodAlmoxarifado: Int64): TDataSet;
  end;

implementation

uses DataSet.Serialize, Core.Helpers;

function TProdutoEstoqueRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT PA.COD_PRODUTO, PA.COD_ALMOXARIFADO, (PA.ANTERIOR+0) AS ANTERIOR, (PA.ENTRADA+0) AS ENTRADA, (PA.SAIDA+0) AS SAIDA, (PA.COMPROMETIDO+0) AS COMPROMETIDO, (PA.ESTOQUE_MINIMO+0) AS ESTOQUE_MINIMO, (PA.ESTOQUE_MAXIMO+0) AS ESTOQUE_MAXIMO, (PA.SALDO+0) AS SALDO, (PA.SALDO_DISPONIVEL+0) AS SALDO_DISPONIVEL, P.NOME AS PRODUTO, P.COD_UNIDADE_SAIDA, P.COD_BARRAS, P.COD_MARCA, P.COD_GRUPO, M.NOME AS MARCA, G.NOME AS GRUPO, GN.NCM, GC.CEST',
    'PRODUTO_ALMOXARIFADO PA');
  try
    LBuilder.Join('INNER JOIN PRODUTO P ON P.COD_PRODUTO = PA.COD_PRODUTO');
    LBuilder.Join('LEFT JOIN MARCA M ON M.COD_MARCA = P.COD_MARCA');
    LBuilder.Join('LEFT JOIN GRUPO G ON G.COD_GRUPO = P.COD_GRUPO');
    LBuilder.Join('LEFT JOIN GRUPO_NCM GN ON GN.COD_GRUPO_NCM = P.COD_GRUPO_NCM');
    LBuilder.Join('LEFT JOIN GRUPO_CEST GC ON GC.COD_GRUPO_CEST = P.COD_GRUPO_CEST');

    if ContainsKeyCI(AParams, 'COD_ALMOXARIFADO') then LBuilder.AndWhereEquals('PA.COD_ALMOXARIFADO = :COD_ALMOXARIFADO', 'COD_ALMOXARIFADO', GetValueCI(AParams, 'COD_ALMOXARIFADO'));
    if ContainsKeyCI(AParams, 'NOME_PRODUTO') then LBuilder.AndWhereLike('UPPER(P.NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME_PRODUTO'));
    if ContainsKeyCI(AParams, 'COD_PRODUTO') then LBuilder.AndWhereEquals('PA.COD_PRODUTO = :COD_PRODUTO', 'COD_PRODUTO', GetValueCI(AParams, 'COD_PRODUTO'));
    if ContainsKeyCI(AParams, 'COD_GRUPO') then LBuilder.AndWhereEquals('P.COD_GRUPO = :GRUPO', 'GRUPO', GetValueCI(AParams, 'COD_GRUPO'));
    if ContainsKeyCI(AParams, 'COD_MARCA') then LBuilder.AndWhereEquals('P.COD_MARCA = :MARCA', 'MARCA', GetValueCI(AParams, 'COD_MARCA'));
    if ContainsKeyCI(AParams, 'COD_BARRAS') then LBuilder.AndWhereEquals('P.COD_BARRAS = :BARRAS', 'BARRAS', GetValueCI(AParams, 'COD_BARRAS'));

    LBuilder.OrderBy('P.NOME');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TProdutoEstoqueRepository.ObterPorProduto(const AId: Int64): TDataSet;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT PA.COD_PRODUTO, PA.COD_ALMOXARIFADO, (PA.ANTERIOR+0) AS ANTERIOR, (PA.ENTRADA+0) AS ENTRADA, (PA.SAIDA+0) AS SAIDA, (PA.COMPROMETIDO+0) AS COMPROMETIDO, (PA.ESTOQUE_MINIMO+0) AS ESTOQUE_MINIMO, (PA.ESTOQUE_MAXIMO+0) AS ESTOQUE_MAXIMO, (PA.SALDO+0) AS SALDO, (PA.SALDO_DISPONIVEL+0) AS SALDO_DISPONIVEL, P.NOME AS PRODUTO, P.COD_UNIDADE_SAIDA, P.COD_BARRAS, P.COD_MARCA, P.COD_GRUPO, M.NOME AS MARCA, G.NOME AS GRUPO FROM PRODUTO_ALMOXARIFADO PA INNER JOIN PRODUTO P ON P.COD_PRODUTO = PA.COD_PRODUTO LEFT JOIN MARCA M ON M.COD_MARCA = P.COD_MARCA LEFT JOIN GRUPO G ON G.COD_GRUPO = P.COD_GRUPO WHERE PA.COD_PRODUTO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.Open;
    Result := LQry;
  except LQry.Free; raise; end;
end;

function TProdutoEstoqueRepository.ObterPorProdutoEAlmoxarifado(const AIdProduto, ACodAlmoxarifado: Int64): TDataSet;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT PA.COD_PRODUTO, PA.COD_ALMOXARIFADO, (PA.ANTERIOR+0) AS ANTERIOR, (PA.ENTRADA+0) AS ENTRADA, (PA.SAIDA+0) AS SAIDA, (PA.COMPROMETIDO+0) AS COMPROMETIDO, (PA.ESTOQUE_MINIMO+0) AS ESTOQUE_MINIMO, (PA.ESTOQUE_MAXIMO+0) AS ESTOQUE_MAXIMO, (PA.SALDO+0) AS SALDO, (PA.SALDO_DISPONIVEL+0) AS SALDO_DISPONIVEL, P.NOME AS PRODUTO FROM PRODUTO_ALMOXARIFADO PA INNER JOIN PRODUTO P ON P.COD_PRODUTO = PA.COD_PRODUTO WHERE PA.COD_PRODUTO = :COD_PRODUTO AND PA.COD_ALMOXARIFADO = :COD_ALMOXARIFADO';
    LQry.ParamByName('COD_PRODUTO').AsLargeInt := AIdProduto;
    LQry.ParamByName('COD_ALMOXARIFADO').AsLargeInt := ACodAlmoxarifado;
    LQry.Open;
    Result := LQry;
  except LQry.Free; raise; end;
end;

end.
