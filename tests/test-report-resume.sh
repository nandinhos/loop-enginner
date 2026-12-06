#!/usr/bin/env bash
# Exercita os gates do relatório após uma pausa entre fases.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

export MOCK_CLI="$ROOT/bin/loop-enginner"
export PATH="$TMP/bin:$PATH"
export LOOP_ENGINNER_VERIFY=always LOOP_ENGINNER_REPORT_SKIP=0
mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
prompt="$(cat)"
case "$prompt" in
  LOOP_ENGINNER_VERIFY*) printf 'TASK 1: DONE\n' ;;
  *'## Phase 1: Primeira etapa'*)
    printf 'fase 1\n' > p1.txt
    bash "$MOCK_CLI" pause
    ;;
  *'## Phase 2: Segunda etapa'*) printf 'fase 2\n' > p2.txt ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$TMP/bin/codex"

assert_phase1_gates() {
  local expected="$1" marks="$2" actual
  actual="$(awk -F '\t' '$1 == "PHASE" && $2 == "1" && $3 == "done" { print $5 }' "$state/run.tsv")"
  [ "$actual" = "$expected" ] || fail "fase 1: gates esperados '$expected', obtidos '$actual'"
  grep -F '| F1 | Primeira etapa | done |' "$state/report.md" |
    grep -Fq '`'"$marks"'`' || fail "fase 1: relatório sem '$marks'"
}

check_resume() (
  local history="$1" repo="$TMP/$1" state=".loop-enginner/state"
  git_init_repo "$repo"
  cd "$repo"
  cat > PHASES.md <<'PLAN'
# Plano de teste

## Phase 1: Primeira etapa
- [ ] Criar p1.txt

## Phase 2: Segunda etapa
- [ ] Criar p2.txt
PLAN
  git add PHASES.md
  git commit -qm 'plano inicial'

  bash "$MOCK_CLI" run --no-supervise --engine codex --max-cycles 1 --test-cmd 'test -f p1.txt' \
    PHASES.md > "$TMP/$history-run.log" 2>&1 ||
    { cat "$TMP/$history-run.log"; fail 'run inicial falhou'; }
  grep -qxF $'META\tstatus\tpaused' "$state/run.tsv" || fail 'run não pausou'
  [ -f p1.txt ] && [ ! -e p2.txt ] || fail 'pausa ocorreu fora do limite entre fases'
  assert_phase1_gates 'pass pass pass pass' 'G0✓ G1✓ G2✓ G3✓'

  case "$history" in
    ausente) rm "$state/run.tsv" ;;
    divergente) sed -i '/^PHASE\t1\t/s/Primeira etapa$/Outro título/' "$state/run.tsv" ;;
  esac
  bash "$MOCK_CLI" resume --no-supervise > "$TMP/$history-resume.log" 2>&1 ||
    { cat "$TMP/$history-resume.log"; fail 'resume falhou'; }
  grep -qxF $'META\tstatus\tfinished' "$state/run.tsv" || fail 'resume não terminou'
  [ -f p2.txt ] || fail 'fase 2 não foi executada'

  if [ "$history" = compativel ]; then
    assert_phase1_gates 'pass pass pass pass' 'G0✓ G1✓ G2✓ G3✓'
  else
    assert_phase1_gates 'pending pending pending pending' 'G0· G1· G2· G3·'
  fi
  printf 'ok: relatório após resume com estado anterior %s\n' "$history"
)

check_resume compativel
check_resume ausente
check_resume divergente
