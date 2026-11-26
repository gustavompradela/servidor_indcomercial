unit TabelaPrecoRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  TabelaPrecoRepository, Core.GenericRoutes, Core.RepositoryIntf;

procedure RegistrarRotas;
begin
  RegistrarCrud('/tabelas-preco', 'Tabela de preco',
    function: IRepository<Int64>
    begin
      Result := TTabelaPrecoRepository.Create;
    end);
end;

end.
