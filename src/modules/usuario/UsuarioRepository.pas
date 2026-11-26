unit UsuarioRepository;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections, System.Hash,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  Core.Connection, Core.QueryBuilder, Core.BaseRepository, Core.JsonHelpers,
  Core.Encryption, Core.RepositoryIntf;

type
  TUsuarioRepository = class(TBaseRepository, IRepository<Int64>)
  private
    function HashSenha(const ASenha: string): string;
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorId(const AId: Int64): TDataSet;
    function Inserir(const AJson: TJSONObject): TDataSet;
    function Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
    function Excluir(const AId: Int64): Boolean;
    function Login(const AUsuario, ASenha: string): TDataSet;
    function Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
    function ObterUltimoId: Int64;
  end;

implementation

uses
  DataSet.Serialize, Core.Helpers;

{ TUsuarioRepository }

function TUsuarioRepository.HashSenha(const ASenha: string): string;
begin
  Result := THashSHA2.GetHashString(ASenha, SHA256);
end;

function TUsuarioRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT COD_USUARIO, NOME_USUARIO, NOME, MASTER, MASTER_ESTOQUE, GERENTE_VENDA,'+
    ' GERENTE_FINANCEIRO, MOBILE, GERENTE_ESTOQUE, SITUACAO, CANCELAR_VENDA, CANCELAR_VENDA_ITEM,'+
    ' ALTERAR_VENDA_ITEM, PAUSAR_VENDA, CREDIARIO_LIBERAR, GERENTE_COMPRA, VASILHAME_LIBERAR',
    ' PRIV_USUARIO'
  );
  try
    if ContainsKeyCI(AParams, 'NOME_USUARIO') then
      LBuilder.AndWhereLike('UPPER(NOME_USUARIO) LIKE :NOME_USUARIO', 'NOME_USUARIO', GetValueCI(AParams, 'NOME_USUARIO'));
    if ContainsKeyCI(AParams, 'NOME') then
      LBuilder.AndWhereLike('UPPER(NOME) LIKE :NOME', 'NOME', GetValueCI(AParams, 'NOME'));
    if ContainsKeyCI(AParams, 'SITUACAO') then
      LBuilder.AndWhere('SITUACAO = :SITUACAO', 'SITUACAO', StrToIntDef(GetValueCI(AParams, 'SITUACAO'), 0));
    LBuilder.OrderBy('COD_USUARIO');

    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TUsuarioRepository.ObterPorId(const AId: Int64): TDataSet;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text :=
      'SELECT COD_USUARIO, NOME_USUARIO, NOME, MASTER, MASTER_ESTOQUE, ' +
      'GERENTE_VENDA, GERENTE_FINANCEIRO, MOBILE, GERENTE_ESTOQUE, SITUACAO, ' +
      'CANCELAR_VENDA, CANCELAR_VENDA_ITEM, ALTERAR_VENDA_ITEM, PAUSAR_VENDA, ' +
      'CREDIARIO_LIBERAR, GERENTE_COMPRA, VASILHAME_LIBERAR ' +
      'FROM PRIV_USUARIO WHERE COD_USUARIO = :ID';
    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.Open;
    Result := LQry;
  except
    LQry.Free;
    raise;
  end;
end;

