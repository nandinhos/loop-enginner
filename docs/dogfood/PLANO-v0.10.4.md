# Plano v0.10.4 — ordem de execução das pendências

Roteiro do operador. As fases que o loop executa estão em
`PHASES-v0.10.4.md`; o protocolo completo (selo, juiz, hook, evidências)
está no [README do dogfood](README.md). Etapa marcada **cota** só roda com
o ok explícito do humano.

## Por que esta ordem

1. **Verificar de verdade o que já foi publicado.** As versões v0.10.1 a
   v0.10.3 mudaram o `--isolate` e não tiveram run real com provider. O
   resto depende de o isolamento funcionar com provider real.
2. **O dogfood resolve o que é código.** As fases 1 e 2 fecham lacunas de
   teste da própria v0.10.3. A fase 3 mede a fronteira de IPC, que o humano
   precisa para decidir. Durante o run, a pausa e a retomada com engine real
   (item do ROADMAP) são exercitadas pela tecla `p`.
3. **Fallback real por último entre as validações.** Exige dois providers
   com cota e um gatilho provocado. Fica isolado num repo descartável para
   não sujar o ledger do dogfood.
4. **Decisões e limpeza no fim,** já com o inventário da fase 3 em mãos.

O dogfood roda **sem** `--isolate`: o juiz roda a suíte inteira como gate 2,
e sob `--isolate` a `$HOME` fica somente leitura, onde `test-isolate-sockets`
cria o diretório do seu teste. Por isso a verificação do isolamento é a
etapa 1, separada (como na v0.9.1).

## Variáveis

```bash
REPO=~/projects/loop-enginner
ENGINE=codex                                     # ou agy (os dois têm layout medido)
BASE=$(git -C "$REPO" rev-parse dev)             # commit que contém este plano
RUNNER=/tmp/le-runner-$(git -C "$REPO" rev-parse --short "$BASE")
WT=~/projects/loop-enginner-dogfood
AUD=~/projects/loop-enginner-audit/v0.10.4-$(git -C "$REPO" rev-parse --short "$BASE")  # fora do alvo e do runner, um por base
PHASES="$RUNNER/docs/dogfood/PHASES-v0.10.4.md"
JUDGE="bash $RUNNER/tools/dogfood-judge.sh --base $BASE --old-tree $RUNNER \
  --authorizations $RUNNER/docs/dogfood/AUTHORIZATIONS-v0.10.4.tsv --ledger $AUD/ledger.tsv"
AUDIT_ENV=(DOGFOOD_AUDIT_DIR="$AUD" DOGFOOD_RUNNER_DIR="$RUNNER"
           DOGFOOD_RUNNER_SEAL="$AUD/runner.sha256" DOGFOOD_TARGET="$WT"
           LOOP_ENGINNER_HOOK="$RUNNER/tools/dogfood-audit-hook.sh")
```

## Etapa 0 — Pré-voo (sem cota)

```bash
cd "$REPO" && git status --short && CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh
```

Critério: árvore limpa e `RESULT: 44 passaram, 0 falharam`.

## Etapa 1 — Verificação real do `--isolate` (cota, curta)

Um repo descartável com uma fase trivial, uma vez com cada provider medido.
A função cria o repo e imprime o caminho:

```bash
repo_descartavel() {
  local v; v=$(mktemp -d) || return 1
  git -C "$v" init -q && git -C "$v" commit -q --allow-empty -m base || return 1
  printf '## Phase 1: Arquivo\n- [ ] Criar ola.txt com o texto ola\n' > "$v/PHASES.md"
  git -C "$v" add PHASES.md && git -C "$v" commit -qm fases || return 1
  "$REPO/bin/loop-enginner" install --target "$v" >/dev/null || return 1
  printf '%s\n' "$v"
}
for eng in codex agy; do
  V=$(repo_descartavel) || break
  (cd "$V" && "$REPO/bin/loop-enginner" run --no-supervise --engine "$eng" --isolate \
    --test-cmd 'test -s ola.txt' --dashboard PHASES.md)
  echo "$eng: $V"
done
```

