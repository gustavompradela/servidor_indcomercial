unit Core.QueryBuilder;

interface

uses
  System.SysUtils, System.Generics.Collections, System.Variants,
  Data.DB, FireDAC.Comp.Client, FireDAC.Stan.Param;

type
  TFilter = record
    Condition: string;
    ParamName: string;
    ParamValue: Variant;
  end;

  TPagination = record
    Limit: Integer;
    Offset: Integer;
    class function FromQuery(const AQuery: TDictionary<string, string>): TPagination; static;
    function ToFirebirdSQL: string;
  end;

  TPagedResult = record
    Data: TDataSet;
    Total: Int64;
  end;

  TQueryBuilder = class
  private
    FSelect: string;
    FFrom: string;
    FJoins: TStringBuilder;
    FConditions: TList<TFilter>;
    FOrderBy: string;
  public
    constructor Create(const ASelect, AFrom: string);
    destructor Destroy; override;
    function Join(const AJoinClause: string): TQueryBuilder;
    function AndWhere(const ACondition: string; const AParamName: string; AParamValue: Variant): TQueryBuilder;
    function AndWhereLike(const ACondition, AParamName, AValue: string): TQueryBuilder;
    function AndWhereEquals(const ACondition, AParamName: string; AValue: Variant): TQueryBuilder;
    function OrderBy(const AOrderBy: string): TQueryBuilder;
    function BuildSelectSQL: string;
    function BuildCountSQL: string;
    procedure ApplyTo(const AQuery: TFDQuery; const APagination: TPagination);
    function Execute(const AConn: TFDConnection; const APagination: TPagination): TPagedResult;
  end;

implementation

procedure ApplyParams(const AQuery: TFDQuery; const AConditions: TList<TFilter>);
var
  LFilter: TFilter;
begin
  for LFilter in AConditions do
  begin
    if VarIsNull(LFilter.ParamValue) then
      AQuery.Params.ParamByName(LFilter.ParamName).Clear
    else if VarIsFloat(LFilter.ParamValue) then
      AQuery.Params.ParamByName(LFilter.ParamName).AsFloat := Double(LFilter.ParamValue)
    else if VarIsOrdinal(LFilter.ParamValue) then
      AQuery.Params.ParamByName(LFilter.ParamName).AsLargeInt := LFilter.ParamValue
    else if VarIsStr(LFilter.ParamValue) then
      AQuery.Params.ParamByName(LFilter.ParamName).AsString := VarToStr(LFilter.ParamValue)
    else
      AQuery.Params.ParamByName(LFilter.ParamName).Value := LFilter.ParamValue;
  end;
end;

{ TPagination }

class function TPagination.FromQuery(const AQuery: TDictionary<string, string>): TPagination;
var
  LPair: TPair<string, string>;
begin
  Result.Limit := 0;
  Result.Offset := 0;
  for LPair in AQuery do
  begin
    if SameText(LPair.Key, 'limit') then
      Result.Limit := StrToIntDef(LPair.Value, 50)
    else if SameText(LPair.Key, 'offset') then
      Result.Offset := StrToIntDef(LPair.Value, 0);
  end;
end;

function TPagination.ToFirebirdSQL: string;
begin
  Result := Format('ROWS %d TO %d', [Offset + 1, Offset + Limit]);
end;

{ TQueryBuilder }

constructor TQueryBuilder.Create(const ASelect, AFrom: string);
begin
  FSelect := ASelect;
  FFrom := AFrom;
  FJoins := TStringBuilder.Create;
  FConditions := TList<TFilter>.Create;
end;

destructor TQueryBuilder.Destroy;
begin
  FJoins.Free;
  FConditions.Free;
  inherited;
end;

function TQueryBuilder.Join(const AJoinClause: string): TQueryBuilder;
begin
  FJoins.AppendLine(AJoinClause);
  Result := Self;
end;

function TQueryBuilder.AndWhere(const ACondition: string; const AParamName: string; AParamValue: Variant): TQueryBuilder;
var
  LFilter: TFilter;
begin
  LFilter.Condition := ACondition;
  LFilter.ParamName := AParamName;
  LFilter.ParamValue := AParamValue;
  FConditions.Add(LFilter);
  Result := Self;
end;

function TQueryBuilder.AndWhereLike(const ACondition, AParamName, AValue: string): TQueryBuilder;
begin
  if AValue.Trim <> '' then
    AndWhere(ACondition, AParamName, '%' + AValue.ToUpper + '%');
  Result := Self;
end;

function TQueryBuilder.AndWhereEquals(const ACondition, AParamName: string; AValue: Variant): TQueryBuilder;
begin
  if VarIsNull(AValue) or (VarIsStr(AValue) and (VarToStr(AValue).Trim = '')) then
    Exit(Self);
  AndWhere(ACondition, AParamName, AValue);
  Result := Self;
end;

function TQueryBuilder.OrderBy(const AOrderBy: string): TQueryBuilder;
begin
  FOrderBy := AOrderBy;
  Result := Self;
end;

function TQueryBuilder.BuildSelectSQL: string;
var
  LFilter: TFilter;
  LSB: TStringBuilder;
begin
  LSB := TStringBuilder.Create;
  try
    LSB.Append(FSelect).Append(' FROM ').Append(FFrom);
    if FJoins.Length > 0 then
      LSB.Append(' ').Append(FJoins.ToString);
    LSB.Append(' WHERE 1 = 1');
    for LFilter in FConditions do
      LSB.Append(' AND ').Append(LFilter.Condition);
    if FOrderBy <> '' then
      LSB.Append(' ORDER BY ').Append(FOrderBy);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TQueryBuilder.BuildCountSQL: string;
var
  LFilter: TFilter;
  LSB: TStringBuilder;
begin
  LSB := TStringBuilder.Create;
  try
    LSB.Append('SELECT COUNT(*) FROM ').Append(FFrom);
    if FJoins.Length > 0 then
      LSB.Append(' ').Append(FJoins.ToString);
    LSB.Append(' WHERE 1 = 1');
    for LFilter in FConditions do
      LSB.Append(' AND ').Append(LFilter.Condition);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TQueryBuilder.ApplyTo(const AQuery: TFDQuery; const APagination: TPagination);
var
  LSQL: string;
begin
  LSQL := BuildSelectSQL;
  if (APagination.Limit > 0) then
    LSQL := LSQL + ' ' + APagination.ToFirebirdSQL;
  AQuery.SQL.Text := LSQL;
  ApplyParams(AQuery, FConditions);
end;

function TQueryBuilder.Execute(const AConn: TFDConnection; const APagination: TPagination): TPagedResult;
var
  LCountQry: TFDQuery;
  LDataQry: TFDQuery;
  LCountSQL: string;
  LDataSQL: string;
begin
  LCountSQL := BuildCountSQL;
  LDataSQL := BuildSelectSQL;
  if APagination.Limit > 0 then
    LDataSQL := LDataSQL + ' ' + APagination.ToFirebirdSQL;

  LCountQry := TFDQuery.Create(nil);
  LDataQry := TFDQuery.Create(nil);
  try
    LCountQry.Connection := AConn;
    LDataQry.Connection := AConn;

    LCountQry.SQL.Text := LCountSQL;
    ApplyParams(LCountQry, FConditions);

    LDataQry.SQL.Text := LDataSQL;
    ApplyParams(LDataQry, FConditions);

    LCountQry.Open;
    Result.Total := LCountQry.Fields[0].AsLargeInt;

    LDataQry.Open;
    Result.Data := LDataQry;
    LDataQry := nil;
  finally
    LCountQry.Free;
    LDataQry.Free;
  end;
end;

end.
