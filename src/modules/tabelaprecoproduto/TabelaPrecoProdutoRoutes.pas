unit TabelaPrecoProdutoRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  System.SysUtils, System.JSON, System.Generics.Collections, Horse,
  TabelaPrecoProdutoRepository, Core.Helpers, Core.QueryBuilder, Data.DB,
  DataSet.Serialize, FireDAC.Stan.Error,  Core.JsonHelpers;

procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TTabelaPrecoProdutoRepository;
  LResult: TPagedResult;
  LParams: TDictionary<string, string>;
  LId: Int64;
  LPair: TPair<string, string>;
begin
  LId := StrToInt64Def(Req.Params.Items['id'], 0);
  if LId <= 0 then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LParams := TDictionary<string, string>.Create;
  try
    LParams.Add('COD_TABELA_PRECO', LId.ToString);
    for LPair in Req.Query.Dictionary do
      LParams.Add(LPair.Key, LPair.Value);
    LRepo := TTabelaPrecoProdutoRepository.Create;
    try
      LResult := LRepo.Listar(LParams);
      Res.Send(SucessoJson(LResult.Data, LResult.Total));
    finally
      LResult.Data.Free;
      LRepo.Free;
    end;
  finally
    LParams.Free;
  end;
end;

procedure Obter(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TTabelaPrecoProdutoRepository;
  LIdTabela, LIdProduto: Int64;
  LData: TDataSet;
begin
  LIdTabela := StrToInt64Def(Req.Params.Items['id'], 0);
  LIdProduto := StrToInt64Def(Req.Params.Items['produtoId'], 0);
  if (LIdTabela <= 0) or (LIdProduto <= 0) then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LRepo := TTabelaPrecoProdutoRepository.Create;
  try
    LData := LRepo.ObterProduto(LIdTabela, LIdProduto);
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
    .Get('/tabelas-preco/:id/produtos', Listar)
    .Get('/tabelas-preco/:id/produtos/:produtoId', Obter);
end;

end.
