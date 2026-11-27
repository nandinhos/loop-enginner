#!/usr/bin/env bash
# Retomada conserva seleção explícita de modelo e esforço, com override atual.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/opencode" <<'MOCK'
#!/usr/bin/env bash
printf '<%s>' "$@" >> "$MOCK_ARGS"
printf '\n' >> "$MOCK_ARGS"
if [ ! -e "$MOCK_FLAG" ]; then
  : > "$MOCK_FLAG"
  printf 'falha controlada\n'
  exit 1
fi
printf 'entrega\n' > resultado.txt
printf 'LOOP-TASK 1 DONE\n'
MOCK
chmod +x "$TMP/bin/opencode"
run_case() (
  local name="$1" expected_model="$2" expected_effort="$3" repo="$TMP/$1"
  shift 3
  mkdir -p "$repo"
  git -C "$repo" init -q -b prova
  git -C "$repo" config user.name Teste
  git -C "$repo" config user.email teste@example.invalid
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  cd "$repo"
  export MOCK_ARGS="$TMP/$name.args" MOCK_FLAG="$TMP/$name.flag" PATH="$TMP/bin:/usr/bin:/bin"
  if bash "$ROOT/bin/loop-enginner" run --no-supervise --no-verify --engine opencode \
    --model opencode-go/modelo-original --effort high --max-cycles 1 \
    --test-cmd 'test -s resultado.txt' PHASES.md > "$TMP/$name.run.log" 2>&1; then
    printf 'FAIL: primeira tentativa deveria falhar\n' >&2; return 1
  fi
  bash "$ROOT/bin/loop-enginner" resume --no-supervise "$@" > "$TMP/$name.resume.log" 2>&1 || {
    cat "$TMP/$name.resume.log"; return 1;
  }
  local args
  args="$(tail -n 1 "$MOCK_ARGS")"
  [[ "$args" == *"<--model><$expected_model>"* ]] || { printf 'FAIL: modelo da retomada: %s\n' "$args" >&2; return 1; }
  [[ "$args" == *"<--variant><$expected_effort>"* ]] || { printf 'FAIL: esforço da retomada: %s\n' "$args" >&2; return 1; }
  grep -q $'META\tstatus\tfinished' .loop-enginner/state/run.tsv
  printf 'ok: retomada %s usa modelo e esforço esperados\n' "$name"
)
run_case preserva opencode-go/modelo-original high
run_case substitui opencode-go/novo low --model opencode-go/novo --effort low
