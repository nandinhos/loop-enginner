#!/usr/bin/env bash
# O leitor do stream (stream_watch) so observa a saida do engine: um texto
# qualquer nessa saida nao pode derrubar a sessao. O engine pode imprimir
# codigo-fonte com os mesmos padroes que o leitor procura (rodando sobre este
# repositorio, ele le lib/loop.sh). Antes, uma linha com "name":"TaskUpdate"
# sem taskId, ou "task":{"id":""}, abortava o leitor com "bad array subscript";
# com pipefail, o tee e o engine perdiam o pipe e a sessao saia com 1 (gate 0
# vermelho, sem a causa no log do ciclo).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

# Linhas que o leitor procura, como aparecem quando o engine imprime o
# proprio codigo do leitor, ou com valores que ele nao pode usar como indice.
POISON="$TMP/poison.txt"
cat > "$POISON" <<'EOF'
      *'"name":"TaskUpdate"'*)
        val="${line#*'"task":{"id":"'}"; val="${val%%\"*}"
{"type":"tool_use","name":"TaskUpdate","input":{"status":"completed"}}
{"task":{"id":""}}
LOOP-TASK 08 START
LOOP-TASK 99999999999 START
EOF

# 1. Unidade: o leitor sobrevive as linhas envenenadas e reemite todas.
# shellcheck disable=SC2016
out="$(timeout 20 bash -c '
  set -euo pipefail
  root="$1"; poison="$2"; live="$3"; set --
  LOOP_ENGINNER_LIB_ONLY=1 source "$root/lib/loop.sh"
  { cat "$poison"; printf "sentinela-final\n"; } | stream_watch "$live" 1 0 ""
  echo "rc=$?"
' _ "$ROOT" "$POISON" "$TMP/live.tsv" 2>&1)" || fail "stream_watch abortou ou travou: $out"
assert_contains "$out" "sentinela-final" "leitor parou antes do fim da entrada"
assert_contains "$out" "rc=0" "leitor saiu com erro"
case "$out" in
  *"bad array subscript"*|*"value too great"*) printf '%s\n' "$out" >&2; fail "leitor ainda gera erro de expansao" ;;
esac
printf 'ok: stream_watch ignora indice vazio, octal e numero gigante e reemite tudo\n'

# 2. Contencao: se o leitor morrer por qualquer motivo, a sessao segue. O
# codigo de saida passa a ser so o do engine, e a saida continua chegando.
# shellcheck disable=SC2016
out="$(timeout 20 bash -c '
  set -euo pipefail
  root="$1"; set --
  LOOP_ENGINNER_LIB_ONLY=1 source "$root/lib/loop.sh"
  stream_watch() { IFS= read -r _; return 7; }   # leitor que morre na 1a linha
  rc=0
  ( set -o pipefail
    printf "a\nb\nc\n" | stream_watch_contained /dev/null 1 0 "" ) || rc=$?
  echo "rc=$rc"
' _ "$ROOT" 2>&1)" || fail "contencao falhou: $out"
assert_contains "$out" "rc=0" "a falha do leitor vazou para o codigo de saida da sessao"
assert_contains "$out" "c" "a saida depois da falha do leitor se perdeu"
assert_contains "$out" "Leitor do stream parou" "falha do leitor sem aviso"
printf 'ok: stream_watch_contained isola a falha do leitor\n'

# 3. Ponta a ponta: o engine imprime as linhas envenenadas no meio da sessao,
# segue trabalhando e conclui. A fase tem que ser commitada, com o log do
# ciclo completo.
REPO="$TMP/repo"; BIN="$TMP/bin"
mkdir -p "$BIN"
cat > "$BIN/codex" <<MOCK
#!/usr/bin/env bash
cat >/dev/null
printf 'LOOP-TASK 1 START\n'
cat '$POISON'
sleep 0.5
for i in 1 2 3 4 5; do printf 'depois-do-veneno %s\n' "\$i"; done
printf 'implementado pelo mock\n' > feature.txt
printf 'LOOP-TASK 1 DONE\n'
exit 0
MOCK
chmod +x "$BIN/codex"
git_init_repo "$REPO"
cat > "$REPO/PHASES.md" <<'EOF'
# Plano de teste

## Phase 1: Criar feature.txt

- [ ] Criar o arquivo feature.txt com uma linha de texto
EOF
git -C "$REPO" add PHASES.md
git -C "$REPO" commit -qm "plano de teste"
rc=0
(cd "$REPO" && PATH="$BIN:$PATH" timeout 120 bash "$CLI" run --no-supervise --engine codex \
  --max-cycles 1 --no-verify --test-cmd true PHASES.md) > "$TMP/run.log" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || { tail -n 30 "$TMP/run.log" >&2; fail "run saiu com $rc (sessao derrubada pelo leitor)"; }
subject="$(git -C "$REPO" log -1 --pretty=%s)"
case "$subject" in
  "feat(phase-1):"*) ;;
  *) fail "fase nao commitada: $subject" ;;
esac
cycle_log="$(find "$REPO/.loop-enginner/logs" -name 'phase-01.cycle-1.log' | head -n 1)"
[ -n "$cycle_log" ] || fail "log do ciclo 1 ausente"
grep -q 'depois-do-veneno 5' "$cycle_log" || fail "log do ciclo truncado depois das linhas envenenadas"
printf 'ok: sessao conclui e commita mesmo com o engine imprimindo os padroes do leitor\n'
