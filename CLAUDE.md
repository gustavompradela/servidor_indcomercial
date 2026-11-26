# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## O que é

API REST (console, não é serviço Windows) em **Delphi 12** + **Horse** + **FireDAC** sobre um banco Firebird legado do ERP (SQL Dialect 1, charset WIN1252). Entrada: `servidor_Indcomercial.dpr`. Documentação detalhada já existe em `README.md` (endpoints), `PROJECT_CONTEXT.md` (arquitetura) e `API_CONTEXT.md` — consulte-os em vez de redescobrir.

**Atenção:** este projeto é Delphi 12 (units com `System.SysUtils`, métodos anônimos, etc.). As regras de "somente sintaxe Delphi 7 / cp1252 / CRLF" do CLAUDE.md global **não se aplicam** aqui. Os fontes em `src/api` são UTF-8; mantenha o encoding e as quebras de linha já usados em cada arquivo ao editar.

## Build e execução

- Não há testes automatizados nem lint. Compilar pela IDE ou `dcc32`/MSBuild: `msbuild servidor_Indcomercial.dproj` (o `.dproj` é console; usa Boss para dependências, `boss.json`, fontes vendorizadas em `modules/`). Não há compilador Delphi na máquina do Claude: avisar que a compilação deve ser feita pelo usuário.
- Executar: o `.exe` lê `config.ini` **ao lado do executável** (porta, Firebird, pool, Basic Auth, log, CORS). Dev: `http://localhost:9001` (a 9000 é ocupada por outra integração); `GET /health` responde sem tocar no banco.
- `teste/` tem scripts de carga (k6) e `postman/` tem collection/environment para testes manuais.
- `config.ini`, `PROJECT_CONTEXT.md`/`API_CONTEXT.md` contêm credenciais de desenvolvimento: nunca replicar esses valores em código, logs ou commits novos.

## Arquitetura (implementação ativa)

Tudo que é registrado fica em `src/api`:

- `Api.Config` / `Api.Database`: leitura do INI; pool FireDAC (`IndComercialApiPool`), uma `TFDConnection` por requisição via `NewConnection`, AutoCommit desligado.
- `Api.Routes`: middlewares (Jhonson no `.dpr`, CORS, captura de exceção → 500 sem detalhes, log de requisição diário, Basic Auth — exceto `/health` e `/api/v1/info`) e um **CRUD genérico dirigido por metadados**: `TResource` (caminho, tabela, chaves, campos permitidos, obrigatórios no POST, escopo de alocação) → `AddResource` registra GET lista/GET item/POST/PUT/DELETE. Para um recurso simples novo, basta adicionar um `AddResource(Resource(...))` ao final de `RegisterApiRoutes`.
- Módulos com lógica própria, registrados em `RegisterApiRoutes`: `Api.Colaboradores` (inclui flags `tipos` derivadas de CLIENTE/FORNECEDOR/REPRESENTANTE/FUNCIONARIO), `Api.EstoqueEntradas`, `Api.EstoqueSaidas` (cabeçalho + itens numa única transação; triggers do banco atualizam estoque), `Api.CodeGenerator`.
- Convenções: SQL parametrizado (`ParamByName`), escritas com `StartTransaction`/`Commit` e `Rollback` em exceção, violações de integridade → 409, erros no formato `{success:false,error:{code,message}}`, listas paginadas (`page`, `pageSize` ≤ 500), PUT preserva campos omitidos e rejeita chaves no corpo.
- Chaves numéricas: o banco legado não tem generator; o POST usa `SELECT COALESCE(MAX(chave),0)+1` na mesma transação do INSERT (`ProximoCodigo`), com até 3 retentativas em violação de UK (logadas como `duplicate_key_retry`). `BAIRRO`/`MUNICIPIO` alocam por `COD_PAIS`. Obs.: `API_CONTEXT.md` ainda descreve uma tabela `API_SEQUENCIA_CODIGO`; isso está desatualizado em relação ao código.

## Código legado inativo

`src/core` e `src/modules/*` (Repository/Routes por recurso, `Core.*`) ainda estão listados no `uses` do `.dpr`, mas **não são registrados**. Não use como referência nem misture com o fluxo ativo ao criar endpoints. `__history`, `__recovery`, `.dcu`, `.bak` e `modules/` (dependências Boss) não são código funcional.
