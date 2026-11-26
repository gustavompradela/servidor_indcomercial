unit Core.GenericRoutes;

interface

uses
  System.SysUtils, System.Generics.Collections,
  Data.DB, Horse, Core.QueryBuilder, Core.Helpers, Core.JsonHelpers,
  Core.RepositoryIntf, DataSet.Serialize,
  FireDAC.Stan.Error, System.JSON;

type
  TFabricaRepo = reference to function: IRepository<Int64>;

procedure RegistrarCrud(const APath, AEntidade: string; const AFabrica: TFabricaRepo);

implementation

procedure RegistrarCrud(const APath, AEntidade: string; const AFabrica: TFabricaRepo);
begin
  THorse.Group.Prefix(C_PREFIX)
      .Get(APath,
      procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
      var
        LRepo: IRepository<Int64>;
        LResult: TPagedResult;
      begin
        LResult.Data := nil;
        try
          LRepo := AFabrica();
          LResult := LRepo.Listar(Req.Query.Dictionary);
          LRepo := nil;
          Res.Send(SucessoJson(LResult.Data, LResult.Total));
        finally
          LResult.Data.Free;
        end;
      end
    )
      .Get(APath + '/:id',
      procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
      var
        LRepo: IRepository<Int64>;
        LId: Int64;
        LData: TDataSet;
      begin
        LId := StrToInt64Def(Req.Params.Items['id'], 0);
        if LId <= 0 then
        begin
          Res.Status(400).Send(ErroJson('ID invalido'));
          Exit;
        end;
        LData := nil;
        try
          LRepo := AFabrica();
          LData := LRepo.ObterPorId(LId);
          LRepo := nil;
          if LData.IsEmpty then
          begin
            Res.Status(404).Send(ErroJson(AEntidade + ' nao encontrado'));
            Exit;
          end;
          Res.Send(LData.ToJSONObject());
        finally
          LData.Free;
        end;
      end
    )
    .Post(APath,
      procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
      var
        LRepo: IRepository<Int64>;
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
        LRepo := AFabrica();
        if not LRepo.Validar(LJson, LErros) then
        begin
          Res.Status(400).Send(ErroJson('Campos invalidos', LErros));
          Exit;
        end;
        try
          LData := LRepo.Inserir(LJson);
          LRepo := nil;
          Res.Status(THTTPStatus.Created).Send(LData.ToJSONObject());
          LData.Free;
        except
          on E: EFDDBEngineException do
            Res.Status(422).Send(ErroJson('Erro de banco: ' + E.Message));
          on E: Exception do
            Res.Status(500).Send(ErroJson(E.Message));
        end;
      end
    )
    .Put(APath + '/:id',
      procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
      var
        LRepo: IRepository<Int64>;
        LJson: TJSONObject;
        LData: TDataSet;
        LId: Int64;
      begin
        try
          LJson := Req.Body<TJSONObject>;
        except
          Res.Status(400).Send(ErroJson('JSON invalido'));
          Exit;
        end;
        LId := StrToInt64Def(Req.Params.Items['id'], 0);
        if LId <= 0 then
        begin
          Res.Status(400).Send(ErroJson('ID invalido'));
          Exit;
        end;
        LRepo := AFabrica();
        LData := LRepo.ObterPorId(LId);
        try
          if LData.IsEmpty then
          begin
            Res.Status(404).Send(ErroJson(AEntidade + ' nao encontrado'));
            Exit;
          end;
          LData.Free;
          LData := nil;
          try
            if LRepo.Atualizar(LId, LJson) then
            begin
              LData := LRepo.ObterPorId(LId);
              LRepo := nil;
              Res.Status(THTTPStatus.OK).Send(LData.ToJSONObject());
            end
            else
            begin
              LRepo := nil;
              Res.Status(500).Send(ErroJson('Nao foi possivel alterar'));
            end;
          except
            on E: EFDDBEngineException do
              Res.Status(422).Send(ErroJson('Erro de banco: ' + E.Message));
            on E: Exception do
              Res.Status(500).Send(ErroJson(E.Message));
          end;
        finally
          LData.Free;
        end;
      end
    )
    .Delete(APath + '/:id',
      procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
      var
        LRepo: IRepository<Int64>;
        LData: TDataSet;
        LId: Int64;
      begin
        LId := StrToInt64Def(Req.Params.Items['id'], 0);
        if LId <= 0 then
        begin
          Res.Status(400).Send(ErroJson('ID invalido'));
          Exit;
        end;
        LRepo := AFabrica();
        LData := LRepo.ObterPorId(LId);
        try
          if LData.IsEmpty then
          begin
            Res.Status(404).Send(ErroJson(AEntidade + ' nao encontrado'));
            Exit;
          end;
          LData.Free;
          LData := nil;
          if LRepo.Excluir(LId) then
            Res.Status(THTTPStatus.NoContent)
          else
            Res.Status(500).Send(ErroJson('Nao foi possivel excluir'));
          LRepo := nil;
        finally
          LData.Free;
        end;
      end
    );
end;

end.
