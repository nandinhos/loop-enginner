# Plano v0.11.0 — fronteira de IPC (opção 1 enxuta)

Roteiro do operador. As fases estão em `PHASES-v0.11.0.md` (autorizações em
`AUTHORIZATIONS-v0.11.0.tsv`); o protocolo completo está no
[README do dogfood](README.md). Cota e publicação deste ciclo foram
pré-autorizadas pelo humano em 2026-12-06, condicionadas aos critérios
abaixo; qualquer falha para e notifica o humano.

## Decisão

Opção 1 do [inventário](../arquivo/IPC-INVENTARIO-2026-12.md): mascarar os
sockets de arquivo vivos também sob `~` (a única exposição grande medida) e
manter a rede compartilhada. Keyring (0 registros visíveis) e variáveis com
endereço (0) não justificam código. Loopback e sockets abstratos ficam como
risco residual documentado; gatilho para a opção 2 (namespace de rede
próprio): um serviço sensível escutando em loopback ou socket abstrato.

## Fases

1. Sockets vivos sob a HOME mascarados, com teste novo vermelho no base e
   a suíte nova exigida no CI.
2. Modelo de ameaça (README e STATUS) com o que a fronteira cobre e o que
   fica de fora.

## Etapas

| Etapa | Quem | Comando | Cota |
|---|---|---|---|
| Preparar | humano | `bash ~/projects/loop-enginner-audit/operador/prepara.sh` | não |
| Run e auditoria mecânica | operador, sem terminal | `bash ~/projects/loop-enginner-audit/operador/ciclo.sh` | sim |
| Painel | humano, opcional | `loop-enginner watch ~/projects/loop-enginner-dogfood` | não |
| `--isolate` real | operador | `bash ~/projects/loop-enginner-audit/operador/verifica-real.sh isolate codex agy` (sobre o resultado integrado) | sim |
| Revisão R1–R5, merge, release | operador | — | não |

## Critérios de publicação

`ciclo.sh` com `VEREDITO: APROVADO` (selo intacto, `alerts.tsv` vazio,
ledger e commits das duas fases, `run_end` verde, HANDOFF igual ao da base,
juiz final aprovado); revisão R1–R5 sem bloqueio; suíte local verde;
`verifica-real.sh isolate codex agy` APROVADO nos dois (o CI não exercita
bwrap aninhado, então não prova a máscara de ponta a ponta); CI verde. Só
então `main` por `--ff-only` e tag.
