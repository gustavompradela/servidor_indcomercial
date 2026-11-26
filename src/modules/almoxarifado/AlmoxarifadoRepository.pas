unit AlmoxarifadoRepository;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param, Core.Connection, Core.QueryBuilder,
  Core.RepositoryIntf, Core.BaseRepository, Core.JsonHelpers;

type
  TAlmoxarifadoRepository = class(TBaseRepository, IRepository<Int64>)
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorId(const AId: Int64): TDataSet;
    function Inserir(const AJson: TJSONObject): TDataSet;
    function Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
    function Excluir(const AId: Int64): Boolean;
    function Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
  end;

implementation

uses
  DataSet.Serialize, Core.Helpers;

function TAlmoxarifadoRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT COD_ALMOXARIFADO, NOME, LOCALIZACAO, SITUACAO', 'ALMOXARIFADO');
  try
    if ContainsKeyCI(AParams, 'COD_ALMOXARIFADO') then
      LBuilder.AndWhere('COD_ALMOXARIFADO = :COD_ALMOXARIFADO', 'COD_ALMOXARIFADO', StrToInt64Def(GetValueCI(AParams, 'COD_ALMOXARIFADO'), 0));
    if ContainsKeyCI(AParams, 'NOME') then
      LBuilder.AndWhereLike('UPPER(NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME'));
    if ContainsKeyCI(AParams, 'SITUACAO') then
      LBuilder.AndWhere('SITUACAO = :SITUACAO', 'SITUACAO', StrToIntDef(GetValueCI(AParams, 'SITUACAO'), 0));
    LBuilder.OrderBy('COD_ALMOXARIFADO');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TAlmoxarifadoRepository.ObterPorId(const AId: Int64): TDataSet;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COD_ALMOXARIFADO, NOME, LOCALIZACAO, SITUACAO FROM ALMOXARIFADO WHERE COD_ALMOXARIFADO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.Open;
    Result := LQry;
  except
    LQry.Free;
    raise;
  end;
end;

function TAlmoxarifadoRepository.Inserir(const AJson: TJSONObject): TDataSet;
var
  LQry: TFDQuery;
  LId: Int64;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LId := JsonInt(AJson, 'COD_ALMOXARIFADO');
    if LId <= 0 then
    begin
      LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_ALMOXARIFADO), 0) + 1 FROM ALMOXARIFADO';
      LQry.Open;
      LId := LQry.Fields[0].AsLargeInt;
    end;

    LQry.SQL.Text := 'INSERT INTO ALMOXARIFADO (COD_ALMOXARIFADO, NOME, LOCALIZACAO, SITUACAO) VALUES (:COD_ALMOXARIFADO, :NOME, :LOCAL, :SITUACAO)';
    LQry.ParamByName('COD_ALMOXARIFADO').AsLargeInt := LId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('LOCAL').AsString := JsonStr(AJson, 'LOCALIZACAO');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);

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

function TAlmoxarifadoRepository.Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'UPDATE ALMOXARIFADO SET NOME = :NOME, LOCALIZACAO = :LOCALIZACAO, SITUACAO = :SITUACAO WHERE COD_ALMOXARIFADO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    LQry.ParamByName('LOCALIZACAO').AsString := JsonStr(AJson, 'LOCALIZACAO');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);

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

function TAlmoxarifadoRepository.Excluir(const AId: Int64): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'DELETE FROM ALMOXARIFADO WHERE COD_ALMOXARIFADO = :ID';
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

function TAlmoxarifadoRepository.Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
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
    AErros := LErros.ToArray;
    Result := LErros.Count = 0;
  finally
    LErros.Free;
  end;
end;

end.
