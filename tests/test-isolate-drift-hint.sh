#!/usr/bin/env bash
# O diagnóstico de deriva exige falha recente na sessão isolada.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'chmod -R u+w "$TMP"; rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
. "$ROOT/lib/isolate.sh"
require_isolation compartilhada

export CODEX_HOME="$TMP/codex-home" TMPDIR="$TMP/tmpdir" LC_ALL=C.UTF-8
mkdir -p "$CODEX_HOME" "$TMPDIR" "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
printf '%s\n' 'Error: failed to initialize in-process app-server client: Read-only file system (os error 30)' >&2
if [ "${MOCK_LOG_LONGO:-0}" = 1 ]; then
  for ((i=1; i<=41; i++)); do printf 'linha posterior %d\n' "$i" >&2; done
fi
exit 1
MOCK
chmod +x "$TMP/bin/codex"

aviso="Isolamento: a sessao de 'codex' parou com escrita recusada pelo sandbox; o layout de estado pode estar desatualizado: rode tools/measure-layout.sh codex"
run_falha() {
  local caso="$1" repo="$TMP/$1"
  shift
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  if (cd "$repo" && PATH="$TMP/bin:/usr/bin:/bin" bash "$ROOT/bin/loop-enginner" run \
      --no-supervise --engine codex --fallback-chain= --max-cycles 1 --debug-rounds 0 "$@" PHASES.md) > "$TMP/$caso.log" 2>&1; then
    fail "$caso: run passou apesar da falha do provider"
  fi
  grep -qF 'Gate 0 vermelho' "$TMP/$caso.log" ||
    { cat "$TMP/$caso.log"; fail "$caso: gate 0 vermelho ausente"; }
  grep -qF 'Read-only file system (os error 30)' "$TMP/$caso.log" ||
    fail "$caso: mock não emitiu o sinal"
  grep -qF $'PHASE\t1\tfailed\t1\tfail pending pending pending\t' "$repo/.loop-enginner/state/run.tsv" ||
    fail "$caso: estado do gate 0 não registra a reprovação"
}

run_falha isolado --isolate
grep -qF "$aviso" "$TMP/isolado.log" || fail 'sessão isolada sem aviso de deriva'
run_falha sem-isolamento
if grep -qF 'o layout de estado pode estar desatualizado' "$TMP/sem-isolamento.log"; then
  fail 'aviso de deriva fora do isolamento'
fi
MOCK_LOG_LONGO=1 run_falha log-longo --isolate
grep -qF 'linha posterior 41' "$TMP/log-longo.log" || fail 'mock não preencheu o fim do log'
if grep -qF 'o layout de estado pode estar desatualizado' "$TMP/log-longo.log"; then
  fail 'aviso de deriva por sinal fora das últimas 40 linhas'
fi
printf 'ok: aviso restrito ao gate 0 isolado com sinal recente\n'
