# Contexto do Projeto da API

## 1. Visao geral

`servidor_indcomercial` e uma API REST em Delphi para um banco Firebird legado. O executavel e de console (`servidor_Indcomercial.dpr`) e a API efetivamente exposta esta em `/api/v1`.

O codigo possui duas implementacoes:

- **Ativa:** `src/api/Api.Routes.pas`, registrada pelo `.dpr`. Implementa um CRUD generico, autenticacao Basic, CORS, logs e seis recursos.
- **Legada/inativa:** `src/core` e `src/modules/*` contem repositories e rotas por recurso. Essas units **nao sao usadas nem registradas** por `servidor_Indcomercial.dpr`; portanto, suas rotas nao devem ser consideradas disponiveis no processo atual.

Nao ha Models, DTOs, Controllers ou Services na implementacao ativa. A camada HTTP, a definicao do recurso, o SQL e a serializacao estao concentrados em `Api.Routes`.

## 2. Stack tecnologica

| Item | Evidencia/uso |
|---|---|
| Linguagem | Object Pascal / Delphi |
| Delphi | Delphi 12, conforme `README.md`; o `.dproj` e de console e suporta Win32, Linux64 e Android64 |
| HTTP | Horse `^3.2.0` |
| JSON no Horse | `horse-jhonson` `^1.2.1`, instalado como middleware no inicio |
| Banco | Firebird, SQL Dialect 1 |
| Acesso a dados | FireDAC (`TFDConnection`, `TFDQuery`, driver `TFDPhysFBDriverLink`) |
| Pool | Pool de conexoes FireDAC via connection definition `IndComercialApiPool` |
| CORS | `horse-cors` `^1.0.8` |
| Serializacao disponivel | `dataset-serialize` `^2.5.9`; usado somente pelo codigo legado/inativo |
| Configuracao | `System.IniFiles` / `TIniFile` |
| Log ativo | Implementacao propria com `System.IOUtils`, arquivos UTF-8 |

`horse-compression`, `horse-logger`, `handle-exception` e `horse-utils-clientip` estao no diretorio `modules` e no search path, mas nao sao referenciados pelo executavel/API ativa.

## 3. Estrutura de diretorios

| Caminho | Responsabilidade |
|---|---|
| `servidor_Indcomercial.dpr` | Entrada do executavel e bootstrap ativo |
| `servidor_Indcomercial.dproj` | Projeto Delphi e search paths |
| `src/api` | Configuracao, pool FireDAC e API HTTP ativa |
| `src/core` | Infraestrutura e CRUD generico legado/inativo |
| `src/modules/<recurso>` | Rotas e repositories legados/inativos por recurso |
| `modules` | Codigo-fonte de dependencias vendorizadas pelo Boss |
| `database/migrations` | Script de sequencia, marcado para revisao do DBA e nao executado pela API |
| `postman` | Collection e environment de teste local |
| `logs` | Destino configuravel dos logs em runtime |
| `config.ini` | Configuracao ativa, lida ao lado do executavel |
| `acesso.ini` | Configuracao usada somente pelo gerenciador de conexoes legado |

Arquivos em `__history`, `.dcu`, `.exe`, `.bak` e fontes das dependencias nao fazem parte da implementacao funcional da API e nao devem guiar alteracoes de negocio.

## 4. Arquitetura

A arquitetura atual e pragmatica e centralizada, nao Clean Architecture, MVC, DDD ou uma separacao Controller-Service-Repository.

`TResource` em `Api.Routes` descreve metadados de cada recurso: caminho, tabela, chaves, campos permitidos, obrigatorios no POST e estrategia de alocacao. `AddResource` transforma esses metadados em cinco handlers Horse. O procedimento `Handle` gera SQL, faz bind, executa transacoes e monta JSON.