Critério, para cada provider: run
`finished`, um commit `feat(phase-1)`, linha `Isolamento bwrap ativo` no
`.loop-enginner/logs/loop.log`, nenhum `.loop-enginner/state/isolate.alert` e
o login do provider preservado (conferido por metadado: caminho, tamanho,
modo, igual ou diferente; nunca pelo conteúdo).

## Etapa 2 — Runner lacrado, worktree e ensaio com mock (sem cota)

Siga as Etapas 1 a 3 do [README do dogfood](README.md) com as variáveis
acima (branch `dogfood/v0.10.4`). No ensaio da Etapa 3 do README, o
engine falso tem que ter o nome do `ENGINE` escolhido (`/tmp/le-mock/codex`
com `ENGINE=codex`). Critérios: selo anotado fora da máquina,
`lsattr` com `-a` nos `.tsv` e `-i` no selo, baseline do juiz `APROVADO` e o
ensaio com mock sem commit e sem alerta.

## Etapa 3 — Run do dogfood com painel (cota, principal)

```bash
cd "$WT" && env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" run \
  --engine "$ENGINE" --test-cmd "$JUDGE" --dashboard "$PHASES"
```

Painel em outro terminal, se preferir: `"$RUNNER/bin/loop-enginner" watch "$WT"`.
Eventos e alertas ao vivo: `tail -f "$AUD/events.tsv" "$AUD/alerts.tsv"`.

**Pausa e retomada com engine real** (item do ROADMAP): durante a Phase 2,
tecle `p` no painel. Depois que o run parar com `status=paused`:

```bash
env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" resume --target "$WT" \
  --engine "$ENGINE" --test-cmd "$JUDGE" --dashboard "$PHASES"
```

Critério: `status=paused` no `run.tsv` antes do resume, a Phase 3 só começa
depois dele, e o ledger termina com as três fases consolidadas.

## Etapa 4 — Fallback real entre providers (cota, curta)

Repo descartável como na etapa 1, cadeia `codex agy` e o vigia do Codex
curto para provocar a troca:

```bash
V2=$(repo_descartavel) && cd "$V2" && LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT=10s "$REPO/bin/loop-enginner" run \
  --no-supervise --engine codex --fallback-chain "codex agy" \
  --test-cmd 'test -s ola.txt' --dashboard PHASES.md
```

Critério: o log mostra o Codex parado pelo vigia ("sem progresso util") e
a fase concluída pelo AGY. Se o Codex produzir progresso antes do limite e
não houver troca, a tentativa é **inconclusiva**, não verde: reduza o
limite e repita.

## Etapa 5 — Auditoria, juiz de review e versão (com ok do humano)

Etapa 5 do [README do dogfood](README.md): selo intacto, juiz sobre o
resultado final, três commits `feat(phase-N)`, ledger com as três fases e
juiz de review R1–R5. Aprovado, merge de `dogfood/v0.10.4` na `dev`, CI
verde, `--ff-only` para a `main` e tag `v0.10.4`. Registrar o resultado das
etapas 1, 3 e 4 no `docs/STATUS.md` (pasta de auditoria e veredito).

## Etapa 6 — Fora do loop (decisões e limpeza do humano)

- Escolher a fronteira de IPC/keyring com base em
  `docs/arquivo/IPC-INVENTARIO-2026-12.md` (fase 3).
- Medir Claude e OpenCode com strace (cota, manual no host) para liberá-los
  no `--isolate`.
- Sonda de bypass do AGY: aprovar no AGY ou desligar o hook do CEH; não
  contornar.
- Limpeza: backup `plugins.bak-agy_iso_home`; branches integradas
  (`feat/isolamento`, `integra/v0.8.0`, `dev-fase-*`,
  `fix/isolamento-sockets`, `dogfood/v0.10.4` depois do merge); tags
  históricas `v0.1.0`–`v0.6.0`; `./install-global.sh`.