function TUsuarioRepository.Inserir(const AJson: TJSONObject): TDataSet;
var
  LQry: TFDQuery;
  LId: Integer;
  LSha256: string;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LId := JsonInt(AJson, 'COD_USUARIO');
    if LId <= 0 then
    begin
      LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_USUARIO), 0) + 1 FROM PRIV_USUARIO';
      LQry.Open;
      LId := LQry.Fields[0].AsInteger;
    end;

    LQry.SQL.Text :=
      'INSERT INTO PRIV_USUARIO (COD_USUARIO, NOME_USUARIO, NOME, SENHA, ' +
      ' MASTER, MASTER_ESTOQUE, GERENTE_VENDA, GERENTE_FINANCEIRO, MOBILE, ' +
      ' GERENTE_ESTOQUE, SITUACAO, CANCELAR_VENDA, CANCELAR_VENDA_ITEM, ' +
      ' ALTERAR_VENDA_ITEM, PAUSAR_VENDA, CREDIARIO_LIBERAR, GERENTE_COMPRA, VASILHAME_LIBERAR) ' +
      'VALUES (:COD_USUARIO, :NOME_USUARIO, :NOME, :SENHA, ' +
      ' :MASTER, :MASTER_ESTOQUE, :GERENTE_VENDA, :GERENTE_FINANCEIRO, :MOBILE, ' +
      ' :GERENTE_ESTOQUE, :SITUACAO, :CANCELAR_VENDA, :CANCELAR_VENDA_ITEM, ' +
      ' :ALTERAR_VENDA_ITEM, :PAUSAR_VENDA, :CREDIARIO_LIBERAR, :GERENTE_COMPRA, :VASILHAME_LIBERAR)';

    LQry.ParamByName('COD_USUARIO').AsInteger := LId;
    LQry.ParamByName('NOME_USUARIO').AsString := JsonStr(AJson, 'NOME_USUARIO');
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');

    LSha256 := HashSenha(JsonStr(AJson, 'SENHA'));
    LQry.ParamByName('SENHA').AsString := LSha256;

    LQry.ParamByName('MASTER').AsString := JsonStr(AJson, 'MASTER', 'N');
    LQry.ParamByName('MASTER_ESTOQUE').AsInteger := JsonInt(AJson, 'MASTER_ESTOQUE');
    LQry.ParamByName('GERENTE_VENDA').AsInteger := JsonInt(AJson, 'GERENTE_VENDA');
    LQry.ParamByName('GERENTE_FINANCEIRO').AsInteger := JsonInt(AJson, 'GERENTE_FINANCEIRO');
    LQry.ParamByName('MOBILE').AsInteger := JsonInt(AJson, 'MOBILE');
    LQry.ParamByName('GERENTE_ESTOQUE').AsInteger := JsonInt(AJson, 'GERENTE_ESTOQUE');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);
    LQry.ParamByName('CANCELAR_VENDA').AsInteger := JsonInt(AJson, 'CANCELAR_VENDA');
    LQry.ParamByName('CANCELAR_VENDA_ITEM').AsInteger := JsonInt(AJson, 'CANCELAR_VENDA_ITEM');
    LQry.ParamByName('ALTERAR_VENDA_ITEM').AsInteger := JsonInt(AJson, 'ALTERAR_VENDA_ITEM');
    LQry.ParamByName('PAUSAR_VENDA').AsInteger := JsonInt(AJson, 'PAUSAR_VENDA');
    LQry.ParamByName('CREDIARIO_LIBERAR').AsInteger := JsonInt(AJson, 'CREDIARIO_LIBERAR');
    LQry.ParamByName('GERENTE_COMPRA').AsInteger := JsonInt(AJson, 'GERENTE_COMPRA');
    LQry.ParamByName('VASILHAME_LIBERAR').AsInteger := JsonInt(AJson, 'VASILHAME_LIBERAR');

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