O codigo legado aplica uma estrutura diferente: `*Routes` -> `*Repository` -> `TBaseRepository`/`TConnectionManager`, com `IRepository<T>` e `TQueryBuilder`. Ele nao e o padrao executado atualmente. Nao misture os dois fluxos em novos endpoints sem decisao explicita.

## 5. Inicializacao da aplicacao

Fluxo real de `servidor_Indcomercial.dpr`:

```text
programa console
-> TApiConfig.Create / Load(<diretorio-do-exe>\config.ini)
-> TApiDatabase.Create(Config)
-> cria driver Firebird e connection definition/pool FireDAC
-> THorse.Use(Jhonson)
-> RegisterApiRoutes(Config, Database)
-> THorse.Listen(Config.Port)
```

`RegisterApiRoutes` salva `Config` e `Database` em globais da unit, cria o lock de log, registra CORS, middleware global de excecao, middleware de log, middleware de Basic Auth, rotas publicas e recursos. A porta vem de `[api] port` (valor padrao em codigo: `9000`; exemplo atual: `9001`).

`Database` e `Config` sao liberados em `finally` somente quando `THorse.Listen` retorna. Nao ha DataModule.

## 6. Configuracao

O unico arquivo de configuracao lido pelo executavel atual e `config.ini`, sempre ao lado do `.exe`. Nunca registrar valores reais de credenciais em documentacao, codigo ou logs.

```ini
[api]
port=9001

[database]
server=<DB_SERVER>
port=3050
database=<DB_DATABASE_PATH>
user=<DB_USER>
password=<DB_PASSWORD>
charset=WIN1252

[pool]
maximum_items=60
cleanup_timeout=30000
expire_timeout=90000
connect_timeout=5000

[auth]
basic_user=<API_USER>
basic_password=<API_PASSWORD>

[log]
path=logs
level=info

[cors]
origin=*
```

`cleanup_timeout`, `expire_timeout` e `connect_timeout` sao milissegundos para o pool/FireDAC. `level` aceita na pratica `info`, `warn` e `error`: `warn` omite infos; `error` registra somente erros. `acesso.ini` tem formato distinto (`[CONEXAO]`) e e consumido exclusivamente por `Core.Connection`, que esta inativo.

## 7. Banco de dados

- Banco: Firebird; `README.md` e contexto existente indicam Firebird 5, mas a versao do servidor nao e validada pelo codigo.
- Driver: FireDAC Firebird (`DriverID=FB`), `TFDPhysFBDriverLink`.
- Dialeto: `SQLDialect=1` em `Api.Database`.
- Charset: configuravel, padrao `WIN1252`.
- Definicao FireDAC: `IndComercialApiPool`, adicionada a `FDManager.ConnectionDefs` em `TApiDatabase.Create`.
- Pool: `Pooled=True`, maximo/limpeza/expiracao configuraveis.
- Conexao por requisicao: `TApiDatabase.NewConnection` cria `TFDConnection`, aponta para a definition e desativa `AutoCommit`.
- Queries: `TFDQuery.Create(nil)`, com `Connection` atribuido e `ParamByName` para valores recebidos.
- Escritas ativas: `StartTransaction`, `ExecSQL`, `Commit`; qualquer excecao em `Handle` faz `Rollback` se houver transacao.

Nao ha DataModule, ORM, migration runner, teste de conexao durante bootstrap ou pool implementado manualmente. O endpoint `/health` ativo nao consulta o banco; apenas retorna `success/status`.

## 8. Regras do banco legado

O banco usa identificadores com prefixo `COD_`, inclusive chaves compostas:

- `ESTADO`: `COD_PAIS`, `COD_ESTADO`.
- `BAIRRO`: `COD_PAIS`, `COD_BAIRRO`.
- `MUNICIPIO`: `COD_PAIS`, `COD_MUNICIPIO`.

Para os POSTs ativos que precisam de codigo, a API usa `ProximoCodigo` em `Api.Routes`. O banco legado nao usa generator, sequence nem tabela auxiliar de sequencia neste fluxo.

