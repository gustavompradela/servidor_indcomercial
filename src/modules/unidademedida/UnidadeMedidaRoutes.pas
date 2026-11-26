unit UnidadeMedidaRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  System.SysUtils, System.JSON, Horse, UnidadeMedidaRepository, Core.Helpers,
  Core.QueryBuilder, Data.DB, DataSet.Serialize, FireDAC.Stan.Error,  Core.JsonHelpers;

procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TUnidadeMedidaRepository;
  LResult: TPagedResult;
begin
  LRepo := TUnidadeMedidaRepository.Create;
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
  LRepo: TUnidadeMedidaRepository;
  LId: string;
  LData: TDataSet;
begin
  LId := Req.Params.Items['id'];
  if LId.Trim.IsEmpty then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LRepo := TUnidadeMedidaRepository.Create;
  try
    LData := LRepo.ObterPorId(LId);
    if LData.IsEmpty then
    begin
      Res.Status(404).Send(ErroJson('Nao encontrado'));
      LData.Free;
      Exit;
    end;
    Res.Send(LData.ToJSONObject());
  finally
    LData.Free;
    LRepo.Free;
  end;
end;

procedure Cadastrar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TUnidadeMedidaRepository;
  LJson: TJSONObject;
  LErros: TArray<string>;
  LData: TDataSet;
begin
  try
    LJson := Req.Body<TJSONObject>;
  except
    Res.Status(400).Send(ErroJson('JSON invalido'));
    Exit;
  end;
  LRepo := TUnidadeMedidaRepository.Create;
  try
    if not LRepo.Validar(LJson, LErros) then
    begin
      Res.Status(400).Send(ErroJson('Campos invalidos', LErros));
      Exit;
    end;
    try
      LData := LRepo.Inserir(LJson);
      if Assigned(LData) then
      begin
        Res.Status(THTTPStatus.Created).Send(LData.ToJSONObject());
        LData.Free;
      end;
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

procedure Alterar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TUnidadeMedidaRepository;
  LJson: TJSONObject;
  LData: TDataSet;
  LId: string;
begin
  try
    LJson := Req.Body<TJSONObject>;
  except
    Res.Status(400).Send(ErroJson('JSON invalido'));
    Exit;
  end;
  LId := Req.Params.Items['id'];
  if LId.Trim.IsEmpty then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LRepo := TUnidadeMedidaRepository.Create;
  try
    LData := LRepo.ObterPorId(LId);
    if LData.IsEmpty then
    begin
      Res.Status(404).Send(ErroJson('Nao encontrado'));
      LData.Free;
      Exit;
    end;
    LData.Free;
    try
      if LRepo.Atualizar(LId, LJson) then
      begin
        LData := LRepo.ObterPorId(LId);
        Res.Status(THTTPStatus.OK).Send(LData.ToJSONObject());
        LData.Free;
      end
      else
        Res.Status(500).Send(ErroJson('Nao foi possivel alterar'));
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

procedure Excluir(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LRepo: TUnidadeMedidaRepository;
  LData: TDataSet;
  LId: string;
begin
  LId := Req.Params.Items['id'];
  if LId.Trim.IsEmpty then
  begin
    Res.Status(400).Send(ErroJson('ID invalido'));
    Exit;
  end;
  LRepo := TUnidadeMedidaRepository.Create;
  try
    LData := LRepo.ObterPorId(LId);
    if LData.IsEmpty then
    begin
      Res.Status(404).Send(ErroJson('Nao encontrado'));
      LData.Free;
      Exit;
    end;
    LData.Free;
    if LRepo.Excluir(LId) then
      Res.Status(THTTPStatus.NoContent)
    else
      Res.Status(500).Send(ErroJson('Nao foi possivel excluir'));
  finally
    LRepo.Free;
  end;
end;

procedure RegistrarRotas;
begin
  THorse.Group.Prefix(C_PREFIX)
    .Get('/unidades-medida', Listar)
    .Get('/unidades-medida/:id', Obter)
    .Post('/unidades-medida', Cadastrar)
    .Put('/unidades-medida/:id', Alterar)
    .Delete('/unidades-medida/:id', Excluir);
end;

end.
