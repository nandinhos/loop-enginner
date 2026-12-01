#!/usr/bin/env bash
# Linha de base congelada das saidas visiveis (v0.10.0 em diante).
# Compara a ajuda da CLI, o config (com --check sob mock), o status, o
# relatorio e frames do painel (com e sem cor) contra tests/snapshots/. Refatoracao sem
# mudanca de comportamento tem que manter o diff vazio.
# Regerar de proposito: SNAP_UPDATE=1 bash tests/test-snapshots.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/hermetic.sh"
hermetic_reset
SNAP="$ROOT/tests/snapshots"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export LC_ALL=C.UTF-8 TZ=UTC NO_COLOR=1 COLUMNS=80 LINES=40 HOME="$TMP/home"
mkdir -p "$HOME" "$TMP/bin" "$TMP/out"
CLI="$ROOT/bin/loop-enginner"
falhas=0

# Mock do codex para o config --check: devolve o token pedido no prompt.
cat > "$TMP/bin/codex" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do :; done
grep -oE 'LOOP_CHECK_[0-9]+_[0-9]+' <<< "$a"
EOF
chmod +x "$TMP/bin/codex"
PATH="$TMP/bin:/usr/local/bin:/usr/bin:/bin"

normaliza() { sed -e "s#$TMP#<TMP>#g" -e "s#$ROOT#<ROOT>#g" -e "s#^versao:   [0-9.]*#versao:   <VERSAO>#"; }

captura() { # nome comando...
  local nome="$1"; shift
  local rc=0
  "$@" > "$TMP/out/$nome.raw" 2>&1 || rc=$?
  { normaliza < "$TMP/out/$nome.raw"; printf '[exit %s]\n' "$rc"; } > "$TMP/out/$nome"
}

# Repositorio-alvo com estado fixo (datas fixas, nada depende do relogio).
REPO="$TMP/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q -b main
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
mkdir -p "$REPO/.loop-enginner/state" "$REPO/.loop-enginner/logs"
cat > "$REPO/.loop-enginner/state/run.tsv" <<'EOF'
META	project	demo
META	engine	codex
META	provider	codex
META	model	m1
META	reasoning_effort	high
META	profile	—
META	status	failed
META	started	1700000000
META	ended	1700000125
META	pid	999999
META	run	run-02
META	plan	p1
META	logical_run	l1
META	cycle_max	3
META	test_cmd	bash test.sh
META	phase_cur	2
META	cycle	2
META	gate	G2
META	activity
META	last_error	testes falharam com exit 1
PHASE	1	done	1	pass pass pass pass	Adicionar soma
PHASE	2	failed	2	pass pass fail pending	Adicionar subtracao
TASK	1	1	done	Implementar soma
TASK	2	1	done	Implementar sub
TASK	2	2	incomplete	Adicionar testes
EOF
printf '1700000060\tphase_commit\t1\tabcdef1|adiciona soma|codex|1|1\tp1\tl1\trun-02\n' \
  > "$REPO/.loop-enginner/state/history.tsv"
printf '[00:01:00] fase 2\nLOOP-TASK 1 START\nLOOP-TASK 1 DONE\nFAIL calc_sub\n' \
  > "$REPO/.loop-enginner/logs/phase-02.cycle-2.log"

captura help.txt          bash "$CLI" help
captura run-help.txt      bash "$CLI" run --help
captura config-help.txt   bash "$CLI" config --help
captura config-check.txt  bash "$CLI" config --target "$REPO" --check --engine codex \
  --model m1 --effort high --fallback-chain "codex claude" --test-cmd "bash test.sh"
sed -n '/^# BEGIN LOOP ENGINNER CONFIG$/,/^# END LOOP ENGINNER CONFIG$/p' \
  "$REPO/.loop-enginner/config.env" > "$TMP/out/config-env.txt"
captura status.txt        bash "$CLI" status --target "$REPO"
captura report-term.txt   bash "$CLI" report --target "$REPO" --no-color
normaliza < "$REPO/.loop-enginner/state/report.md" > "$TMP/out/report.md"
captura watch-120.txt     env LOOP_ENGINNER_WATCH_COLS=120 LOOP_ENGINNER_WATCH_LINES=40 \
  bash "$ROOT/lib/loop-watch.sh" --once --no-color "$REPO"
captura watch-80.txt      env LOOP_ENGINNER_WATCH_COLS=80 LOOP_ENGINNER_WATCH_LINES=30 \
  bash "$ROOT/lib/loop-watch.sh" --once --no-color "$REPO"
# Versoes com ANSI: protegem cores e bordas das caixas, que a saida sem cor
# nao mostra.
captura report-term-color.txt env -u NO_COLOR bash "$CLI" report --target "$REPO" --color
captura watch-80-color.txt env -u NO_COLOR LOOP_ENGINNER_WATCH_COLS=80 LOOP_ENGINNER_WATCH_LINES=30 \
  bash "$ROOT/lib/loop-watch.sh" --once --color "$REPO"
rm -f "$TMP/out/"*.raw

if [ "${SNAP_UPDATE:-0}" = 1 ]; then
  rm -rf "$SNAP"; mkdir -p "$SNAP"; cp "$TMP/out/"* "$SNAP/"
  printf 'snapshots regerados em %s (%s arquivos)\n' "$SNAP" "$(ls "$SNAP" | wc -l)"
  exit 0
fi

[ -d "$SNAP" ] || { printf 'FAIL: sem snapshots; gere com SNAP_UPDATE=1\n' >&2; exit 1; }
for f in "$TMP/out/"*; do
  n="$(basename "$f")"
  if ! diff -u "$SNAP/$n" "$f" > "$TMP/diff" 2>&1; then
    printf 'FAIL: snapshot %s mudou\n' "$n" >&2; cat "$TMP/diff" >&2; falhas=$((falhas + 1))
  fi
done
for f in "$SNAP/"*; do
  [ -e "$TMP/out/$(basename "$f")" ] || { printf 'FAIL: snapshot orfao %s\n' "$(basename "$f")" >&2; falhas=$((falhas + 1)); }
done
[ "$falhas" -eq 0 ] || exit 1
printf 'ok: %s snapshots sem diff\n' "$(ls "$SNAP" | wc -l)"