Alocacao ativa:

```sql
SELECT COALESCE(MAX(<CAMPO_CHAVE>), 0) + 1 AS PROXIMO_CODIGO
FROM <TABELA>
```

Ela ocorre na mesma transacao do `INSERT`. `ALMOXARIFADO` e `MARCA` usam o maximo global da tabela. `BAIRRO` e `MUNICIPIO` usam `WHERE COD_PAIS=:COD_PAIS`, portanto o codigo e independente por pais. Tabela, campo de chave e escopo sao metadados internos de `TResource`; nunca sao recebidos por HTTP.

O ERP legado tambem pode gravar usando este criterio. Em `EFDDBEngineException` classificada pelo FireDAC como `ekUKViolated`, a API confirma se a chave gerada ja existe e tenta novamente, no maximo tres vezes. Outros erros de banco nao sao repetidos. Cada retry gera evento `duplicate_key_retry` no log diario. O codigo legado/inativo tambem contem `MAX()+1` duplicado, mas nao e chamado pelo executavel atual e nao deve ser usado como referencia.

## 9. Autenticacao e seguranca

O middleware em `Api.Routes.RegisterApiRoutes` protege toda rota, exceto `GET /health` e `GET /api/v1/info`:

```text
Authorization: Basic <base64(usuario:senha)>
-> decodificacao Base64
-> comparacao direta com [auth] basic_user/basic_password
-> Next ou HTTP 401 + WWW-Authenticate
```

Nao ha JWT, Bearer token, API key, usuarios no banco, perfis/autorizacao por rota ou rate limit na API ativa. Basic Auth deve ser usado apenas sob TLS, mas TLS nao e configurado por este executavel.

CORS permite a origem configurada; o default e `*`. Os headers permitidos sao `Authorization, Content-Type` e os metodos sao `GET,POST,PUT,DELETE,OPTIONS`.

Pontos de atencao: credenciais ficam em texto claro no INI, Basic Auth e apenas codificacao Base64, CORS aberto por default e nao ha limitacao de tentativas. O projeto tambem possui credenciais em arquivos locais existentes; nao propagar esses valores.

## 10. Middlewares

Ordem de registro ativo:

1. `Jhonson` no `.dpr`.
2. `CORS` configurado por `HorseCORS`.
3. Middleware anonimo de excecao geral: escreve `api-errors.log` e retorna `500` sem detalhe interno.
4. Middleware anonimo de duracao/log: mede `TStopwatch` e chama `WriteRequestLog` em `finally`.
5. Middleware anonimo de Basic Auth.

`Horse.HandleException`, `Horse.Logger` e providers de logger existem como dependencias locais, mas nao estao ligados a `THorse.Use` na API ativa.

## 11. Rotas

`AddResource` registra o conjunto padrao para cada recurso: `GET` lista, `GET` por chave, `POST`, `PUT` e `DELETE`. Todas as rotas abaixo, exceto `health` e `info`, exigem Basic Auth.

| Recurso/tabela | Rotas |
|---|---|
| Health | `GET /health` (publica) |
| Info | `GET /api/v1/info` (publica) |
| `ALMOXARIFADO` | `/api/v1/almoxarifados`, `/:cod_almoxarifado` |
| `MARCA` | `/api/v1/marcas`, `/:cod_marca` |
| `ESTADO` | `/api/v1/estados`, `/:cod_pais/:cod_estado` |
| `BAIRRO` | `/api/v1/bairros`, `/:cod_pais/:cod_bairro` |
| `MUNICIPIO` | `/api/v1/municipios`, `/:cod_pais/:cod_municipio` |
| `COLABORADOR` | `/api/v1/colaboradores`, `/:id` (GET/POST/PUT; sem DELETE) |

Os metodos de item sao `GET`, `PUT` e `DELETE`; os de colecao sao `GET` e `POST`.

## 12. Controllers

