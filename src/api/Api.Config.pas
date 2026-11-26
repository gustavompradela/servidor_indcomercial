unit Api.Config;

interface

uses System.SysUtils, System.IniFiles;

type
  TApiConfig = class
  public
    Port, DbPort, PoolMaximumItems, PoolCleanupTimeout, PoolExpireTimeout, ConnectTimeout: Integer;
    Server, Database, DbUser, DbPassword, Charset, BasicUser, BasicPassword: string;
    LogPath, LogLevel, CorsOrigin: string;
    procedure Load(const AFileName: string);
  end;

implementation

procedure TApiConfig.Load(const AFileName: string);
var I: TIniFile;
begin
  if not FileExists(AFileName) then raise Exception.Create('config.ini not found');
  I := TIniFile.Create(AFileName);
  try
    Port := I.ReadInteger('api', 'port', 9000);
    Server := I.ReadString('database', 'server', 'localhost');
    DbPort := I.ReadInteger('database', 'port', 3050);
    Database := I.ReadString('database', 'database', '');
    DbUser := I.ReadString('database', 'user', 'SYSDBA');
    DbPassword := I.ReadString('database', 'password', '');
    Charset := I.ReadString('database', 'charset', 'WIN1252');
    PoolMaximumItems := I.ReadInteger('pool', 'maximum_items', 60);
    PoolCleanupTimeout := I.ReadInteger('pool', 'cleanup_timeout', 30000);
    PoolExpireTimeout := I.ReadInteger('pool', 'expire_timeout', 90000);
    ConnectTimeout := I.ReadInteger('pool', 'connect_timeout', 5000);
    BasicUser := I.ReadString('auth', 'basic_user', '');
    BasicPassword := I.ReadString('auth', 'basic_password', '');
    LogPath := I.ReadString('log', 'path', 'logs');
    LogLevel := I.ReadString('log', 'level', 'info');
    CorsOrigin := I.ReadString('cors', 'origin', '*');
  finally I.Free end;
end;

end.
