# Registros do dogfooding

Cópia versionada dos registros de auditoria e de evidência dos runs de
dogfooding, para que o trabalho continue em outra máquina sem perder o
histórico. Protocolo em [../README.md](../README.md); retomada em
[../../HANDOFF.md](../../HANDOFF.md).

| Pasta | O que é |
|---|---|
| `v0.7.0/auditoria/` | `events`/`ledger`/`alerts.tsv` e selo do run v0.7.0 (BASE `41933bf`), concluído e aprovado |
| `v0.7.0/run1/` | 1º run real abortado do v0.7.0: logs, estado e patch da Phase 1 produzido pela agy |
| `v0.7.0-fix/auditoria/` | auditoria do run de correção (BASE `7018f8f`) na máquina 1, lacrada e sem run real (só linhas `#` dos testes de barreira) |
| `v0.7.0-fix/evidencia/` | registrador (`registrar.sh`), índice `evidencias.tsv`, confirmações humanas `humano.tsv`, logs e mutantes das etapas A e B |
| `v0.7.0-fix-m2/auditoria/` | auditoria da máquina 2 (WSL): 1º run abortado por cota do `agy` (`C-ABORT`) e 2º run `tudo verde`, com 2 fases, 2 linhas no ledger e 0 alertas |
| `v0.7.0-fix-m2/evidencia/` | registros H1, A, C0–C7, R5, P6 (vermelho na BASE, verde no HEAD, mutantes M8–M11, review R1–R5) e P7.1 (bootstrap), mais os roteiros `p6.sh`/`cenario*.sh` |
| `v0.7.0-fix-m2/run/` | logs e estado do motor do 2º run (`report.md`, lições do Debug Sistemático) |
| `etapa2-adapters/evidencia/` | Etapa 2 (2026-11-28): runs reais com os adapters `codex` e `claude` num repo descartável. Contém H1, P0–P4 (critérios gravados antes dos runs), R1-codex (FALHOU: gate 3 contava o eco do transcript, corrigido em `6908f37`), R2-codex e R2-claude (C1–C8 OK). As saídas brutas ficam fora do repo porque listam o ambiente do usuário; `saidas-brutas.sha256` tem o sha delas |
| `etapa2-adapters/scripts/` | `preparar.sh` (repo descartável + runner congelado) e `pos-run.sh` (critérios C1–C8) |

## Normalização feita na cópia

Os originais ficam na máquina onde foram gravados, com `chattr +a`/`+i`. Antes
de versionar, só os caminhos pessoais foram trocados: o diretório home virou
`~`, e o scratchpad do agente virou `$SCRATCH` ou `$CLAUDE_TMP`. Por isso
os `sha256` gravados em `evidencias.tsv` são dos logs **originais** e não batem
com estas cópias, e `registrar.sh --verificar` aqui acusa diferença. A
integridade da cópia é conferida por:

    cd docs/dogfood/registros && sha256sum -c --quiet SHA256SUMS && echo copia-integra

O `registrar.sh` não foi alterado: o sha256
`288f87343e93a6bcbed76be5affb553b629c8ded505e8854c93e34776ebe0081` é o mesmo
do original travado com `chattr +i`.

## Como ler `evidencias.tsv`

Cada checagem tem duas linhas: `PRE` (critério gravado **antes** de rodar) e
`RES` (resultado, exit obtido, sha256 do log e status). Registro errado não se
apaga: a correção vem como `<ID>.ANULA` ou `<ID>.CORRIGE`. Os dois casos de
2026-11-27 foram:

- `A4` → `A4.ANULA` + `A4b`: falso positivo. O `PATH` sem aspas quebrou no espaço
  do WSL (`rc 127`). Lição: o critério tem que provar que a ação aconteceu.
- `B3.sonda5` → `B3.sonda5.CORRIGE`: critério errado do auditor. Essa sonda
  provou exec direto, não sandbox.