Nao existem classes Controller na API ativa. Callbacks anonimos Horse chamam diretamente `Handle(R, Req, Res, Action)` em `Api.Routes`. `AddResource` e o ponto de registro equivalente a um controller generico.

As units `*Routes.pas` legadas se parecem com controllers, mas nao estao registradas pelo bootstrap ativo.

## 13. Services

Nao existe camada Service ativa ou legada nomeada como service. Regras de HTTP, validacao estrutural, SQL, transacao e serializacao estao no handler ativo ou diretamente nos repositories legados.

## 14. Repositories

A API ativa nao possui repositories: `Handle` usa `TFDQuery` diretamente.

O codigo legado possui `TBaseRepository`, que obtinha conexoes de `TConnectionManager`, e repositories por modulo como `TProdutoRepository`, `TMarcaRepository` e `TInventarioRepository`. Eles usam `IRepository<T>` quando o identificador e simples. Como esse fluxo nao e importado pelo `.dpr`, nao acrescentar funcionalidade ativa nele esperando exposicao HTTP.

## 15. Models e DTOs

Nao ha entidades/classes Model nem DTOs na API ativa. O contrato de entrada e `TJSONObject`, obtido por `Req.Body<TJSONObject>`. Os nomes de propriedades aceitos sao os nomes de coluna em maiusculas descritos em `TResource`.

Na saida, `RowJson` percorre os `TField` de `TFDQuery`; `NativeFieldJson` preserva inteiros, numeros, booleanos e `null`, e serializa outros tipos como texto. Uma lista retorna um objeto envelope:

```json
{
  "success": true,
  "data": [],
  "pagination": { "page": 1, "pageSize": 50, "total": 0 }
}
```

Um item retornado por GET/POST e um objeto de colunas, sem envelope. PUT/DELETE bem-sucedidos retornam `204` sem body. `dataset-serialize` (`ToJSONObject`, `ToJSONArray`) e usado somente pelo legado.

## 16. Endpoints existentes

### Gerais

| Metodo/rota | Retorno | Codigos |
|---|---|---|
| `GET /health` | `{"success":true,"status":"ok"}` | 200 |
| `GET /api/v1/info` | `{"success":true,"version":"v1"}` | 200 |

### Recursos ativos genericos

| Recurso | Chave/parametros | Campos de body/retorno | Regras de POST |
|---|---|---|---|
| Almoxarifados / `ALMOXARIFADO` | `cod_almoxarifado`; filtros `nome`, `situacao`, `page`, `pageSize` | `COD_ALMOXARIFADO,NOME,LOCALIZACAO,SITUACAO` | `MAX(COD_ALMOXARIFADO)+1`, com ate tres retries por colisao confirmada |
| Marcas / `MARCA` | `cod_marca`; filtros `nome`, paginação | `COD_MARCA,NOME,ATUALIZAR` | `MAX(COD_MARCA)+1`, com ate tres retries por colisao confirmada |
| Estados / `ESTADO` | `cod_pais/cod_estado`; filtros `paisId`, `nome`, paginação | `COD_PAIS,COD_ESTADO,NOME,ICMS,REGIAO_ECONOMICA,COD_IBGE,IBSCBS_COMPOR_BASE` | exige `COD_PAIS,COD_ESTADO`; sem alocador |
| Bairros / `BAIRRO` | `cod_pais/cod_bairro`; filtros `paisId`, `nome`, paginação | `COD_PAIS,COD_BAIRRO,NOME,COD_REGIAO` | exige `COD_PAIS`; `MAX(COD_BAIRRO)+1` por pais, com retry |
| Municipios / `MUNICIPIO` | `cod_pais/cod_municipio`; filtros `paisId`, `nome`, `situacao`, `estado`, paginação | `COD_PAIS,COD_ESTADO,COD_MUNICIPIO,NOME,SITUACAO,CEP,DDD,COD_IBGE,ALIQUOTA_FRETE,ATUALIZAR` | exige `COD_PAIS,COD_ESTADO`; `MAX(COD_MUNICIPIO)+1` por pais, com retry |

