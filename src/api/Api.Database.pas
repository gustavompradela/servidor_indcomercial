unit Api.Database;

interface

uses Api.Config, FireDAC.Comp.Client, FireDAC.Phys.FB;

type
  TApiDatabase = class
  private
    FConfig: TApiConfig;
    FDriver: TFDPhysFBDriverLink;
  public
    constructor Create(AConfig: TApiConfig);
    destructor Destroy; override;
    function NewConnection: TFDConnection;
  end;

implementation

uses System.SysUtils, FireDAC.Stan.Def, FireDAC.Stan.Pool;

constructor TApiDatabase.Create(AConfig: TApiConfig);
begin
  inherited Create; FConfig := AConfig; FDriver := TFDPhysFBDriverLink.Create(nil);
  with FDManager.ConnectionDefs.AddConnectionDef do begin
    Name := 'IndComercialApiPool'; Params.Values['DriverID'] := 'FB';
    Params.Values['Server'] := FConfig.Server; Params.Values['Port'] := FConfig.DbPort.ToString; Params.Values['Database'] := FConfig.Database;
    Params.Values['User_Name'] := FConfig.DbUser; Params.Values['Password'] := FConfig.DbPassword;
    Params.Values['CharacterSet'] := FConfig.Charset; Params.Values['Pooled'] := 'True';
    Params.Values['SQLDialect'] := '1';
    Params.Values['POOL_MaximumItems'] := FConfig.PoolMaximumItems.ToString;
    Params.Values['POOL_CleanupTimeout'] := FConfig.PoolCleanupTimeout.ToString;
    Params.Values['POOL_ExpireTimeout'] := FConfig.PoolExpireTimeout.ToString;
    Params.Values['ConnectTimeout'] := FConfig.ConnectTimeout.ToString; Apply;
  end;
end;

destructor TApiDatabase.Destroy; begin FDriver.Free; inherited end;

function TApiDatabase.NewConnection: TFDConnection;
begin
  Result := TFDConnection.Create(nil); Result.ConnectionDefName := 'IndComercialApiPool';
  Result.LoginPrompt := False; Result.TxOptions.AutoCommit := False;
end;

end.
