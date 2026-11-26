unit Core.RepositoryIntf;

interface

uses
  System.JSON, System.Generics.Collections,
  Data.DB, Core.QueryBuilder;

type
  IRepository<T> = interface
    ['{B3E5A1C0-4F8D-4E7A-9C2B-6D1A3F8E5C7D}']
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorId(const AId: T): TDataSet;
    function Inserir(const AJson: TJSONObject): TDataSet;
    function Atualizar(const AId: T; const AJson: TJSONObject): Boolean;
    function Excluir(const AId: T): Boolean;
    function Validar(const AJson: TJSONObject; out AErros: TArray<string>): Boolean;
  end;

implementation

end.
