# Plano v0.10.5 — pendências em ordem de execução

Roteiro do operador. As fases que o loop executa estão em
`PHASES-v0.10.5.md` (autorizações em `AUTHORIZATIONS-v0.10.5.tsv`); o
protocolo completo (selo, juiz, hook, evidências) está no
[README do dogfood](README.md). Etapa marcada **cota** só roda com o ok
explícito do humano. Etapa marcada **ok** muda algo fora da máquina ou da
`dev` e também espera o humano.

## Por que esta ordem

1. **Publicar o que já foi revisado.** A v0.10.4 (alias no CI, esperas
   folgadas, inventário de IPC) passou pelo juiz e pela revisão R1–R5;
   falta o CI remoto.
2. **Provar com provider real o que ainda não tem prova.** O `--isolate`
   mudou da v0.10.1 à v0.10.4 sem run real (a última prova é a da v0.9.1).
   Se falhar, vira a primeira fase de correção, antes do dogfood. O fallback
   real nunca foi provado.
3. **O dogfood resolve o que é código** e, no mesmo run, prova a pausa e a
   retomada com engine real (no ciclo anterior ninguém pausou: agora é uma
   parada obrigatória, com gatilho mecânico).
4. **Decisões do humano no fim**, já com as provas em mãos.

O dogfood roda **sem** `--isolate`: o juiz roda a suíte inteira como gate 2,
e sob `--isolate` a `$HOME` fica somente leitura.

## Scripts do operador

Ficam fora do repo, na pasta do ciclo (`<pasta>` abaixo):

| Script | Faz | Cota |
|---|---|---|
| `vars.sh` | variáveis do ciclo (`CICLO`, `BASE`, `RUNNER`, `AUD`, `JUDGE`…) | não |
| `prepara.sh` | pré-voo, runner lacrado, worktree, linha de base do juiz, ensaio com mock | não |
| `verifica-real.sh` | `isolate` e `fallback` em repo descartável, com veredito mecânico | **sim** |
| `pausa.sh` | espera o primeiro `phase_start`, pede a pausa e espera o `run_paused` | não |

## Etapa 0 — Integrar a v0.10.4 na `dev` (ok)

`git merge --ff-only dogfood/v0.10.4`, remover o worktree e a branch, e um
commit `docs` (HANDOFF reescrito, STATUS com o run e a pasta de auditoria
`v0.10.4-1b20cec`, ROADMAP). Depois, commit deste plano. Suíte local verde.
A pasta de auditoria da v0.10.4 **não** é apagada: é a evidência.

## Etapa 1 — Publicar a v0.10.4 (ok)

Push da `dev`, CI verde, `git merge --ff-only dev` na `main`, tag `v0.10.4`
e push da `main` e da tag.

## Etapa 2 — `--isolate` real com Codex e AGY (cota, curta)

```bash
bash <pasta>/verifica-real.sh isolate codex agy
```

Critério por provider (o script confere e imprime `APROVADO`/`REPROVADO`):
commit `feat(phase-1)`, `ola.txt` com conteúdo, linha `Isolamento bwrap
ativo` na saída do run, nenhum `.loop-enginner/state/isolate.alert` e a
linha de login do `doctor` igual antes e depois. Reprovado: parar, investigar
e abrir uma fase de correção antes da Etapa 4.

## Etapa 3 — Fallback real Codex → AGY (cota, curta)

```bash
bash <pasta>/verifica-real.sh fallback 10s
```

Critério: evento `provider_fallback codex -> agy`, vigia parando o Codex
("sem progresso util"), `phase_done` e commit. Sem troca, o script diz
**INCONCLUSIVO** (sai com 2): repita com limite menor (`5s`). Inconclusivo
não é verde.

## Etapa 4 — Dogfood v0.10.5 com pausa obrigatória (cota, principal)

```bash
bash <pasta>/prepara.sh          # termina em PRONTO.; anote o selo
```

Segundo terminal, **antes** do run:

```bash
bash <pasta>/pausa.sh
```

Primeiro terminal:

```bash
source <pasta>/vars.sh
cd "$WT" && env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" run \
  --engine "$ENGINE" --test-cmd "$JUDGE" --dashboard "$PHASES"
```

O run para ao fim da Phase 1 (`pausa.sh` diz `PAUSADO`). Retome:

```bash
env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" resume --target "$WT" \
  --engine "$ENGINE" --test-cmd "$JUDGE" --dashboard "$PHASES"
```

Critério da pausa: `run_paused` no `events.tsv`, `META status paused` no
`run.tsv` antes do resume, e o `phase_start` da Phase 2 só depois do
resume. Critério do run: três commits `feat(phase-N)`, ledger com as três
fases, `alerts.tsv` vazio. Não rode outra suíte na máquina durante o run.

## Etapa 5 — Auditoria, revisão e versão (ok)

Selo intacto, juiz sobre o resultado final, revisão R1–R5. Aprovado:
merge na `dev`, docs com as provas das etapas 2, 3 e 4, CI verde, `main`
e tag `v0.10.5`.

## Etapa 6 — Decisões do humano (fora do loop)

- **Fronteira de IPC/keyring/rede:** escolher uma das três opções do
  [inventário](../arquivo/IPC-INVENTARIO-2026-12.md). A implementação vira
  um ciclo próprio só depois da escolha.
- Medir Claude e OpenCode com strace (cota, manual no host) para liberá-los
  no `--isolate`.
- Sonda de bypass do AGY: aprovar no AGY ou desligar o hook do CEH; não
  contornar.
- Limpeza: backup `plugins.bak-agy_iso_home`; branches integradas; tags
  históricas `v0.1.0`–`v0.6.0`; `./install-global.sh`.
