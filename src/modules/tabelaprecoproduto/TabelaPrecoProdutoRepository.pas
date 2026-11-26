unit TabelaPrecoProdutoRepository;

interface

uses System.SysUtils, System.JSON, System.Generics.Collections, Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param, Core.Connection, Core.QueryBuilder, Core.BaseRepository, Core.JsonHelpers;

type
  TTabelaPrecoProdutoRepository = class(TBaseRepository)
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterProduto(const AIdTabela, AIdProduto: Int64): TDataSet;
  end;

implementation

uses DataSet.Serialize, Core.Helpers;

function TTabelaPrecoProdutoRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT TPI.COD_EMPRESA, TPI.COD_FILIAL, TPI.COD_TABELA_PRECO, TPI.COD_PRODUTO,'+
    ' TPI.PRECO_VISTA, TPI.PRECO_PRAZO, P.NOME AS PRODUTO, P.TIPO_PRODUTO, P.COD_GRUPO, P.COD_MARCA,'+
    ' M.NOME AS MARCA, G.NOME AS GRUPO, P.COD_UNIDADE_SAIDA, P.COD_BARRAS, GN.NCM, GC.CEST',
    'TABELA_PRECO_ITEM TPI');
  try
    LBuilder.Join('INNER JOIN PRODUTO P ON P.COD_PRODUTO = TPI.COD_PRODUTO');
    LBuilder.Join('LEFT JOIN MARCA M ON M.COD_MARCA = P.COD_MARCA');
    LBuilder.Join('LEFT JOIN GRUPO G ON G.COD_GRUPO = P.COD_GRUPO');
    LBuilder.Join('LEFT JOIN GRUPO_NCM GN ON GN.COD_GRUPO_NCM = P.COD_GRUPO_NCM');
    LBuilder.Join('LEFT JOIN GRUPO_CEST GC ON GC.COD_GRUPO_CEST = P.COD_GRUPO_CEST');

    if ContainsKeyCI(AParams, 'COD_TABELA_PRECO') then
      LBuilder.AndWhereEquals('TPI.COD_TABELA_PRECO = :COD_TABELA_PRECO', 'COD_TABELA_PRECO', GetValueCI(AParams, 'COD_TABELA_PRECO'));
    if ContainsKeyCI(AParams, 'COD_PRODUTO') then
      LBuilder.AndWhereEquals('TPI.COD_PRODUTO = :COD_PRODUTO', 'COD_PRODUTO', GetValueCI(AParams, 'COD_PRODUTO'));
    if ContainsKeyCI(AParams, 'NOME_PRODUTO') then
      LBuilder.AndWhereLike('UPPER(P.NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME_PRODUTO'));
    if ContainsKeyCI(AParams, 'COD_GRUPO') then
      LBuilder.AndWhereEquals('P.COD_GRUPO = :COD_GRUPO', 'COD_GRUPO', GetValueCI(AParams, 'COD_GRUPO'));
    if ContainsKeyCI(AParams, 'COD_MARCA') then
      LBuilder.AndWhereEquals('P.COD_MARCA = :COD_MARCA', 'COD_MARCA', GetValueCI(AParams, 'COD_MARCA'));
    if ContainsKeyCI(AParams, 'COD_EMPRESA') then
      LBuilder.AndWhereEquals('TPI.COD_EMPRESA = :COD_EMPRESA', 'COD_EMPRESA', GetValueCI(AParams, 'COD_EMPRESA'));
    if ContainsKeyCI(AParams, 'COD_FILIAL') then
      LBuilder.AndWhereEquals('TPI.COD_FILIAL = :COD_FILIAL', 'COD_FILIAL', GetValueCI(AParams, 'COD_FILIAL'));
    if ContainsKeyCI(AParams, 'COD_BARRAS') then
      LBuilder.AndWhereEquals('P.COD_BARRAS = :COD_BARRAS', 'COD_BARRAS', GetValueCI(AParams, 'COD_BARRAS'));

    LBuilder.OrderBy('P.NOME');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TTabelaPrecoProdutoRepository.ObterProduto(const AIdTabela, AIdProduto: Int64): TDataSet;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT TPI.COD_EMPRESA, TPI.COD_FILIAL, TPI.COD_TABELA_PRECO, TPI.COD_PRODUTO, TPI.PRECO_VISTA, TPI.PRECO_PRAZO, P.NOME AS PRODUTO, P.TIPO_PRODUTO, P.COD_GRUPO, P.COD_MARCA, M.NOME AS MARCA, G.NOME AS GRUPO, P.COD_UNIDADE_SAIDA, P.COD_BARRAS, P.NCM FROM TABELA_PRECO_ITEM TPI INNER JOIN PRODUTO P ON P.COD_PRODUTO = TPI.COD_PRODUTO LEFT JOIN MARCA M ON M.COD_MARCA = P.COD_MARCA LEFT JOIN GRUPO G ON G.COD_GRUPO = P.COD_GRUPO WHERE TPI.COD_TABELA_PRECO = :COD_TABELA_PRECO AND TPI.COD_PRODUTO = :COD_PRODUTO';
    LQry.ParamByName('COD_TABELA_PRECO').AsLargeInt := AIdTabela;
    LQry.ParamByName('COD_PRODUTO').AsLargeInt := AIdProduto;
    LQry.Open;
    Result := LQry;
  except LQry.Free; raise; end;
end;

end.
