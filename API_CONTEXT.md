# Contexto Da API IndComercial

## Projeto

- Diretorio: `C:\Projetos\Delphi\servidor_indcomercial`
- Executavel: `servidor_Indcomercial.exe`
- Framework: Delphi 12, Horse e FireDAC
- Banco: Firebird 5, SQL Dialect 1, charset WIN1252
- Banco de desenvolvimento: `C:\Alphasis\tabelas\indcomercial.fdb`

## Execucao Atual

- URL: `http://localhost:9001`
- Health check: `GET /health`
- API: `/api/v1`
- Processo de outra integracao ocupa a porta 9000 (`SuriIntegracao.exe`); por isso esta API usa 9001.

## Credenciais De Desenvolvimento

Estas credenciais sao locais e temporarias. Nao publicar este arquivo em repositorios remotos.

```text
Firebird
  Usuario: SYSDBA
  Senha: <SENHA_FIREBIRD>

HTTP Basic
  Usuario: api
  Senha: <SENHA_API>
```

As mesmas configuracoes estao em `config.ini`.

## Sequencia De Codigos

A tabela `API_SEQUENCIA_CODIGO` foi criada no banco com o dominio `D_VARCHAR_60`:

```text
ALMOXARIFADO = 3
MARCA = 1
BAIRRO:1 = 1760
MUNICIPIO:1 = 5578
```

A API deve reservar codigos com `UPDATE ... RETURNING` dentro da mesma transacao do INSERT. Nao usar `MAX(CODIGO) + 1` no fluxo normal.

## Estado Da Validacao

- O projeto compila pelo `.dproj` usando MSBuild/Delphi 12.
- `GET /health` responde HTTP 200 na porta 9001.
- A rota protegida `/api/v1/marcas` ainda retorna HTTP 500 e precisa de depuracao adicional antes de liberar a API para uso.
- Nao utilizar os POSTs em producao ate que essa falha seja resolvida e os CRUDs sejam validados.

## Arquivos Principais

- `src/api/Api.Config.pas`: configuracao centralizada.
- `src/api/Api.Database.pas`: conexao FireDAC e pool.
- `src/api/Api.Routes.pas`: rotas, autenticacao, CRUDs, respostas e logs.
- `database/migrations/001_api_sequencia_codigo_REVIEW_ONLY.sql`: historico da migration de sequencias.
