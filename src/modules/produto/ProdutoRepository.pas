unit ProdutoRepository;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Core.Connection, Core.QueryBuilder, Core.RepositoryIntf, Core.BaseRepository, Core.JsonHelpers;

type
  TProdutoRepository = class(TBaseRepository, IRepository<Int64>)
  private
    FSelectBase: string;
    FFromBase: string;
    FJoinsBase: string;
  public
    constructor Create;
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorId(const AId: Int64): TDataSet;
    function Inserir(const AJson: TJSONObject): TDataSet;
    function Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
    function Excluir(const AId: Int64): Boolean;
    function Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
    function ObterUltimoId: Int64;
  end;

implementation

uses
  DataSet.Serialize, Core.Helpers;

{ TProdutoRepository }

constructor TProdutoRepository.Create;
begin
  inherited;
  FSelectBase :=
    'SELECT P.COD_PRODUTO, P.COD_GRUPO, P.COD_MARCA, P.COD_COR, P.NOME, ' +
    'P.COD_UNIDADE_ENTRADA, P.COD_UNIDADE_SAIDA, (P.CONVERSAO+0) AS CONVERSAO, ' +
    'P.TIPO_CONVERSAO, P.PRODUTO_BALANCA, P.SITUACAO, P.TIPO_PRODUTO, ' +
    'P.DT_SITUACAO, G.COD_EXIBICAO, G.NOME AS GRUPO, C.NOME AS COR, ' +
    'M.NOME AS MARCA, UE.NOME AS UNIDADE_ENTRADA, US.NOME AS UNIDADE_SAIDA, ' +
    'GG.COD_GRUPO AS COD_GRUPO_PAI, GG.NOME AS GRUPO_PAI, ' +
    'GG.COD_EXIBICAO AS COD_EXIBICAO_PAI, GNCM.NCM, P.COD_GRUPO_NCM, ' +
    'GNCM.NOME AS GRUPO_NCM, P.COD_UNIDADE_NF, UNF.NOME AS UNIDADE_NF, ' +
    'P.IMPRIMIR_TABELA_PRECO, (P.COMISSAO+0) AS COMISSAO, ' +
    '(P.MINIMO_FATURAMENTO+0) AS MINIMO_FATURAMENTO, P.USA_GRADE, P.COD_GRADE, ' +
    'P.USA_CARGA, P.COD_UNIDADE_CARGA, P.TIPO_CONVERSAO_CARGA, ' +
    'P.CONVERSAO_CARGA, UNC.NOME AS UNIDADE_CARGA, ' +
    '(P.COMISSAO_ABAIXO+0) AS COMISSAO_ABAIXO, P.OBSERVACAO, P.ATUALIZAR, ' +
    'P.COD_GRUPO_CEST, GC.CEST, GC.NOME AS GRUPO_CEST, P.COD_BARRAS, ' +
    'P.EXIBIR_VENDA, P.EXIBIR_PONTO_VENDA, P.EXIBIR_FORCA_VENDA';
  FFromBase := 'PRODUTO P';
  FJoinsBase :=
    'LEFT JOIN GRUPO G ON G.COD_GRUPO = P.COD_GRUPO ' +
    'LEFT JOIN MARCA M ON M.COD_MARCA = P.COD_MARCA ' +
    'LEFT JOIN COR C ON C.COD_COR = P.COD_COR ' +
    'LEFT JOIN UNIDADE_MEDIDA UE ON UE.COD_UNIDADE_MEDIDA = P.COD_UNIDADE_ENTRADA ' +
    'LEFT JOIN UNIDADE_MEDIDA US ON US.COD_UNIDADE_MEDIDA = P.COD_UNIDADE_SAIDA ' +
    'LEFT JOIN GRUPO GG ON GG.COD_GRUPO = P.COD_GRUPO ' +
    'LEFT JOIN GRUPO_NCM GNCM ON GNCM.COD_GRUPO_NCM = P.COD_GRUPO_NCM ' +
    'LEFT JOIN UNIDADE_MEDIDA UNF ON UNF.COD_UNIDADE_MEDIDA = P.COD_UNIDADE_NF ' +
    'LEFT JOIN UNIDADE_MEDIDA UNC ON UNC.COD_UNIDADE_MEDIDA = P.COD_UNIDADE_CARGA ' +
    'LEFT JOIN GRUPO_CEST GC ON GC.COD_GRUPO_CEST = P.COD_GRUPO_CEST';
end;

function TProdutoRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(FSelectBase, FFromBase);
  try
    LBuilder.Join(FJoinsBase);

    if ContainsKeyCI(AParams, 'NOME') then
      LBuilder.AndWhereLike('UPPER(P.NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME'));
    if ContainsKeyCI(AParams, 'COD_BARRAS') then
      LBuilder.AndWhereEquals('P.COD_BARRAS = :COD_BARRAS', 'COD_BARRAS', GetValueCI(AParams, 'COD_BARRAS'));
    if ContainsKeyCI(AParams, 'COD_PRODUTO') then
      LBuilder.AndWhereEquals('P.COD_PRODUTO = :COD_PRODUTO', 'COD_PRODUTO', GetValueCI(AParams, 'COD_PRODUTO'));
    if ContainsKeyCI(AParams, 'TIPO_PRODUTO') then
      LBuilder.AndWhereEquals('P.TIPO_PRODUTO = :TIPO_PRODUTO', 'TIPO_PRODUTO', GetValueCI(AParams, 'TIPO_PRODUTO'));
    if ContainsKeyCI(AParams, 'SITUACAO') then
      LBuilder.AndWhereEquals('P.SITUACAO = :SITUACAO', 'SITUACAO', GetValueCI(AParams, 'SITUACAO'));

    LBuilder.OrderBy('P.COD_PRODUTO');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TProdutoRepository.ObterPorId(const AId: Int64): TDataSet;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := FSelectBase + ' FROM ' + FFromBase + ' ' + FJoinsBase +
      ' WHERE P.COD_PRODUTO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.Open;
    Result := LQry;
  except
    LQry.Free;
    raise;
  end;
