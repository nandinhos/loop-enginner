#!/usr/bin/env bash
# O relatorio conta todas as tentativas da fase: reprovacao seguida de resume,
# soma da duracao e espera por cota. Run limpo segue sem trilha. Engine so mock.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

BIN="$TMP/bin"
mkdir -p "$BIN"
cat > "$BIN/agy" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  if [ "$arg" = --sandbox ]; then
    if [ -e "$MOCK_DIR/reprova" ]; then printf 'TASK 1: INCOMPLETE — falta algo\n'
    else printf 'TASK 1: DONE\n'; fi
    exit 0
  fi
done
if [ -e "$MOCK_DIR/cota" ]; then
  rm "$MOCK_DIR/cota"
  printf 'error: Individual quota reached. Resets in 0h0m1s.\n'
  exit 1
fi
sleep 2
printf 'x\n' >> feature.txt
MOCK
chmod +x "$BIN/agy"
export PATH="$BIN:$PATH" LOOP_ENGINNER_REPORT_SKIP=0 LOOP_ENGINNER_LIMIT_BUFFER=1 LOOP_ENGINNER_VERIFY=always

novo() {
  repo="$TMP/$1"; export MOCK_DIR="$TMP/mock-$1"
  mkdir -p "$MOCK_DIR"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar feature.txt\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
}
loop() ( cd "$repo" && bash "$ROOT/bin/loop-enginner" "$@" )
rodar() {
  loop run --no-supervise --engine agy --max-cycles "$1" --debug-rounds 0 \
    --test-cmd 'test -s feature.txt' PHASES.md > "$repo.log" 2>&1
}
md() { cat "$repo/.loop-enginner/state/report.md"; }
tem() { md | grep -qF -- "$1" || { md; fail "$repo: relatorio sem '$1'"; }; }
nao_tem() { ! md | grep -qF -- "$1" || { md; fail "$repo: relatorio com '$1'"; }; }
linha_f1() { md | grep '^| F1 | Entrega '; }
SEM_FALHA='Nenhuma falha ou retomada necessaria'

# a. dois ciclos reprovados, run falha; o resume conclui
novo reprovada
touch "$MOCK_DIR/reprova"
rodar 2 && fail 'a fase deveria falhar'
grep -qF 'Gate 3 vermelho' "$repo.log" || { cat "$repo.log"; fail 'gate 3 nao reprovou'; }
rm "$MOCK_DIR/reprova"
loop resume --no-supervise > "$repo-resume.log" 2>&1 || { cat "$repo-resume.log"; fail 'resume falhou'; }
grep -qxF $'META\tstatus\tfinished' "$repo/.loop-enginner/state/run.tsv" || fail 'resume nao terminou'
nao_tem "$SEM_FALHA"
tem '- Fase 1: 3 ciclos em 2 execucoes'
ciclos="$(linha_f1 | awk -F ' [|] ' '{print $7}')"
[ "$ciclos" = 3 ] || { linha_f1; fail "ciclos na tabela: '$ciclos' (esperado 3)"; }
segundos="$(linha_f1 | awk -F ' [|] ' '{print $6}' | sed -nE 's/^(([0-9]+)m )?([0-9]+)s.*/\2 \3/p' | awk '{print (NF == 2 ? $1 * 60 + $2 : $1)}')"
[ "$segundos" -ge 6 ] || { linha_f1; fail "duracao sem a tentativa que falhou: '$segundos's (minimo 6)"; }
loop report --no-color > "$repo-term.log"
grep -qF 'Fase 1: 3 ciclos em 2 execucoes' "$repo-term.log" || { cat "$repo-term.log"; fail 'terminal sem a trilha'; }
grep -qF 'Ciclos: 3' "$repo-term.log" || fail 'terminal com ciclos so da ultima execucao'
# etapas: o que veio depois do gate vermelho e correcao, tambem na execucao retomada
# (cada sessao do mock dorme 2 s: uma implementacao e duas correcoes)
etapas="$(md | grep -F '| F1 | ' | grep -vF 'Entrega')"
segs() { awk -F ' [|] ' -v c="$1" '{ sub(/s$/, "", $c); print $c }' <<< "$etapas"; }
[ "$(segs 2)" -ge 2 ] && [ "$(segs 2)" -lt 4 ] && [ "$(segs 3)" -ge 4 ] || { md; fail "etapas da fase: '$etapas'"; }
grep -qE 'Retrabalho: [1-9][0-9]*% · correcao [4-9]s' "$repo-term.log" || { cat "$repo-term.log"; fail 'terminal sem o retrabalho'; }
loop history > "$repo-hist.log"
grep -qE '^1 run\(s\), 1 fase\(s\) com commit, .* [1-9][0-9]*% de retrabalho$' "$repo-hist.log" || { cat "$repo-hist.log"; fail 'history sem o run'; }
# run antigo, sem phase_stopped no historico: a duracao diz o que cobre
sed -i '/\tphase_stopped\t/d' "$repo/.loop-enginner/state/history.tsv"
loop report --save-only
linha_f1 | grep -qF '(so a ultima execucao)' || { linha_f1; fail 'duracao parcial sem aviso'; }
printf 'ok: reprovacao seguida de resume aparece com todos os ciclos e a duracao somada\n'

# b. espera por cota: registrada no historico e no relatorio, sem ciclo a mais
novo cota
touch "$MOCK_DIR/cota"
rodar 1 || { cat "$repo.log"; fail 'run com espera falhou'; }
awk -F '\t' '$2 == "limit_wait" && $3 == "1" && $4 >= 1 { ok = 1 } END { exit !ok }' \
  "$repo/.loop-enginner/state/history.tsv" || fail 'historico sem limit_wait'
nao_tem "$SEM_FALHA"
tem '- Fase 1: espera por cota de '
linha_f1 | grep -qE '\(espera por cota: [0-9]+s\)' || { linha_f1; fail 'duracao sem a espera'; }
md | grep -F '| F1 | ' | grep -qE ' \| [1-9][0-9]*s \|$' || { md; fail 'etapas sem a espera por cota'; }
loop report --no-color > "$repo-term.log"
grep -qE 'Espera: [0-9]+s por cota' "$repo-term.log" || fail 'terminal sem a espera por cota'
printf 'ok: espera por cota aparece na trilha e na duracao\n'

# c. controle: run limpo nao ganha trilha
novo limpo
rodar 1 || { cat "$repo.log"; fail 'run limpo falhou'; }
tem "$SEM_FALHA"
nao_tem 'espera por cota'
nao_tem '- Fase 1:'
tem '- Retrabalho (correcao e testes repetidos): 0s (0%).'
printf 'ok: run limpo segue sem falha na trilha\n'
