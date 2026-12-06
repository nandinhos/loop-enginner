# Plano v0.12.0 — Claude e OpenCode no `--isolate`

Roteiro do operador. As fases estão em `PHASES-v0.12.0.md` (autorizações em
`AUTHORIZATIONS-v0.12.0.tsv`); o protocolo está no
[README do dogfood](README.md). Cota e publicação pré-autorizadas pelo
humano em 2026-12-06, condicionadas aos critérios abaixo.

## Medição que sustenta as fases

- `operador/medir-estado.sh`: sessões impl e verify reais sob `strace`,
  escritas bem-sucedidas sob `~` por provider.
- `operador/sonda-layout.sh`: o layout candidato de cada provider dentro do
  sandbox, com as escritas recusadas. Claude e OpenCode concluíram a sessão.
- Evidência: `~/projects/loop-enginner-audit/medicao-estado-20261206-152645`
  (`SHA256SUMS`).

## Fases

1. Layout do Claude, teste novo e caso 8 sem o Claude.
2. Layout do OpenCode, teste novo e caso 8 com adapter de teste sem layout.
3. README e STATUS com os quatro providers isolados.

## Etapas

| Etapa | Quem | Comando | Cota |
|---|---|---|---|
| Preparar | humano | `bash ~/projects/loop-enginner-audit/operador/prepara.sh` | não |
| Run e auditoria mecânica | operador | `bash ~/projects/loop-enginner-audit/operador/ciclo.sh` | sim |
| Painel | humano, opcional | `loop-enginner watch ~/projects/loop-enginner-dogfood` | não |
| `--isolate` real | operador | `verifica-real.sh isolate claude opencode codex agy` (sobre o resultado integrado) | sim |

## Critérios de publicação

`ciclo.sh` com `VEREDITO: APROVADO`; revisão R1–R5 sem bloqueio; suíte
local verde; `verifica-real.sh isolate` APROVADO nos quatro providers
(Claude e OpenCode são a prova nova; Codex e AGY, a regressão); CI verde.