Os metodos registrados para cada uma das tabelas acima sao os seguintes; todos chamam o mesmo handler `Api.Routes.Handle`, sem Controller, Service ou Repository intermediario:

| Metodo | Padrao de rota | Parametros/body | Retorno |
|---|---|---|---|
| GET | `/api/v1/<recurso>` | filtros permitidos, `page`, `pageSize` | envelope de lista, 200 |
| GET | `/api/v1/<recurso>/<chave...>` | todas as partes da chave na rota | objeto da linha, 200; 404 se ausente |
| POST | `/api/v1/<recurso>` | objeto JSON com os campos da tabela; chaves alocadas sao sobrescritas | objeto criado, 201 |
| PUT | `/api/v1/<recurso>/<chave...>` | objeto JSON parcial, sem campos da chave | sem body, 204; 404 se ausente |
| DELETE | `/api/v1/<recurso>/<chave...>` | todas as partes da chave na rota | sem body, 204; 404 se ausente |

Filtros sao parametrizados. `page` inicia em 1; `pageSize` tem default 50 e limite 500. Valores invalidos sao normalizados para 1 em vez de retornarem erro. O corpo do PUT e parcial, mas campos de chave no body sao rejeitados.

### Colaboradores

`Api.Colaboradores` implementa a primeira etapa do cadastro de colaboradores. `COLABORADOR` possui a PK global numerica `COD_COLABORADOR`; o POST gera o codigo por `TApiCodeGenerator.NextCode('COLABORADOR', 'COD_COLABORADOR')`, no mesmo modelo `MAX()+1` com retry por chave unica do CRUD ativo. O POST exige `NOME`; o PUT e parcial e nao permite `COD_COLABORADOR` no body.

Os campos expostos nesta etapa sao os dados gerais confirmados no banco: endereco, identificacao (`CGC`, `IES`), contato, situacao e campos basicos de classificacao. `GET /api/v1/colaboradores/:id` e listagem retornam `tipos` calculados com `EXISTS` para CLIENTE, FORNECEDOR, REPRESENTANTE e FUNCIONARIO. Os sub-recursos de tipo ainda nao estao registrados: suas chaves incluem `COD_EMPRESA` e `COD_FILIAL` alem do codigo do colaborador e devem ser implementados nas etapas seguintes.

Codigos esperados nos recursos ativos: `200`, `201`, `204`, `400` (`INVALID_JSON`, `INVALID_KEY` ou `VALIDATION_ERROR`), `401`, `404`, `409` para excecao FireDAC, `500` e `503` para alocador indisponivel. Erros ativos usam:

```json
{
  "success": false,
  "error": { "code": "VALIDATION_ERROR", "message": "..." }
}
```

### Padrao SQL ativo

O SQL de CRUD e construido em `Handle` a partir de nomes fixos declarados em `TResource`. As listas executam um `SELECT COUNT(*)` e um `SELECT <fields> FROM <table>`, com `WHERE` por filtros suportados, `ORDER BY` nas chaves e paginacao Firebird `ROWS <inicio> TO <fim>`. Itens usam `WHERE CHAVE=:CHAVE`; POST usa `INSERT`; PUT monta apenas colunas presentes no body; DELETE usa a chave.

Valores de rota, query string e JSON sao enviados por `TFDQuery.ParamByName`; nao foi identificado SQL ativo concatenando valores da requisicao. A concatenacao de tabela, campos, chaves, filtros estruturais e limites de `ROWS` usa somente metadados internos ou inteiros normalizados. Qualquer futuro SQL dinamico que use nomes/trechos vindos da requisicao deve ser tratado como risco de SQL Injection e evitado.

### Rotas presentes no codigo legado, mas inativas

