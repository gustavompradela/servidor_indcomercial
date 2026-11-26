unit UnidadeMedidaRepository;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Core.Connection, Core.QueryBuilder, Core.RepositoryIntf, Core.BaseRepository, Core.JsonHelpers;

type
  TUnidadeMedidaRepository = class(TBaseRepository, IRepository<string>)
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorId(const AId: string): TDataSet;
    function Inserir(const AJson: TJSONObject): TDataSet;
    function Atualizar(const AId: string; const AJson: TJSONObject): Boolean;
    function Excluir(const AId: string): Boolean;
    function Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
  end;

implementation

uses
  DataSet.Serialize, Core.Helpers;

function TUnidadeMedidaRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT COD_UNIDADE_MEDIDA, NOME, COD_IBGE, NOME_IBGE, TIPO_UNIDADE, PERMITE_DECIMAL, CODIGO, COD_UNIDADE_NF, UNIDADE, COD_FISCAL, QUANTIDADE',
    'UNIDADE_MEDIDA');
  try
    if ContainsKeyCI(AParams, 'NOME') then
      LBuilder.AndWhereLike('UPPER(NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME'));
    if ContainsKeyCI(AParams, 'COD_UNIDADE_MEDIDA') then
      LBuilder.AndWhereLike('UPPER(COD_UNIDADE_MEDIDA) LIKE :COD', 'COD', GetValueCI(AParams, 'COD_UNIDADE_MEDIDA'));
    if ContainsKeyCI(AParams, 'TIPO_UNIDADE') then
      LBuilder.AndWhere('TIPO_UNIDADE = :TIPO', 'TIPO', StrToIntDef(GetValueCI(AParams, 'TIPO_UNIDADE'), 0));
    LBuilder.OrderBy('COD_UNIDADE_MEDIDA');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TUnidadeMedidaRepository.ObterPorId(const AId: string): TDataSet;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COD_UNIDADE_MEDIDA, NOME, COD_IBGE, NOME_IBGE, TIPO_UNIDADE, PERMITE_DECIMAL, CODIGO, COD_UNIDADE_NF, UNIDADE, COD_FISCAL, QUANTIDADE FROM UNIDADE_MEDIDA WHERE COD_UNIDADE_MEDIDA = :ID';
    LQry.ParamByName('ID').AsString := AId;
    LQry.Open;
    Result := LQry;
  except
    LQry.Free;
    raise;
  end;
end;

function TUnidadeMedidaRepository.Inserir(const AJson: TJSONObject): TDataSet;
var
  LQry: TFDQuery;
  LId: string;
begin
  LId := JsonStr(AJson, 'COD_UNIDADE_MEDIDA');
  if LId.Trim.IsEmpty then
  begin
    Result := nil;
    Exit;
  end;
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'INSERT INTO UNIDADE_MEDIDA (COD_UNIDADE_MEDIDA, NOME, COD_IBGE, NOME_IBGE, TIPO_UNIDADE, PERMITE_DECIMAL, CODIGO, COD_UNIDADE_NF, UNIDADE, COD_FISCAL, QUANTIDADE) VALUES (:ID, :NOME, :IBGE, :NOME_IBGE, :TIPO, :DEC, :COD, :NF, :UN, :FISCAL, :QTD)';
    LQry.ParamByName('ID').AsString := LId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('IBGE').AsString := JsonStr(AJson, 'COD_IBGE');
    LQry.ParamByName('NOME_IBGE').AsString := JsonStr(AJson, 'NOME_IBGE');
    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'TIPO_UNIDADE');
    LQry.ParamByName('DEC').AsInteger := JsonInt(AJson, 'PERMITE_DECIMAL');
    LQry.ParamByName('COD').AsInteger := JsonInt(AJson, 'CODIGO');
    LQry.ParamByName('NF').AsString := JsonStr(AJson, 'COD_UNIDADE_NF');
    LQry.ParamByName('UN').AsString := JsonStr(AJson, 'UNIDADE');
    LQry.ParamByName('FISCAL').AsString := JsonStr(AJson, 'COD_FISCAL');
    LQry.ParamByName('QTD').AsFloat := JsonFloat(AJson, 'QUANTIDADE');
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

function TUnidadeMedidaRepository.Atualizar(const AId: string; const AJson: TJSONObject): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'UPDATE UNIDADE_MEDIDA SET NOME = :NOME, COD_IBGE = :IBGE, NOME_IBGE = :NOME_IBGE, TIPO_UNIDADE = :TIPO, PERMITE_DECIMAL = :DEC, CODIGO = :COD, COD_UNIDADE_NF = :NF, UNIDADE = :UN, COD_FISCAL = :FISCAL, QUANTIDADE = :QTD WHERE COD_UNIDADE_MEDIDA = :ID';
    LQry.ParamByName('ID').AsString := AId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('IBGE').AsString := JsonStr(AJson, 'COD_IBGE');
    LQry.ParamByName('NOME_IBGE').AsString := JsonStr(AJson, 'NOME_IBGE');
    LQry.ParamByName('TIPO').AsInteger := JsonInt(AJson, 'TIPO_UNIDADE');
    LQry.ParamByName('DEC').AsInteger := JsonInt(AJson, 'PERMITE_DECIMAL');
    LQry.ParamByName('COD').AsInteger := JsonInt(AJson, 'CODIGO');
    LQry.ParamByName('NF').AsString := JsonStr(AJson, 'COD_UNIDADE_NF');
    LQry.ParamByName('UN').AsString := JsonStr(AJson, 'UNIDADE');
    LQry.ParamByName('FISCAL').AsString := JsonStr(AJson, 'COD_FISCAL');
    LQry.ParamByName('QTD').AsFloat := JsonFloat(AJson, 'QUANTIDADE');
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

function TUnidadeMedidaRepository.Excluir(const AId: string): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'DELETE FROM UNIDADE_MEDIDA WHERE COD_UNIDADE_MEDIDA = :ID';
    LQry.ParamByName('ID').AsString := AId;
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

function TUnidadeMedidaRepository.Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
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
    if JsonStr(AJson, 'COD_UNIDADE_MEDIDA').Trim.IsEmpty then
      LErros.Add('COD_UNIDADE_MEDIDA e obrigatorio');
    AErros := LErros.ToArray;
    Result := LErros.Count = 0;
  finally
    LErros.Free;
  end;
end;

end.
