unit MarcaRepository;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param, Core.Connection, Core.QueryBuilder,
  Core.RepositoryIntf, Core.BaseRepository, Core.JsonHelpers;

type
  TMarcaRepository = class(TBaseRepository, IRepository<Int64>)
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

function TMarcaRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create('SELECT COD_MARCA, NOME, ATUALIZAR', 'MARCA');
  try
    if ContainsKeyCI(AParams, 'COD_MARCA') then
      LBuilder.AndWhere('COD_MARCA = :COD_MARCA', 'COD_MARCA', StrToInt64Def(GetValueCI(AParams, 'COD_MARCA'), 0));
    if ContainsKeyCI(AParams, 'NOME') then
      LBuilder.AndWhereLike('UPPER(NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME'));
    LBuilder.OrderBy('COD_MARCA');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TMarcaRepository.ObterPorId(const AId: Int64): TDataSet;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COD_MARCA, NOME, ATUALIZAR FROM MARCA WHERE COD_MARCA = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.Open;
    Result := LQry;
  except
    LQry.Free;
    raise;
  end;
end;

function TMarcaRepository.Inserir(const AJson: TJSONObject): TDataSet;
var
  LQry: TFDQuery;
  LId: Int64;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_MARCA), 0) + 1 FROM MARCA';
    LQry.Open;
    LId := LQry.Fields[0].AsLargeInt;

    LQry.SQL.Text := 'INSERT INTO MARCA (COD_MARCA, NOME, ATUALIZAR) VALUES (:ID, :NOME, 1)';
    LQry.ParamByName('ID').AsLargeInt := LId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');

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

function TMarcaRepository.Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'UPDATE MARCA SET NOME = :NOME WHERE COD_MARCA = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');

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

function TMarcaRepository.Excluir(const AId: Int64): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'DELETE FROM MARCA WHERE COD_MARCA = :ID';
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

function TMarcaRepository.Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
var
  LErros: TList<string>;
begin
  LErros := TList<string>.Create;
  try
    if not Assigned(AJson) then begin LErros.Add('Body e obrigatorio'); AErros := LErros.ToArray; Exit(False); end;
    if JsonStr(AJson, 'NOME').Trim.IsEmpty then LErros.Add('NOME e obrigatorio');
    AErros := LErros.ToArray;
    Result := LErros.Count = 0;
  finally
    LErros.Free;
  end;
end;

end.