As seguintes rotas sao declaradas em `src/modules`, com prefixo `v1` (sem `/api`) em `Core.Helpers.C_PREFIX`, mas nao sao chamadas por `Api.Routes` nem pelo `.dpr`: `usuarios` (incluindo `POST /v1/usuarios/login`), `produtos`, `almoxarifados`, `marcas`, `unidades-medida`, `tabelas-preco`, `tabelas-preco/:id/produtos`, `estoque`, `inventarios` e `empresas`. Nao documentar essas rotas como contrato ativo nem tentar corrigi-las como parte de uma alteracao de recurso ativo.

## 17. Fluxo de uma requisicao

Referencia: `POST /api/v1/marcas`.

```text
Horse recebe requisicao
-> Jhonson processa JSON
-> CORS -> excecao global -> cronometro/log -> Basic Auth
-> callback criado por AddResource(TResource para MARCA)
-> Handle(..., Action=2)
-> GDatabase.NewConnection / TFDConnection conectada ao pool
-> inicia transacao
-> ProximoCodigo executa MAX(COD_MARCA)+1
-> INSERT INTO MARCA (...) com parametros FireDAC
-> Commit
-> SELECT por COD_MARCA
-> RowJson le TFDQuery e SendJson responde HTTP 201
-> middleware registra metodo, path, status, tempo e IP
```

As units/metodos envolvidos sao `servidor_Indcomercial.dpr`, `TApiConfig.Load`, `TApiDatabase.Create/NewConnection`, `RegisterApiRoutes`, `AddResource`, `Handle`, `ProximoCodigo`, `RowJson` e `SendJson`.

## 18. Tratamento de erros

`EApiError` transporta status e codigo conhecido. `Handle` captura:

- `EApiError`: rollback se necessario e resposta controlada.
- `EFDDBEngineException`: rollback, append de detalhe interno em `api-errors.log` e `409 CONFLICT` generico ao cliente.
- Demais `Exception`: rollback, detalhe no log e `500 INTERNAL_ERROR` generico.

O middleware global repete a protecao para excecoes que escapem do handler. `EHorseCallbackInterrupted` e relancada. Erros internos nao sao expostos ao cliente pela API ativa.

## 19. Logs

`WriteRequestLog` cria o diretorio configurado e grava diariamente `api-YYYYMMDD.log`, em UTF-8. Formato real:

```text
yyyy-mm-dd hh:nn:ss.zzz level=<info|warn|error> method=<METHOD> path=<PATH> status=<STATUS> elapsedMs=<MS> ip=<IP> error=<CODE>
```

`api-errors.log` recebe `ClasseDaExcecao: mensagem` para erros FireDAC e gerais. Nao ha rotacao/tamanho maximo para esse arquivo; a unica separacao automatica e diaria para logs de requisicao. O acesso ao arquivo diario usa `TMonitor` sobre `GLogLock`; o append de `api-errors.log` nao usa esse lock.

## 20. Execucao como servico

O projeto e `{$APPTYPE CONSOLE}` e nao contem `TService`, instalador, comandos de servico ou rotina de parada. `README.md` sugere executar sob wrapper externo, como NSSM, com diretorio de trabalho do executavel, conta de menor privilegio e reinicio em falha. Nao ha implementacao nativa de Windows Service a documentar.

## 21. Convencoes de desenvolvimento

- Units usam PascalCase com pontos por camada: `Api.Config`, `Api.Database`, `Api.Routes`, `Core.*`.
- Classes com prefixo `T`; excecoes com `E`; campos privados com `F` no codigo legado.
- Tabelas e campos SQL em maiusculas, com `COD_` para identificadores.
- Rotas ativas sao plurais, kebab-case e prefixadas por `/api/v1`.
- SQL ativo e montado por metadados internos de `TResource`; valores externos usam parametros FireDAC.
- Objetos criados manualmente usam `try/finally` e `.Free` na maior parte do codigo.
- O handler ativo aceita campos ausentes no PUT e os preserva; `null` explicito limpa o parametro de banco.
- A resposta de lista ativa usa envelope `success/data/pagination`; item usa objeto simples; erro usa `success:false/error`.

