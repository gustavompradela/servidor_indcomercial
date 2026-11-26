unit Core.JsonHelpers;

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections,
  Data.DB, FireDAC.Comp.Client;

const
  VERSAO_API = '0.1.0';

function ErroJson(const AMensagem: string): TJSONObject; overload;
function ErroJson(const AMensagem: string; const ADetalhes: TArray<string>): TJSONObject; overload;
function HealthJson(const AFDConnection: TFDConnection): TJSONObject;
function HealthSimplesJson: TJSONObject;
function VersaoJson: TJSONObject;
function SucessoJson(const AData: TDataSet; const ARecords: Int64): TJSONObject;
function FindValueCI(const AObj: TJSONObject; const AKey: string): TJSONValue;
function JsonInt(const AObj: TJSONObject; const AKey: string; ADefault: Integer = 0): Integer;
function JsonFloat(const AObj: TJSONObject; const AKey: string; ADefault: Double = 0): Double;
function JsonStr(const AObj: TJSONObject; const AKey: string; ADefault: string = ''): string;
function IsNotNull(const AObj: TJSONObject; const AKey: string): Boolean;
function ContainsKeyCI(const ADict: TDictionary<string, string>; const AKey: string): Boolean;
function GetValueCI(const ADict: TDictionary<string, string>; const AKey: string; const ADefault: string = ''): string;

implementation

uses
  DataSet.Serialize;

function ErroJson(const AMensagem: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('error', AMensagem);
end;

function ErroJson(const AMensagem: string; const ADetalhes: TArray<string>): TJSONObject;
var
  LArr: TJSONArray;
  LMsg: string;
begin
  LArr := TJSONArray.Create;
  for LMsg in ADetalhes do
    LArr.Add(LMsg);
  Result := TJSONObject.Create;
  Result.AddPair('error', AMensagem);
  Result.AddPair('details', LArr);
end;

function HealthJson(const AFDConnection: TFDConnection): TJSONObject;
var
  LDbOk: Boolean;
begin
  LDbOk := False;
  try
    if Assigned(AFDConnection) then
    begin
      with TFDQuery.Create(nil) do
      try
        Connection := AFDConnection;
        Open('SELECT 1 FROM RDB$DATABASE');
        LDbOk := True;
      finally
        Free;
      end;
    end;
  except
    LDbOk := False;
  end;

  Result := TJSONObject.Create;
  Result.AddPair('status', 'ok');
  if LDbOk then
    Result.AddPair('db', 'connected')
  else
    Result.AddPair('db', 'disconnected');
  Result.AddPair('versao', VERSAO_API);
end;

function HealthSimplesJson: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('status', 'ok');
  Result.AddPair('versao', VERSAO_API);
end;

function VersaoJson: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('versao', VERSAO_API);
end;

function SucessoJson(const AData: TDataSet; const ARecords: Int64): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('data', AData.ToJSONArray());
  Result.AddPair('records', TJSONNumber.Create(ARecords));
end;

function FindValueCI(const AObj: TJSONObject; const AKey: string): TJSONValue;
var
  LPair: TJSONPair;
begin
  for LPair in AObj do
    if SameText(LPair.JsonString.Value, AKey) then
      Exit(LPair.JsonValue);
  Result := nil;
end;

function JsonInt(const AObj: TJSONObject; const AKey: string; ADefault: Integer): Integer;
var
  LVal: TJSONValue;
begin
  LVal := FindValueCI(AObj, AKey);
  if Assigned(LVal) and (LVal is TJSONNumber) then
    Result := Round((LVal as TJSONNumber).AsDouble)
  else if Assigned(LVal) then
    Result := StrToIntDef(LVal.Value, ADefault)
  else
    Result := ADefault;
end;

function JsonFloat(const AObj: TJSONObject; const AKey: string; ADefault: Double): Double;
var
  LVal: TJSONValue;
begin
  LVal := FindValueCI(AObj, AKey);
  if Assigned(LVal) and (LVal is TJSONNumber) then
    Result := (LVal as TJSONNumber).AsDouble
  else if Assigned(LVal) then
    Result := StrToFloatDef(LVal.Value, ADefault, TFormatSettings.Create('en-US'))
  else
    Result := ADefault;
end;

function JsonStr(const AObj: TJSONObject; const AKey: string; ADefault: string): string;
var
  LVal: TJSONValue;
begin
  LVal := FindValueCI(AObj, AKey);
  if Assigned(LVal) and (LVal is TJSONString) then
    Result := (LVal as TJSONString).Value
  else
    Result := ADefault;
end;

function IsNotNull(const AObj: TJSONObject; const AKey: string): Boolean;
var
  LVal: TJSONValue;
begin
  LVal := FindValueCI(AObj, AKey);
  Result := Assigned(LVal) and not (LVal is TJSONNull);
end;

function ContainsKeyCI(const ADict: TDictionary<string, string>; const AKey: string): Boolean;
var
  LKey: string;
begin
  for LKey in ADict.Keys do
    if SameText(LKey, AKey) then
      Exit(True);
  Result := False;
end;

function GetValueCI(const ADict: TDictionary<string, string>; const AKey: string; const ADefault: string): string;
var
  LKey: string;
begin
  for LKey in ADict.Keys do
    if SameText(LKey, AKey) then
      Exit(ADict[LKey]);
  Result := ADefault;
end;

end.
