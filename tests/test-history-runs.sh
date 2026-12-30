#!/usr/bin/env bash
# Planos distintos podem reutilizar IDs sem herdar commits ou consumo.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/repo"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat >/dev/null
printf '%s\n' "$MOCK_VALUE" > "$MOCK_FILE"
printf 'tokens used\n%s\n' "$MOCK_TOKENS"
MOCK
chmod +x "$TMP/bin/codex"
repo="$TMP/repo"
git_init_repo "$repo"
printf '## Phase 1: Plano antigo\n- [ ] Criar antigo\n' > "$repo/PHASES.md"
git -C "$repo" add PHASES.md
git -C "$repo" commit -qm base
(
  cd "$repo"
  MOCK_FILE=antigo.txt MOCK_VALUE=antigo MOCK_TOKENS=111 PATH="$TMP/bin:/usr/bin:/bin" \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --no-verify --engine codex \
      --test-cmd 'test -s antigo.txt' PHASES.md > "$TMP/old.log" 2>&1
) || { cat "$TMP/old.log"; exit 1; }
old_commit="$(git -C "$repo" rev-parse --short HEAD)"
old_run="$(awk -F '\t' '$1=="META" && $2=="logical_run" {print $3}' "$repo/.loop-enginner/state/run.tsv")"
printf '## Phase 1: Plano novo\n- [ ] Criar novo\n' > "$repo/PHASES.md"
git -C "$repo" add PHASES.md
git -C "$repo" commit -qm 'atualiza plano'
(
  cd "$repo"
  MOCK_FILE=novo.txt MOCK_VALUE=novo MOCK_TOKENS=222 PATH="$TMP/bin:/usr/bin:/bin" \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --no-verify --engine codex \
      --test-cmd 'test -s novo.txt' PHASES.md > "$TMP/new.log" 2>&1
) || { cat "$TMP/new.log"; exit 1; }
new_commit="$(git -C "$repo" rev-parse --short HEAD)"
new_run="$(awk -F '\t' '$1=="META" && $2=="logical_run" {print $3}' "$repo/.loop-enginner/state/run.tsv")"
[ "$old_run" != "$new_run" ] || { printf 'FAIL: plano novo reutilizou identidade de run\n' >&2; exit 1; }
report="$repo/.loop-enginner/state/report.md"
grep -q "$new_commit" "$report"
if grep -q "$old_commit" "$report"; then printf 'FAIL: commit antigo no relatorio\n' >&2; exit 1; fi
grep -q 'total=222' "$report"
if grep -q 'total=333' "$report"; then printf 'FAIL: tokens antigos agregados\n' >&2; exit 1; fi
grep -q "$old_commit" "$repo/.loop-enginner/state/history.tsv"
printf 'ok: planos com mesmo ID isolam commits, runs e consumo\n'
