unit EmpresaRepository;

interface

uses System.Generics.Collections, Data.DB, FireDAC.Comp.Client, Core.QueryBuilder, Core.BaseRepository, Core.JsonHelpers;

type
  TEmpresaRepository = class(TBaseRepository)
  public
    function Listar(const AParams: TDictionary<string, string>): TPagedResult;
    function ObterPorChave(const ACodEmpresa, ACodFilial: Integer): TDataSet;
  end;

implementation

uses DataSet.Serialize, Core.Helpers;

function TEmpresaRepository.Listar(const AParams: TDictionary<string, string>): TPagedResult;
var
  LBuilder: TQueryBuilder;
begin
  LBuilder := TQueryBuilder.Create(
    'SELECT E.COD_EMPRESA, E.COD_FILIAL, E.RAZAO, E.FANTASIA, E.CGC, E.IES,'+
    ' E.IMU, E.FONE, E.CPF, E.EMAIL, E.DT_CADASTRO, E.LOJA, E.SEGMENTO, E.SITE,'+
    ' E.RNTRC, E.SIMPLES, E.REGIME_TRIBUTARIO, E.CEP, E.NUMERO, E.COD_PAIS,'+
    ' E.COD_ESTADO, E.COD_MUNICIPIO, E.COD_BAIRRO, E.COMPLEMENTO, E.ATUALIZAR,'+
    ' E.USA_FORCA_VENDA, E.PRODUTOR_RURAL, E.FABRICANTE, P.NOME AS PAIS,'+
    ' UF.NOME AS ESTADO, M.NOME AS MUNICIPIO, B.NOME AS BAIRRO',
    ' EMPRESA E');
  try
    LBuilder.Join('LEFT JOIN PAIS P ON P.COD_PAIS = E.COD_PAIS ');
    LBuilder.Join('LEFT JOIN ESTADO UF ON UF.COD_ESTADO = E.COD_ESTADO ');
    LBuilder.Join('LEFT JOIN MUNICIPIO M ON M.COD_MUNICIPIO = E.COD_MUNICIPIO');
    LBuilder.Join('LEFT JOIN BAIRRO B ON B.COD_BAIRRO = E.COD_BAIRRO');
    if ContainsKeyCI(AParams, 'RAZAO') then
      LBuilder.AndWhereLike('UPPER(E.RAZAO) LIKE :RAZAO', 'RAZAO', GetValueCI(AParams, 'RAZAO'));
    if ContainsKeyCI(AParams, 'FANTASIA') then
      LBuilder.AndWhereLike('UPPER(E.FANTASIA) LIKE :FANTASIA', 'FANTASIA', GetValueCI(AParams, 'FANTASIA'));
    if ContainsKeyCI(AParams, 'CGC') then
      LBuilder.AndWhereEquals('E.CGC = :CGC', 'CGC', GetValueCI(AParams, 'CGC'));
    LBuilder.OrderBy('E.RAZAO');
    Result := LBuilder.Execute(FConn, TPagination.FromQuery(AParams));
  finally
    LBuilder.Free;
  end;
end;

function TEmpresaRepository.ObterPorChave(const ACodEmpresa, ACodFilial: Integer): TDataSet;
var LQry: TFDQuery;
begin
  LQry := TFDQuery.Create(nil);
  try
    LQry.Connection := FConn;
    LQry.SQL.Text := 'SELECT F.COD_EMPRESA, F.COD_FILIAL, F.RAZAO, F.FANTASIA, F.CEP, F.CGC, F.IES, F.IMU,'+
      ' F.FONE, F.DIRETOR, F.CPF, F.EMAIL, F.DT_CADASTRO, F.SIMPLES, F.DT_FUNDACAO,'+
      ' F.LOJA, F.MENSAGEM, E.FANTASIA AS EMPRESA, F.SEGMENTO, F.NUMERO, F.COD_PAIS, F.COD_LOGRADOURO,'+
      ' F.COD_ESTADO, F.COD_MUNICIPIO, F.COD_BAIRRO, LG.NOME AS LOGRADOURO, P.NOME AS PAIS, UF.NOME AS ESTADO, M.NOME AS MUNICIPIO,'+
      ' B.NOME AS BAIRRO, LT.NOME AS LOGRADOURO_TIPO, F.COD_LOGRADOURO_TIPO, F.SITE, F.RNTRC, (F.SIMPLES_ALIQUOTA+0) AS SIMPLES_ALIQUOTA,'+
      ' F.REGIME_TRIBUTARIO, F.FABRICANTE, F.ATUALIZAR, F.USA_FORCA_VENDA, F.PRODUTOR_RURAL, F.COMPLEMENTO FROM EMPRESA F'+
      ' INNER JOIN EMPRESA E ON E.COD_EMPRESA = F.COD_EMPRESA AND E.COD_FILIAL = 0'+
      ' LEFT JOIN PAIS P ON P.COD_PAIS = F.COD_PAIS'+
      ' LEFT JOIN LOGRADOURO LG ON LG.COD_PAIS = F.COD_PAIS AND LG.COD_LOGRADOURO = F.COD_LOGRADOURO'+
      ' LEFT JOIN ESTADO UF ON UF.COD_PAIS = F.COD_PAIS AND UF.COD_ESTADO = F.COD_ESTADO'+
      ' LEFT JOIN MUNICIPIO M ON M.COD_PAIS = F.COD_PAIS AND M.COD_MUNICIPIO = F.COD_MUNICIPIO'+
      ' LEFT JOIN BAIRRO B ON B.COD_PAIS = F.COD_PAIS AND B.COD_BAIRRO = F.COD_BAIRRO '+
      ' LEFT JOIN LOGRADOURO_TIPO  LT ON LT.COD_PAIS = F.COD_PAIS AND LT.COD_LOGRADOURO_TIPO = F.COD_LOGRADOURO_TIPO'+
      ' WHERE F.COD_EMPRESA = :COD_EMPRESA AND F.COD_FILIAL = :COD_FILIAL';
    LQry.ParamByName('COD_EMPRESA').AsInteger := ACodEmpresa;
    LQry.ParamByName('COD_FILIAL').AsInteger := ACodFilial;
    LQry.Open;
    Result := LQry;
  except LQry.Free; raise; end;
end;

end.
