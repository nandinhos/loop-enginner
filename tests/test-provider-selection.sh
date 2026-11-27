#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/repo"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$ARGS_FILE"
cat >/dev/null
printf 'feito\n' > feature.txt
MOCK
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$ARGS_FILE"
printf 'feito\n' > feature.txt
printf '{"type":"result","is_error":false}\n'
MOCK
chmod +x "$TMP/bin/codex" "$TMP/bin/claude"
for provider in codex claude; do
  repo="$TMP/repo/$provider"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email test@example.invalid
  git -C "$repo" config user.name Teste
  printf '## Phase 1: Entrega\n- [ ] Criar feature\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  ARGS_FILE="$TMP/$provider.args" PATH="$TMP/bin:$PATH" LOOP_ENGINNER_REPORT_SKIP=1 \
    bash "$ROOT/bin/loop-enginner" run --target "$repo" --no-supervise --no-verify \
    --engine "$provider" --model modelo-teste --effort high --test-cmd true PHASES.md > "$TMP/$provider.log" 2>&1 || { cat "$TMP/$provider.log"; exit 1; }
  grep -qx -- '--model' "$TMP/$provider.args"
  grep -qx -- 'modelo-teste' "$TMP/$provider.args"
  if [ "$provider" = codex ]; then
    grep -qx -- 'model_reasoning_effort=high' "$TMP/$provider.args"
  else
    grep -qx -- '--effort' "$TMP/$provider.args"
    grep -qx -- 'high' "$TMP/$provider.args"
  fi
  printf 'ok: %s recebe modelo e esforco selecionados\n' "$provider"
done

cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
case "${CHECK_RESPONSE:-}" in
  valid) printf '%s\n' "$@" | grep -oE 'LOOP_CHECK_[0-9]+_[0-9]+' ;;
  *) printf 'resposta inesperada\n' ;;
esac
MOCK
PATH="$TMP/bin:$PATH" CHECK_RESPONSE=valid bash "$ROOT/bin/loop-enginner" config \
  --target "$TMP/repo/codex" --engine codex --model confirmado --effort high --check
if PATH="$TMP/bin:$PATH" bash "$ROOT/bin/loop-enginner" config \
  --target "$TMP/repo/codex" --model incorreto --check; then
  printf 'FAIL: resposta inesperada foi aceita\n' >&2
  exit 1
fi
grep -qx 'LOOP_ENGINNER_CODEX_MODEL=confirmado' "$TMP/repo/codex/.loop-enginner/config.env"
printf 'ok: exit zero sem resposta esperada preserva configuracao\n'
