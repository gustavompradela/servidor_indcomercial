# IndComercial REST API

Horse/FireDAC API for the legacy Firebird database. The startup project is `servidor_Indcomercial.dpr`; it registers only the versioned API below. Legacy source remains in the repository but is not registered.

## Configuration

`config.ini` is externalized beside the executable. It contains API port, Firebird connection (`charset=WIN1252`), FireDAC pool limits, Basic Auth credentials, log path/level, and CORS origin. The committed file is a sample only: replace the database path and credentials before running.

## Endpoints

All application endpoints have exactly the `/api/v1` prefix and require HTTP Basic Auth, except:

| Method | Path |
| --- | --- |
| GET | `/health` |
| GET | `/api/v1/info` |
| GET/POST | `/api/v1/colaboradores` |
| GET/PUT | `/api/v1/colaboradores/:id` |
| GET | `/api/v1/usuarios` |
| GET | `/api/v1/usuarios/:cod_usuario` |
| GET | `/api/v1/empresas` |
| GET | `/api/v1/empresas/:cod_empresa/:cod_filial` |
| GET | `/api/v1/empresas/:cod_empresa/filiais/:cod_filial` |
| POST | `/api/v1/estoque/entradas` |
| POST | `/api/v1/estoque/saidas` |
| GET | `/api/v1/estoque/saidas/:id?codEmpresa=<empresa>&codFilial=<filial>` |
| GET/POST | `/api/v1/almoxarifados` |
| GET/PUT/DELETE | `/api/v1/almoxarifados/:cod_almoxarifado` |
| GET/POST | `/api/v1/marcas` |
| GET/PUT/DELETE | `/api/v1/marcas/:cod_marca` |
| GET/POST | `/api/v1/estados` |
| GET/PUT/DELETE | `/api/v1/estados/:cod_pais/:cod_estado` |
| GET/POST | `/api/v1/bairros` |
| GET/PUT/DELETE | `/api/v1/bairros/:cod_pais/:cod_bairro` |
| GET/POST | `/api/v1/municipios` |
| GET/PUT/DELETE | `/api/v1/municipios/:cod_pais/:cod_municipio` |

Lists accept `page` and `pageSize`; `pageSize` is capped at 500. Their response includes `pagination: { page, pageSize, total }`. Parameterized filters are `nome` (all resources), `situacao` (almoxarifados and municipios), `estado` (municipios), and `paisId` (composite-key resources). Writes are committed or rolled back explicitly. PUT preserves every omitted field and rejects primary-key fields in the body. Integrity violations return `409`; exception details are never sent to clients. Errors use `{ "success": false, "error": { "code": "...", "message": "..." } }`.

`GET /api/v1/colaboradores` accepts `nome`, `cpfCnpj`, `codigo`, `ativo`, `page`, and `pageSize`. A colaborador response includes the ERP-style `PAIS`, `ESTADO`, `MUNICIPIO`, `BAIRRO`, `LOGRADOURO_TIPO`, and `LOGRADOURO` name fields alongside their corresponding `COD_*` fields, plus computed `tipos` flags based on records in CLIENTE, FORNECEDOR, REPRESENTANTE, and FUNCIONARIO. Type-specific endpoints remain a subsequent implementation stage because their records are scoped by company and branch.

`POST /api/v1/estoque/entradas` creates an `ESTOQUE_ENTRADA` header and one or more `ITENS` atomically. The request requires `COD_EMPRESA`, `COD_FILIAL`, `DATA`, `COD_ALMOXARIFADO`, and `COD_OPERACAO`; each item requires `COD_PRODUTO`, `COD_ALMOXARIFADO`, `COD_OPERACAO`, `QUANTIDADE`, `QUANTIDADE_ENTRADA`, `VL_UNITARIO`, `VL_MERCADORIA`, and `VL_CUSTO_INSUMO`. The API allocates the header and item codes per company, branch, and entry. Active database triggers update stock, costs, lots, and purchase-order balances. There is no idempotency key in the current schema.

`POST /api/v1/estoque/saidas` creates an `ESTOQUE_SAIDA` header and its `ITENS` in one transaction. It requires `COD_EMPRESA`, `COD_FILIAL`, `COD_ALMOXARIFADO`, `COD_ESTOQUE_MOTIVO`, `COD_OPERACAO`, `DATA` (`YYYY-MM-DD`), and at least one item. Every item requires `COD_PRODUTO`, `QUANTIDADE`, and `VL_UNITARIO`; `COD_ALMOXARIFADO` defaults to the header warehouse. Product repetition is rejected because the ERP item primary key contains `COD_PRODUTO` rather than an item sequence. The database trigger applies the configured negative-stock policy and updates `PRODUTO_ALMOXARIFADO` and daily balance history. This initial endpoint has no idempotency key, list, or cancellation because the legacy schema provides no external identifier or non-destructive cancellation state.

## Primary-Key Allocation

The legacy database does not use a generator, sequence, or API auxiliary sequence table for these resources. Numeric POST allocation is centralized in `Api.Routes` and uses `SELECT COALESCE(MAX(<key>), 0) + 1 FROM <table>` inside the same transaction as the insert. `BAIRRO` and `MUNICIPIO` allocate independently per `COD_PAIS`. Their POST bodies require `COD_PAIS` (and municipio additionally requires `COD_ESTADO`); the generated key supplied by the API is returned in the created record.

Because the ERP can insert concurrently, an insert that gets a FireDAC unique-key violation is retried up to three times only after the generated key is confirmed to exist. Other database errors are not retried. Retries are recorded as `duplicate_key_retry` warnings in the daily log.

## Logs and Service

Daily UTF-8 logs are written to `[log] path` as `api-YYYYMMDD.log`, recording timestamp, method, path, status, elapsed milliseconds, and client IP where the Horse provider supplies it.

This is a console executable, not a Windows service. A deployment plan is to run it under a service wrapper (for example NSSM) with the executable directory as working directory, a dedicated least-privilege account, and restart-on-failure policy. A native service project should be added separately if required.

## Build

Compile with Delphi 12 / `dcc32 servidor_Indcomercial.dpr`, then run the executable beside its configured `config.ini`.