function TUsuarioRepository.Atualizar(const AId: Int64; const AJson: TJSONObject): Boolean;
var
  LQry: TFDQuery;
  LSha256: string;
  LSb: TStringBuilder;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;

    LSb := TStringBuilder.Create;
    try
      LSb.Append('UPDATE PRIV_USUARIO SET ');
      LSb.Append('NOME_USUARIO = :NOME_USUARIO, ');
      LSb.Append('NOME = :NOME, ');
      if IsNotNull(AJson, 'SENHA') then
      begin
        LSha256 := HashSenha(JsonStr(AJson, 'SENHA'));
        LSb.Append('SENHA = :SENHA, ');
      end;
      LSb.Append('MASTER = :MASTER, MASTER_ESTOQUE = :MASTER_ESTOQUE, ');
      LSb.Append('GERENTE_VENDA = :GERENTE_VENDA, GERENTE_FINANCEIRO = :GERENTE_FINANCEIRO, ');
      LSb.Append('MOBILE = :MOBILE, GERENTE_ESTOQUE = :GERENTE_ESTOQUE, ');
      LSb.Append('SITUACAO = :SITUACAO, CANCELAR_VENDA = :CANCELAR_VENDA, ');
      LSb.Append('CANCELAR_VENDA_ITEM = :CANCELAR_VENDA_ITEM, ');
      LSb.Append('ALTERAR_VENDA_ITEM = :ALTERAR_VENDA_ITEM, PAUSAR_VENDA = :PAUSAR_VENDA, ');
      LSb.Append('CREDIARIO_LIBERAR = :CREDIARIO_LIBERAR, GERENTE_COMPRA = :GERENTE_COMPRA, ');
      LSb.Append('VASILHAME_LIBERAR = :VASILHAME_LIBERAR ');
      LSb.Append('WHERE COD_USUARIO = :ID');
      LQry.SQL.Text := LSb.ToString;
    finally
      LSb.Free;
    end;

    LQry.ParamByName('ID').AsLargeInt := AId;
    LQry.ParamByName('NOME_USUARIO').AsString := JsonStr(AJson, 'NOME_USUARIO');
    LQry.ParamByName('NOME').AsString := JsonStr(AJson, 'NOME');
    if IsNotNull(AJson, 'SENHA') then
      LQry.ParamByName('SENHA').AsString := LSha256;
    LQry.ParamByName('MASTER').AsString := JsonStr(AJson, 'MASTER', 'N');
    LQry.ParamByName('MASTER_ESTOQUE').AsInteger := JsonInt(AJson, 'MASTER_ESTOQUE');
    LQry.ParamByName('GERENTE_VENDA').AsInteger := JsonInt(AJson, 'GERENTE_VENDA');
    LQry.ParamByName('GERENTE_FINANCEIRO').AsInteger := JsonInt(AJson, 'GERENTE_FINANCEIRO');
    LQry.ParamByName('MOBILE').AsInteger := JsonInt(AJson, 'MOBILE');
    LQry.ParamByName('GERENTE_ESTOQUE').AsInteger := JsonInt(AJson, 'GERENTE_ESTOQUE');
    LQry.ParamByName('SITUACAO').AsInteger := JsonInt(AJson, 'SITUACAO', 1);
    LQry.ParamByName('CANCELAR_VENDA').AsInteger := JsonInt(AJson, 'CANCELAR_VENDA');
    LQry.ParamByName('CANCELAR_VENDA_ITEM').AsInteger := JsonInt(AJson, 'CANCELAR_VENDA_ITEM');
    LQry.ParamByName('ALTERAR_VENDA_ITEM').AsInteger := JsonInt(AJson, 'ALTERAR_VENDA_ITEM');
    LQry.ParamByName('PAUSAR_VENDA').AsInteger := JsonInt(AJson, 'PAUSAR_VENDA');
    LQry.ParamByName('CREDIARIO_LIBERAR').AsInteger := JsonInt(AJson, 'CREDIARIO_LIBERAR');
    LQry.ParamByName('GERENTE_COMPRA').AsInteger := JsonInt(AJson, 'GERENTE_COMPRA');
    LQry.ParamByName('VASILHAME_LIBERAR').AsInteger := JsonInt(AJson, 'VASILHAME_LIBERAR');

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

function TUsuarioRepository.Excluir(const AId: Int64): Boolean;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'DELETE FROM PRIV_USUARIO WHERE COD_USUARIO = :ID';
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

function TUsuarioRepository.Login(const AUsuario, ASenha: string): TDataSet;
var
  LQry: TFDQuery;
  LSenhaCripto: string;
begin
  LSenhaCripto := BasicEncrypt(Trim(ASenha), C_ENCRYPT_KEY);;
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text :=
      'SELECT COD_USUARIO, NOME_USUARIO, NOME, MASTER, MASTER_ESTOQUE, ' +
      'GERENTE_VENDA, SITUACAO FROM PRIV_USUARIO ' +
      'WHERE NOME_USUARIO = :USUARIO AND SENHA = :SENHA AND SITUACAO = 1';
    LQry.ParamByName('USUARIO').AsString := AUsuario;
    LQry.ParamByName('SENHA').AsString := LSenhaCripto;
    LQry.Open;

    if LQry.IsEmpty then
    begin
      LQry.Free;
      Exit(nil);
    end;

    Result := LQry;
  except
    LQry.Free;
    raise;
  end;
end;

function TUsuarioRepository.Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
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

    if JsonInt(AJson, 'COD_USUARIO') <= 0 then
      LErros.Add('COD_USUARIO e obrigatorio e deve ser > 0');
    if JsonStr(AJson, 'NOME_USUARIO').Trim.IsEmpty then
      LErros.Add('NOME_USUARIO e obrigatorio');
    if JsonStr(AJson, 'NOME').Trim.IsEmpty then
      LErros.Add('NOME e obrigatorio');

    AErros := LErros.ToArray;
    Result := LErros.Count = 0;
  finally
    LErros.Free;
  end;
end;

function TUsuarioRepository.ObterUltimoId: Int64;
var
  LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT COALESCE(MAX(COD_USUARIO), 0) + 1 FROM PRIV_USUARIO';
    LQry.Open;
    Result := LQry.Fields[0].AsLargeInt;
  finally
    LQry.Free;
  end;
end;

end.
