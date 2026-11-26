unit ProdutoRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  ProdutoRepository, Core.GenericRoutes, Core.RepositoryIntf;

procedure RegistrarRotas;
begin
  RegistrarCrud('/produtos', 'Produto',
    function: IRepository<Int64>
    begin
      Result := TProdutoRepository.Create;
    end);
end;

end.
