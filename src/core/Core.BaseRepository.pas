unit Core.BaseRepository;

interface

uses
  FireDAC.Comp.Client, Core.Connection;

type
  TBaseRepository = class abstract(TInterfacedObject)
  protected
    FConn: TFDConnection;
  public
    constructor Create;
    destructor Destroy; override;
  end;

implementation

{ TBaseRepository }

constructor TBaseRepository.Create;
begin
  FConn := TConnectionManager.GetInstance.GetConnection;
end;

destructor TBaseRepository.Destroy;
begin
  FConn.Free;
  inherited;
end;

end.
