unit EmpresaRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  System.SysUtils, Horse, EmpresaRepository, Core.Helpers,
  Core.QueryBuilder, Data.DB, DataSet.Serialize, Core.JsonHelpers;

procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TEmpresaRepository;
  LResult: TPagedResult;
begin
  LResult.Data := nil;
  LRepo := TEmpresaRepository.Create;
  try
    LResult := LRepo.Listar(Req.Query.Dictionary);
    Res.Send(SucessoJson(LResult.Data, LResult.Total));
  finally
    LResult.Data.Free;
    LRepo.Free;
  end;
end;

procedure Obter(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TEmpresaRepository;
  LCodEmpresa, LCodFilial: Integer;
  LData: TDataSet;
begin
  LData := nil;
  LCodEmpresa := StrToIntDef(Req.Params.Items['cod_empresa'], 0);
  LCodFilial := StrToIntDef(Req.Params.Items['cod_filial'], 0);
  if (LCodEmpresa <= 0) or (LCodFilial <= 0) then
  begin
    Res.Status(400).Send(ErroJson('cod_empresa e cod_filial sao obrigatorios'));
    Exit;
  end;
  LRepo := TEmpresaRepository.Create;
  try
    LData := LRepo.ObterPorChave(LCodEmpresa, LCodFilial);
    if LData.IsEmpty then
    begin
      Res.Status(404).Send(ErroJson('Empresa nao encontrada'));
      Exit;
    end;
    Res.Send(LData.ToJSONObject());
  finally
    LData.Free;
    LRepo.Free;
  end;
end;

procedure RegistrarRotas;
begin
  THorse.Group.Prefix(C_PREFIX)
    .Get('/empresas', Listar)
    .Get('/empresas/:cod_empresa/filiais/:cod_filial', Obter);
end;

end.