## 22. Como criar um novo endpoint

Para um novo CRUD equivalente aos recursos ativos, use `Api.Routes.pas` como referencia e **nao** crie Model/DTO/Service/Repository sem necessidade: o padrao atual e adicionar um `AddResource(Resource(...))` em `RegisterApiRoutes`.

Antes disso, confirmar com o banco: nome da tabela, todos os campos expostos, chave simples/composta, campos obrigatorios e como e gerado cada codigo. Configure `Path`, `TableName`, `KeyFields`, `Fields`, `RequiredOnPost`, `Allocator` e `ScopedAllocator` de acordo com esse contrato.

- Sem codigo gerado: `Allocator=''`.
- Codigo global: nome do campo numerico interno em `Allocator`; `ProximoCodigo` consulta o maximo da propria tabela.
- Codigo por pais: `ScopedAllocator=True`, chave contendo `COD_PAIS`; `ProximoCodigo` aplica o filtro por pais.

Use `municipios` como referencia para chave composta com alocacao por pais e `marcas` para chave numerica simples. Verifique primeiro se o script de sequencia ja foi aprovado/aplicado pelo DBA. Se o recurso exigir joins, regras de negocio, autorizacao distinta ou um contrato diferente do CRUD generico, a extensao precisa ser desenhada deliberadamente; nao existe camada Service pronta para isso.

## 23. Pontos criticos que nao devem ser alterados sem analise

- O banco Firebird legado usa SQL Dialect 1 e charset configuravel (default `WIN1252`).
- Nao criar generator, sequence ou tabela auxiliar para este fluxo sem autorizacao explicita.
- Codigos de `BAIRRO` e `MUNICIPIO` sao alocados no escopo de `COD_PAIS`.
- Nao implementar `MAX()+1` manualmente em um endpoint/repository novo; reutilizar `ProximoCodigo` e o retry centralizados em `Api.Routes`.
- Preservar chaves compostas nos filtros, `WHERE`, rotas e ordenacao.
- `config.ini` deve ficar ao lado do executavel e contem segredos; nao o versionar com valores produtivos.
- A API ativa depende do pool `IndComercialApiPool`; o gerenciador `PooledFB` do legado e outro fluxo.
- Manter contratos de resposta, principalmente envelope de listas e erro sem detalhe interno.
- `PUT` atual e parcial e nao permite mudar chaves primarias pelo body.
- Basic Auth e CORS sao globais; qualquer mudanca altera todas as rotas.

## 24. Melhorias futuras identificadas

### Alta

- O codigo legado/inativo usa `MAX()+1` para varias chaves sem o retry centralizado. Se qualquer parte dele voltar a ser registrada, adaptar para o mecanismo ativo antes de expor escrita concorrente.
- O arquivo de configuracao e o environment do Postman existentes contem credenciais em texto claro. Remover segredos de artefatos compartilhados, rotacionar os valores expostos e usar mecanismo de distribuicao de segredos apropriado.

### Media

- A API ativa concentra toda a implementacao em `Api.Routes`; extrair unidades por dominio somente se a quantidade/regra de endpoints justificar, preservando o contrato atual.
- A validacao ativa verifica apenas presencia de campos listados em `RequiredOnPost`; hoje, `NOME` nao e obrigatorio para `MARCA` e `ALMOXARIFADO`. Confirmar constraints/regras do banco antes de reforcar validacao.
- O endpoint `health` nao verifica conectividade Firebird, embora exista `HealthJson` legado que executa `SELECT 1 FROM RDB$DATABASE` e nao esteja conectado ao endpoint ativo.
- `api-errors.log` nao possui criacao garantida do diretorio, lock nem rotacao. Uma falha de escrita pode mascarar um tratamento de erro.
- A API nao declara TLS, rate limit, timeout HTTP, autorizacao por permissao ou comparacao de segredo em tempo constante.
- O bloco de middleware de excecao e o handler fazem append manual de logs; centralizar o tratamento reduziria duplicidade quando houver manutencao.

