unit MarcaRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  MarcaRepository, Core.GenericRoutes, Core.RepositoryIntf;

procedure RegistrarRotas;
begin
  RegistrarCrud('/marcas', 'Marca',
    function: IRepository<Int64>
    begin
      Result := TMarcaRepository.Create;
    end);
end;

end.
