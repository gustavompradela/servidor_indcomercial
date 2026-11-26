unit ProdutoEstoqueRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  System.SysUtils, System.JSON, System.Generics.Collections, Horse,
  ProdutoEstoqueRepository, Core.Helpers, Core.QueryBuilder, Data.DB,
  DataSet.Serialize,  Core.JsonHelpers;

procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TProdutoEstoqueRepository;
  LResult: TPagedResult;
begin
  LRepo := TProdutoEstoqueRepository.Create;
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
  LRepo: TProdutoEstoqueRepository;
  LData: TDataSet;
  LId: Int64;
begin
  LId := StrToInt64Def(Req.Params.Items['id'], 0);
  if LId <= 0 then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LRepo := TProdutoEstoqueRepository.Create;
  try
    LData := LRepo.ObterPorProduto(LId);
    if LData.IsEmpty then
    begin
      Res.Status(404).Send(ErroJson('Nao encontrado'));
      LData.Free;
      Exit;
    end;
    Res.Send(LData.ToJSONArray());
    LData.Free;
  finally
    LRepo.Free;
  end;
end;

procedure ObterPorAlmoxarifado(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TProdutoEstoqueRepository;
  LData: TDataSet;
  LIdProduto, LCodAlmoxarifado: Int64;
begin
  LIdProduto := StrToInt64Def(Req.Params.Items['id'], 0);
  LCodAlmoxarifado := StrToInt64Def(Req.Params.Items['codAlmoxarifado'], 0);
  if (LIdProduto <= 0) or (LCodAlmoxarifado <= 0) then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LRepo := TProdutoEstoqueRepository.Create;
  try
    LData := LRepo.ObterPorProdutoEAlmoxarifado(LIdProduto, LCodAlmoxarifado);
    if LData.IsEmpty then
    begin
      Res.Status(404).Send(ErroJson('Nao encontrado'));
      LData.Free;
      Exit;
    end;
    Res.Send(LData.ToJSONObject());
    LData.Free;
  finally
    LRepo.Free;
  end;
end;

procedure RegistrarRotas;
begin
  THorse.Group.Prefix(C_PREFIX)
    .Get('/estoque', Listar)
    .Get('/estoque/:id', Obter)
    .Get('/estoque/:id/almoxarifados/:codAlmoxarifado', ObterPorAlmoxarifado);
end;

end.