### Baixa

- Consolidar ou remover o codigo legado inativo apos decisao de produto, para reduzir ambiguidade entre `/v1` e `/api/v1`.
- Adicionar testes automatizados para autenticacao, CORS, CRUD, chaves compostas, transacao/rollback, alocacao concorrente e contratos JSON.
- Documentar formalmente tipos, limites, constraints e relacoes do schema Firebird; eles nao podem ser inferidos integralmente apenas do codigo.

### Validacao manual da geracao de codigo

O projeto nao possui testes automatizados proprios para esta API. Antes de liberar uma versao que altere inclusoes, validar manualmente em ambiente de teste: tabela vazia gera codigo `1`; tabela com maior codigo `N` gera `N+1`; `BAIRRO` e `MUNICIPIO` calculam o maximo somente dentro de `COD_PAIS`; e uma insercao concorrente do ERP que ocupe o codigo calculado faz a API registrar `duplicate_key_retry`, recalcular e retornar o codigo efetivamente inserido. Repetir tres colisoes consecutivas deve encerrar com erro de banco, sem retry adicional.

## 25. Instrucoes para IA

1. Leia este arquivo primeiro.
2. Analise apenas os arquivos relacionados a alteracao solicitada.
3. Nao leia o projeto inteiro sem necessidade.
4. Preserve a arquitetura existente.
5. Evite grandes refatoracoes.
6. Nao altere o banco legado sem autorizacao.
7. Preserve compatibilidade com Delphi 12 e FireDAC/Firebird atuais.
8. Use queries parametrizadas para todos os valores externos.
9. Para nova chave primaria numerica compativel, reutilize `ProximoCodigo` e o retry centralizados; nao implemente `MAX()+1` manualmente no endpoint/repository.
10. Preserve o padrao de retorno JSON ativo.
11. Use endpoints ativos semelhantes como referencia, especialmente `municipios` e `marcas`.
12. Antes de criar estrutura nova, verifique se ja existe algo equivalente e se ele esta realmente conectado ao bootstrap ativo.
13. Nao introduza bibliotecas sem necessidade.
14. Se houver duvida de regra de negocio, schema, obrigatoriedade ou chave, documente/pergunte antes de assumir comportamento.
15. Prefira alteracoes pequenas, isoladas e compativeis com o legado.
16. Nao use as rotas/repositories em `src/modules` como padrao ativo sem registrar explicitamente essa decisao.

## Fontes principais desta documentacao

- `servidor_Indcomercial.dpr`
- `servidor_Indcomercial.dproj`
- `boss.json`
- `README.md`
- `config.ini` e `acesso.ini` (valores sensiveis omitidos)
- `src/api/Api.Config.pas`
- `src/api/Api.Database.pas`
- `src/api/Api.CodeGenerator.pas`
- `src/api/Api.Colaboradores.pas`
- `src/api/Api.Routes.pas`
- `database/migrations/001_api_sequencia_codigo_REVIEW_ONLY.sql`
- `src/core/*.pas` e `src/modules/*/*Routes.pas`, `*Repository.pas` para distinguir o legado inativo
- `postman/IndComercial API.postman_collection.json`

## Limites da analise

O schema completo do Firebird, suas constraints, triggers, generators/sequences legadas, permissoes, dados e configuracao de servidor nao estao no repositorio e nao foram inferidos. Antes de aplicar o gerador centralizado a uma nova tabela, confirmar diretamente com o DBA/ERP se a chave e numerica, se e gerada pela propria tabela e qual e o escopo correto para chaves compostas.
