#!/usr/bin/env bash
# Seleção por CLI e isolamento de argumentos entre providers.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/provider" <<'MOCK'
#!/usr/bin/env bash
provider="${0##*/}"
printf '%s\t' "$provider" >> "$MOCK_ARGUMENTS"
printf '<%s>' "$@" >> "$MOCK_ARGUMENTS"
printf '\n' >> "$MOCK_ARGUMENTS"
if [ "$provider" = codex ]; then cat >/dev/null; fi
if [ "${FAIL_PRIMARY:-}" = "$provider" ]; then
  printf 'quota exceeded\n'
  exit 1
fi
printf '%s\n' "$provider" > result.txt
if [ "$provider" = claude ]; then
  printf '%s\n' '{"type":"result","is_error":false,"result":"ok"}'
else
  printf 'LOOP-TASK 1 DONE\n'
fi
MOCK
chmod +x "$TMP/bin/provider"
for p in codex claude agy opencode; do ln -s provider "$TMP/bin/$p"; done
run_case() (
  provider="$1" model="$2" effort="$3" expected_model="$4" expected_effort="$5"
  repo="$TMP/repo-$provider"
  mkdir -p "$repo"
  git -C "$repo" init -q -b prova
  git -C "$repo" config user.name Teste
  git -C "$repo" config user.email teste@example.invalid
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  cd "$repo"
  MOCK_ARGUMENTS="$TMP/$provider.args" PATH="$TMP/bin:/usr/bin:/bin" \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --no-verify --engine "$provider" \
      --model "$model" --effort "$effort" --test-cmd 'test -s result.txt' PHASES.md > "$TMP/$provider.log" 2>&1 || {
        cat "$TMP/$provider.log"; return 1;
      }
  grep -qF -- "$expected_model" "$TMP/$provider.args"
  grep -qF -- "$expected_effort" "$TMP/$provider.args"
  grep -qF $'META\tmodel\t'"$model" .loop-enginner/state/run.tsv
  grep -qF $'META\treasoning_effort\t'"$effort" .loop-enginner/state/run.tsv
  [ "$(git rev-list --count HEAD)" -eq 2 ]
  printf 'ok: %s recebe modelo e esforço selecionados\n' "$provider"
)
run_case codex codex-model high '<--model><codex-model>' '<-c><model_reasoning_effort=high>'
run_case claude claude-model high '<--model><claude-model>' '<--effort><high>'
run_case agy agy-model high '<--model><agy-model>' '<--effort><high>'
run_case opencode opencode/model high '<--model><opencode/model>' '<--variant><high>'

repo="$TMP/repo-fallback"
mkdir -p "$repo"
git -C "$repo" init -q -b prova
git -C "$repo" config user.name Teste
git -C "$repo" config user.email teste@example.invalid
printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
git -C "$repo" add PHASES.md
git -C "$repo" commit -qm base
(
  cd "$repo"
  MOCK_ARGUMENTS="$TMP/fallback.args" FAIL_PRIMARY=codex PATH="$TMP/bin:/usr/bin:/bin" \
  LOOP_ENGINNER_AGY_MODEL=agy-reserva LOOP_ENGINNER_AGY_EFFORT=low \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --no-verify --engine codex \
      --model codex-primario --effort high --fallback-chain 'codex agy' \
      --test-cmd 'test -s result.txt' PHASES.md > "$TMP/fallback.log" 2>&1
) || { cat "$TMP/fallback.log"; exit 1; }
grep -qF $'agy\t' "$TMP/fallback.args"
grep -qF '<--model><agy-reserva>' "$TMP/fallback.args"
grep -qF '<--effort><low>' "$TMP/fallback.args"
if grep -F $'agy\t' "$TMP/fallback.args" | grep -q 'codex-primario'; then
  printf 'FAIL: fallback recebeu modelo do provider primário\n' >&2
  exit 1
fi
grep -qF $'META\tprovider\tagy' "$repo/.loop-enginner/state/run.tsv"
grep -qF $'META\tmodel\tagy-reserva' "$repo/.loop-enginner/state/run.tsv"
printf 'ok: fallback usa configurações e metadados do provider efetivo\n'