end;

function TProdutoRepository.Inserir(const AJson: TJSONObject): TDataSet;
var
  LQry: TFDQuery;
  LId: Int64;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LId := JsonInt(AJson, 'COD_PRODUTO');
    if LId <= 0 then
    begin
      LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_PRODUTO), 0) + 1 FROM PRODUTO';
      LQry.Open;
      LId := LQry.Fields[0].AsLargeInt;
    end;

    LQry.SQL.Text :=
      'INSERT INTO PRODUTO (COD_PRODUTO, NOME, COD_GRUPO, COD_MARCA, ' +
      'COD_UNIDADE_ENTRADA, COD_UNIDADE_SAIDA, SITUACAO, TIPO_PRODUTO, ' +
      'EXIBIR_VENDA, PRODUTO_BALANCA, ATUALIZAR) ' +
      'VALUES (:ID, :NOME, :GRUPO, :MARCA, :UNID_ENT, :UNID_SAI, ' +
      ':SITUACAO, :TIPO, :EXIBIR, :BALANCA, 1)';

    LQry.ParamByName('ID').AsLargeInt := LId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('GRUPO').AsInteger := JsonInt(AJson, 'COD_GRUPO');
    LQry.ParamByName('MARCA').AsInteger := JsonInt(AJson, 'COD_MARCA');
    LQry.ParamByName('UNID_ENT').AsString := JsonStr(AJson, 'COD_UNIDADE_ENTRADA');
    LQry.ParamByName('UNID_SAI').AsString := JsonStr(AJson, 'COD_UNIDADE_SAIDA');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);
    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'TIPO_PRODUTO');
    LQry.ParamByName('EXIBIR').AsInteger := JsonInt(AJson, 'EXIBIR_VENDA', 1);
    LQry.ParamByName('BALANCA').AsString := JsonStr(AJson, 'PRODUTO_BALANCA', 'N');

    FConn.StartTransaction;
    try
      LQry.ExecSQL;
      FConn.Commit;
    except
      FConn.Rollback;
      raise;
    end;

    Result := ObterPorId(LId);
  except
    LQry.Free;
    raise;
  end;
end;

function TProdutoRepository.Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text :=
      'UPDATE PRODUTO SET NOME = :NOME, COD_GRUPO = :GRUPO, ' +
      'COD_MARCA = :MARCA, COD_UNIDADE_ENTRADA = :UNID_ENT, ' +
      'COD_UNIDADE_SAIDA = :UNID_SAI, SITUACAO = :SITUACAO, ' +
      'TIPO_PRODUTO = :TIPO, EXIBIR_VENDA = :EXIBIR, ' +
      'PRODUTO_BALANCA = :BALANCA WHERE COD_PRODUTO = :ID';

    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('GRUPO').AsInteger := JsonInt(AJson, 'COD_GRUPO');
    LQry.ParamByName('MARCA').AsInteger := JsonInt(AJson, 'COD_MARCA');
    LQry.ParamByName('UNID_ENT').AsString := JsonStr(AJson, 'COD_UNIDADE_ENTRADA');
    LQry.ParamByName('UNID_SAI').AsString := JsonStr(AJson, 'COD_UNIDADE_SAIDA');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);
    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'TIPO_PRODUTO');
    LQry.ParamByName('EXIBIR').AsInteger := JsonInt(AJson, 'EXIBIR_VENDA', 1);
    LQry.ParamByName('BALANCA').AsString := JsonStr(AJson, 'PRODUTO_BALANCA', 'N');

    FConn.StartTransaction;
    try
      LQry.ExecSQL;
      FConn.Commit;
      Result := LQry.RowsAffected > 0;
    except
      FConn.Rollback;
      raise;
    end;
  finally
    LQry.Free;
  end;
end;

function TProdutoRepository.Excluir(const AId: Int64): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'DELETE FROM PRODUTO WHERE COD_PRODUTO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;

    FConn.StartTransaction;
    try
      LQry.ExecSQL;
      FConn.Commit;
      Result := LQry.RowsAffected > 0;
    except
      FConn.Rollback;
      raise;
    end;
  finally
    LQry.Free;
  end;
end;

function TProdutoRepository.Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
var
  LErros: TList<string>;
begin
  LErros := TList<string>.Create;
  try
    if not Assigned(AJson) then
    begin
      LErros.Add('Body e obrigatorio');
      AErros := LErros.ToArray;
      Exit(False);
    end;
    if JsonStr(AJson, 'NOME').Trim.IsEmpty then
      LErros.Add('NOME e obrigatorio');
    if JsonInt(AJson, 'COD_GRUPO') <= 0 then
      LErros.Add('COD_GRUPO e obrigatorio');
    if JsonInt(AJson, 'COD_MARCA') <= 0 then
      LErros.Add('COD_MARCA e obrigatorio');
    AErros := LErros.ToArray;
    Result := LErros.Count = 0;
  finally
    LErros.Free;
  end;
end;

function TProdutoRepository.ObterUltimoId: Int64;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_PRODUTO), 0) + 1 FROM PRODUTO';
    LQry.Open;
    Result := LQry.Fields[0].AsLargeInt;
  finally
    LQry.Free;
  end;
end;

end.
