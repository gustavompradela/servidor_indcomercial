unit UsuarioRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  System.SysUtils, System.JSON, Horse,
  UsuarioRepository, Core.Helpers, Core.GenericRoutes, Core.RepositoryIntf,
  DataSet.Serialize, FireDAC.Stan.Error, Data.DB, Core.JsonHelpers;

procedure Login(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TUsuarioRepository;
  LJson: TJSONObject;
  LUsuario, LSenha: string;
  LData: TDataSet;
  LRetorno: TJSONObject;
begin
  try
    LJson := Req.Body<TJSONObject>;
  except
    Res.Status(400).Send(ErroJson('JSON invalido'));
    Exit;
  end;
  LUsuario := JsonStr(LJson, 'usuario');
  LSenha := JsonStr(LJson, 'senha');

  if LUsuario.Trim.IsEmpty or LSenha.Trim.IsEmpty then
  begin
    Res.Status(400).Send(ErroJson('Usuario e senha sao obrigatorios'));
    Exit;
  end;

  LRepo := TUsuarioRepository.Create;
  try
    LData := LRepo.Login(LUsuario, LSenha);
    if not Assigned(LData) then
    begin
      Res.Status(401).Send(ErroJson('Usuario ou senha invalidos'));
      Exit;
    end;

    LRetorno := LData.ToJSONObject();
    LRetorno.RemovePair('SENHA').Free;
    Res.Send(LRetorno);
    LData.Free;
  finally
    LRepo.Free;
  end;
end;

procedure RegistrarRotas;
begin
  RegistrarCrud('/usuarios', 'Usuario',
    function: IRepository<Int64>
    begin
      Result := TUsuarioRepository.Create;
    end);

  THorse.Group.Prefix(C_PREFIX)
    .Post('/usuarios/login', Login);
end;

end.
