unit InventarioRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  System.SysUtils, System.JSON, System.Generics.Collections, Horse,
  InventarioRepository, Core.Helpers, Core.QueryBuilder, Data.DB,
  FireDAC.Stan.Error,  Core.JsonHelpers;

procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TInventarioRepository;
  LJson: TJSONObject;
begin
  try
    LJson := Req.Body<TJSONObject>;
  except
    Res.Status(400).Send(ErroJson('JSON invalido'));
    Exit;
  end;

  if not Assigned(LJson) then
  begin
    Res.Status(400).Send(ErroJson('Body e obrigatorio'));
    Exit;
  end;
  LRepo := TInventarioRepository.Create;
  try
    try
      Res.Status(THTTPStatus.Created).Send(LRepo.Gravar(LJson));
    except
      on E: EFDDBEngineException do
        Res.Status(422).Send(ErroJson('Erro de banco: ' + E.Message));
      on E: Exception do
        Res.Status(500).Send(ErroJson(E.Message));
    end;
  finally
    LRepo.Free;
  end;
end;

procedure Obter(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TInventarioRepository;
  LCodEmpresa, LCodFilial, LId: Integer;
  LResult: TJSONObject;
begin
  LCodEmpresa := StrToIntDef(Req.Params.Items['cod_empresa'], 0);
  LCodFilial := StrToIntDef(Req.Params.Items['cod_filial'], 0);
  LId := StrToIntDef(Req.Params.Items['cod_estoque_recontagem'], 0);

  if (LCodEmpresa <= 0) or (LCodFilial <= 0) or (LId <= 0) then
  begin
    Res.Status(400).Send(ErroJson('cod_empresa, cod_filial e cod_estoque_recontagem sao obrigatorios'));
    Exit;
  end;

  LRepo := TInventarioRepository.Create;
  try
    LResult := LRepo.ObterPorId(LCodEmpresa, LCodFilial, LId);
    if not Assigned(LResult) then
    begin
      Res.Status(404).Send(ErroJson('Inventario nao encontrado'));
      Exit;
    end;
    Res.Send(LResult);
  finally
    LRepo.Free;
  end;
end;

procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TInventarioRepository;
  LResult: TPagedResult;
begin
  LRepo := TInventarioRepository.Create;
  try
    LResult := LRepo.Listar(Req.Query.Dictionary);
    Res.Send(SucessoJson(LResult.Data, LResult.Total));
  finally
    LResult.Data.Free;
    LRepo.Free;
  end;
end;

procedure RegistrarRotas;
begin
  THorse.Group.Prefix(C_PREFIX)
    .Get('/inventarios', Listar)
    .Post('/inventarios', Criar)
    .Get('/empresas/:cod_empresa/filiais/:cod_filial/inventarios/:cod_estoque_recontagem', Obter);
end;

end.
