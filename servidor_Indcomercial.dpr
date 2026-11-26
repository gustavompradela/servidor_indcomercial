program servidor_Indcomercial;

{$APPTYPE CONSOLE}
{$R *.res}

uses
  System.SysUtils,
  FireDAC.DApt,
  FireDAC.Stan.Async,
  Horse,
  Horse.Jhonson in 'modules\jhonson\src\Horse.Jhonson.pas',
  Api.Config in 'src\api\Api.Config.pas',
  Api.Database in 'src\api\Api.Database.pas',
  Api.Routes in 'src\api\Api.Routes.pas',
  UsuarioRepository in 'src\modules\usuario\UsuarioRepository.pas',
  UsuarioRoutes in 'src\modules\usuario\UsuarioRoutes.pas',
  EmpresaRepository in 'src\modules\empresa\EmpresaRepository.pas',
  EmpresaRoutes in 'src\modules\empresa\EmpresaRoutes.pas',
  MarcaRepository in 'src\modules\marca\MarcaRepository.pas',
  MarcaRoutes in 'src\modules\marca\MarcaRoutes.pas',
  ProdutoRepository in 'src\modules\produto\ProdutoRepository.pas',
  ProdutoRoutes in 'src\modules\produto\ProdutoRoutes.pas',
  UnidadeMedidaRepository in 'src\modules\unidademedida\UnidadeMedidaRepository.pas',
  UnidadeMedidaRoutes in 'src\modules\unidademedida\UnidadeMedidaRoutes.pas',
  TabelaPrecoRepository in 'src\modules\tabelapreco\TabelaPrecoRepository.pas',
  TabelaPrecoRoutes in 'src\modules\tabelapreco\TabelaPrecoRoutes.pas',
  InventarioRepository in 'src\modules\inventario\InventarioRepository.pas',
  InventarioRoutes in 'src\modules\inventario\InventarioRoutes.pas';

var
  Config: TApiConfig;
  Database: TApiDatabase;
begin
  Config := TApiConfig.Create;
  try
    Config.Load(ExtractFilePath(ParamStr(0)) + 'config.ini');
    Database := TApiDatabase.Create(Config);
    try
      THorse.Use(Jhonson);
      RegisterApiRoutes(Config, Database);
      THorse.Listen(Config.Port);
    finally
      Database.Free;
    end;
  finally
    Config.Free;
  end;
end.
