unit Core.Connection;

interface

uses
  System.SysUtils, System.IniFiles, System.IOUtils,
  FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Error,
  FireDAC.UI.Intf, FireDAC.Phys.Intf, FireDAC.Stan.Def, FireDAC.Stan.Pool,
  FireDAC.Stan.Async, FireDAC.Phys, FireDAC.Phys.FB, FireDAC.Phys.FBDef,
  FireDAC.Phys.IBBase, FireDAC.Comp.Client, FireDAC.ConsoleUI.Wait;

type
  TConnectionConfig = record
    Server: string;
    Port: Integer;
    Database: string;
    UserName: string;
    Password: string;
    PoolMax: Integer;
    PoolCleanup: Integer;
    PoolExpire: Integer;
    PoolTimeout: Integer;
    procedure LoadFromIni(const AFileName: string);
  end;

  TConnectionManager = class
  private
    class var FInstance: TConnectionManager;
    class var FLock: TObject;
    FDPhysFBDriverLink: TFDPhysFBDriverLink;
    FConfig: TConnectionConfig;
    FDefName: string;
    class constructor ClassCreate;
    class destructor ClassDestroy;
  public
    constructor Create;
    class function GetInstance: TConnectionManager;
    procedure Initialize(const AConfigFile: string);
    function GetConnection: TFDConnection;
  end;

implementation

{ TConnectionConfig }

procedure TConnectionConfig.LoadFromIni(const AFileName: string);
var
  LIni: TIniFile;
begin
  LIni := TIniFile.Create(AFileName);
  try
    Server := LIni.ReadString('CONEXAO', 'SERVIDOR', 'localhost');
    Port := LIni.ReadInteger('CONEXAO', 'PORTA', 3050);
    Database := LIni.ReadString('CONEXAO', 'BANCO', '');
    UserName := LIni.ReadString('CONEXAO', 'USUARIO', 'SYSDBA');
    Password := LIni.ReadString('CONEXAO', 'SENHA', 'masterkey');
    PoolMax := LIni.ReadInteger('CONEXAO', 'POOL_MAX', 60);
    PoolCleanup := LIni.ReadInteger('CONEXAO', 'POOL_CLEANUP', 30000);
    PoolExpire := LIni.ReadInteger('CONEXAO', 'POOL_EXPIRE', 90000);
    PoolTimeout := LIni.ReadInteger('CONEXAO', 'POOL_TIMEOUT', 5000);
  finally
    LIni.Free;
  end;
end;

{ TConnectionManager }

constructor TConnectionManager.Create;
begin
  FDPhysFBDriverLink := TFDPhysFBDriverLink.Create(nil);
  FDefName := 'PooledFB';
end;

class constructor TConnectionManager.ClassCreate;
begin
  FLock := TObject.Create;
end;

class destructor TConnectionManager.ClassDestroy;
begin
  FreeAndNil(FInstance);
  FreeAndNil(FLock);
end;

class function TConnectionManager.GetInstance: TConnectionManager;
begin
  if not Assigned(FInstance) then
  begin
    TMonitor.Enter(FLock);
    try
      if not Assigned(FInstance) then
        FInstance := TConnectionManager.Create;
    finally
      TMonitor.Exit(FLock);
    end;
  end;
  Result := FInstance;
end;

procedure TConnectionManager.Initialize(const AConfigFile: string);
var
  LArquivo: string;
begin
  LArquivo := AConfigFile;
  if not FileExists(LArquivo) then
    LArquivo := ExtractFilePath(ParamStr(0)) + '..\..\acesso.ini';
  if not FileExists(LArquivo) then
    raise Exception.Create('Arquivo acesso.ini nao encontrado');

  FConfig.LoadFromIni(LArquivo);

  if FDManager.ConnectionDefs.FindConnectionDef(FDefName) = nil then
    with FDManager.ConnectionDefs.AddConnectionDef do
    begin
      Name := FDefName;
      Params.Values['DriverID'] := 'FB';
      Params.Values['Server'] := FConfig.Server;
      Params.Values['Port'] := FConfig.Port.ToString;
      Params.Values['Database'] := FConfig.Database;
      Params.Values['User_Name'] := FConfig.UserName;
      Params.Values['Password'] := FConfig.Password;
      Params.Values['SQLDialect'] := '1';
      Params.Values['Pooled'] := 'True';
      Params.Values['POOL_MaximumItems'] := FConfig.PoolMax.ToString;
      Params.Values['POOL_CleanupTimeout'] := FConfig.PoolCleanup.ToString;
      Params.Values['POOL_ExpireTimeout'] := FConfig.PoolExpire.ToString;
      Params.Values['ConnectTimeout'] := FConfig.PoolTimeout.ToString;
      Apply;
    end;
end;

function TConnectionManager.GetConnection: TFDConnection;
begin
  Result := TFDConnection.Create(nil);
  Result.ConnectionDefName := FDefName;
  Result.LoginPrompt := False;
  Result.TxOptions.DisconnectAction := xdRollback;
  Result.TxOptions.AutoCommit := False;
end;

end.
