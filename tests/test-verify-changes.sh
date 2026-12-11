#!/usr/bin/env bash
# Gate 3: o prompt do verificador traz o caminho absoluto de um arquivo com o
# estado da arvore antes do commit da fase (git status --porcelain e git diff
# HEAD). O verificador do Claude roda so com Read, Glob e Grep (--tools), sem
# shell: sem esse arquivo, uma task como "nao altere X" nao tem como ser
# conferida (no run 4 do spadaer, o verify do Claude usou git status/diff pelo
# Bash). O verificador mock daqui so confirma a task pelo arquivo do prompt.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
BIN="$TMP/bin"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
mkdir -p "$BIN"

cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
prompt="$(cat)"
case "$prompt" in
  LOOP_ENGINNER_VERIFY*)
    linha="$(printf '%s\n' "$prompt" | grep -m1 -F 'Mudancas desta fase' || true)"
    caminho="$(printf '%s\n' "$linha" | sed -n 's/^[^`]*`\(\/[^`]*\)`.*$/\1/p')"
    printf '%s\n' "${caminho:-<nenhum>}" >> "$MOCK_VERIFY_PATHS"
    if [ -n "$caminho" ] && [ -f "$caminho" ] &&
       grep -qx ' M base.txt' "$caminho" && grep -qx '?? novo.txt' "$caminho" &&
       grep -qx '+linha nova' "$caminho" && ! grep -q 'protegido' "$caminho"; then
      printf 'TASK 1: DONE\n'
    else
      printf 'TASK 1: INCOMPLETE — mudancas da fase nao encontradas\n'
    fi
    ;;
  *)
    printf 'linha nova\n' >> base.txt
    printf 'novo\n' > novo.txt
    ;;
esac
MOCK
chmod +x "$BIN/codex"

repo="$TMP/repo"
git_init_repo "$repo"
printf 'base\n' > "$repo/base.txt"
printf 'protegido\n' > "$repo/protegido.txt"
printf '%s\n' '## Phase 1: Mudar base.txt' '' \
  '- [ ] base.txt ganhou uma linha, novo.txt existe e protegido.txt nao mudou' > "$repo/PHASES.md"
git -C "$repo" add -A
git -C "$repo" commit -qm 'plano de teste'
: > "$TMP/caminhos"
(cd "$repo" &&
  MOCK_VERIFY_PATHS="$TMP/caminhos" LOOP_ENGINNER_VERIFY=always \
  LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$BIN:$PATH" \
  bash "$CLI" run --engine codex --no-supervise --test-cmd true \
    --max-cycles 1 --debug-rounds 0 PHASES.md) > "$TMP/run.log" 2>&1 ||
  { cat "$TMP/run.log"; cat "$TMP/caminhos"; fail 'run saiu != 0'; }
grep -q $'META\tstatus\tfinished' "$repo/.loop-enginner/state/run.tsv" ||
  fail 'run.tsv sem status=finished'
caminho="$(cat "$TMP/caminhos")"
case "$caminho" in
  "$repo/.loop-enginner/logs/"*/phase-01.changes-1.diff) ;;
  *) fail "caminho das mudancas inesperado no prompt: $caminho" ;;
esac
printf 'ok: verificador recebe o caminho das mudancas da fase e confere por ele\n'

# O arquivo nao e log de sessao: fica fora dos globs phase-*.log do relatorio,
# do painel e do supervisor.
case "$caminho" in *.log) fail 'arquivo de mudancas com extensao .log' ;; esac
printf 'ok: arquivo de mudancas fora dos globs de log\n'
