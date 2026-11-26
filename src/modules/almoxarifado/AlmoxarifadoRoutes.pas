unit AlmoxarifadoRoutes;

interface

procedure RegistrarRotas;

implementation

uses
  AlmoxarifadoRepository, Core.GenericRoutes, Core.RepositoryIntf;

procedure RegistrarRotas;
begin
  RegistrarCrud('/almoxarifados', 'Almoxarifado',
    function: IRepository<Int64>
    begin
      Result := TAlmoxarifadoRepository.Create;
    end);
end;

end.
