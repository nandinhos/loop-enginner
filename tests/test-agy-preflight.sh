#!/usr/bin/env bash
# Preflight do AGY: a CLI confirma, com '/model', o modelo e o esforco do impl
# e do verify antes de qualquer sessao. O mock resolve a selecao como a CLI
# 1.5.32 (o esforco faz parte do nome do modelo) e nunca chama engine real.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
cleanup() {
  if [ -f "$TMP/daemon.pid" ]; then kill "$(cat "$TMP/daemon.pid")" 2>/dev/null || true; fi
  [ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"
}
trap cleanup EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset

mkdir -p "$TMP/bin"
# calls: tipo (version, probe, session), modo, diretorio e argv sem o prompt.
cat > "$TMP/bin/agy" <<'MOCK'
#!/usr/bin/env bash
kind=session; mode=impl; line=""; model=""; effort=""; prev=""
for a in "$@"; do
  case "$a" in
    --version)      kind=version ;;
    --print=/model) kind=probe ;;
    --print=*)      ;;
    *)              line+="<$a>" ;;
  esac
  [ "$a" != plan ] || mode=verify
  case "$prev" in --model) model="$a" ;; --effort) effort="$a" ;; esac
  prev="$a"
done
printf '%s\t%s\t%s\t%s\n' "$kind" "$mode" "$PWD" "$line" >> "$MOCK_DIR/calls"

case "$kind" in
  version) printf '%s\n' "${MOCK_VERSION-1.5.32}"; exit 0 ;;
  probe)
    if [ -n "${MOCK_DAEMON:-}" ]; then sleep 120 & printf '%s\n' "$!" > "$MOCK_DAEMON"; fi
    case "${MOCK_PROBE:-}" in
      texto)  printf 'Claro! Qual modelo voce quer usar?\n'; exit 0 ;;
      rc)     printf 'gemini-4-hydrogen-low\tGemini 4 Hydrogen (Low)\n'; exit 3 ;;
      trava)  trap '' TERM; while :; do sleep 1; done ;;
      depois) [ ! -e "$MOCK_DIR/caiu" ] || { printf 'error: invalid model selection: offline\n' >&2; exit 1; } ;;
    esac
    sufixo=""
    case "$model" in
      ""|gemini-4-hydrogen) sufixo="${effort:-medium}" ;;
      gemini-4-hydrogen-*)  sufixo="${model##*-}"
        if [ -n "$effort" ] && [ "$effort" != "$sufixo" ]; then
          printf 'error: invalid model selection (--model "%s" --effort "%s"): --model %s conflicts with --effort=%s\n' \
            "$model" "$effort" "$model" "$effort" >&2
          exit 1
        fi ;;
      *) printf 'error: invalid model selection (--model "%s" --effort "%s"): model %s is not recognized\n' \
           "$model" "$effort" "$model" >&2
         exit 1 ;;
    esac
    printf 'gemini-4-hydrogen-%s\tGemini 4 Hydrogen (%s)\n' "$sufixo" "$sufixo"
    exit 0 ;;
esac

if [ "$mode" = impl ]; then
  if [ "${MOCK_PROBE:-}" = depois ] && [ ! -e "$MOCK_DIR/caiu" ]; then
    : > "$MOCK_DIR/caiu"
    sleep 60
    exit 1
  fi
  printf 'ok\n' > result.txt
  printf 'LOOP-TASK 1 DONE\n'
else
  printf 'TASK 1: DONE\n'
fi
MOCK
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
printf 'codex\t-\t%s\t-\n' "$PWD" >> "$MOCK_DIR/calls"
if [ -n "${MOCK_CODEX_TRAVA:-}" ] && [ ! -e "$MOCK_DIR/travou" ]; then
  : > "$MOCK_DIR/travou"
  sleep 60
  exit 1
fi
printf 'ok\n' > result.txt
printf 'LOOP-TASK 1 DONE\nTASK 1: DONE\n'
MOCK
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
printf 'claude\t-\t%s\t-\n' "$PWD" >> "$MOCK_DIR/calls"
printf 'ok\n' > result.txt
printf 'TASK 1: DONE\n'
printf '%s\n' '{"type":"result","is_error":false,"result":"TASK 1: DONE"}'
MOCK
# Encurta so o prazo da sonda, e prova que ele existe e termina em KILL.
cat > "$TMP/bin/timeout" <<'MOCK'
#!/usr/bin/env bash
if [ "${MOCK_PROBE:-}" = trava ] && [[ " $* " == *" --print=/model "* ]]; then
  [ "$1 $2 $3" = "-k 2 30" ] || { printf 'prazo inesperado: %s\n' "$1 $2 $3" >&2; exit 99; }
  shift 3
  exec /usr/bin/timeout -k 1 1 "$@"
fi
exec /usr/bin/timeout "$@"
MOCK
chmod +x "$TMP/bin/"*

new_repo() {
  git_init_repo "$1"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$1/PHASES.md"
  git -C "$1" add PHASES.md
  git -C "$1" commit -qm base
}

# run_case NOME [VAR=valor...] -- [args do run...]
run_case() {
  local name="$1"; shift
  local -a vars=()
  while [ "$1" != -- ]; do vars+=("$1"); shift; done
  shift
  mkdir -p "$TMP/mock-$name"
  [ -d "$TMP/repo-$name" ] || new_repo "$TMP/repo-$name"
  (
    cd "$TMP/repo-$name"
    env MOCK_DIR="$TMP/mock-$name" PATH="$TMP/bin:/usr/bin:/bin" ${vars[@]+"${vars[@]}"} \
      bash "$ROOT/bin/loop-enginner" run --max-cycles 1 --debug-rounds 0 \
        --test-cmd 'test -s result.txt' "$@" PHASES.md > "$TMP/run-$name.log" 2>&1
  )
}
die_log() { cat "$TMP/run-$1.log" >&2; cat "$TMP/mock-$1/calls" >&2 || true; fail "$1: $2"; }
must_run() { run_case "$@" || die_log "$1" 'o run deveria passar'; }
# calls NOME TIPO [MODO]: quantas chamadas daquele tipo.
calls() {
  [ -f "$TMP/mock-$1/calls" ] || { printf '0'; return 0; }
  awk -F '\t' -v k="$2" -v m="${3:-}" '$1 == k && (m == "" || $2 == m) { n++ } END { printf "%d", n }' "$TMP/mock-$1/calls"
}
expect_calls() { [ "$(calls "$1" "$2" "${4:-}")" -eq "$3" ] || die_log "$1" "esperava $3 chamada(s) $2 ${4:-}"; }
in_log() { grep -qF -- "$2" "$TMP/run-$1.log" || die_log "$1" "log sem: $2"; }

# must_reject NOME MODO TRECHO_DA_CLI [VAR=valor...] -- [args...]
must_reject() {
  local name="$1" mode="$2" text="$3" rc=0; shift 3
  run_case "$name" "$@" || rc=$?
  [ "$rc" -eq 1 ] || die_log "$name" "esperava saida 1, veio $rc"
  in_log "$name" "o AGY nao confirmou a sessao $mode"
  [ -z "$text" ] || in_log "$name" "$text"
  expect_calls "$name" session 0
  expect_calls "$name" codex 0
  expect_calls "$name" claude 0
}

A='--no-supervise --engine agy'
FAMILIA=gemini-4-hydrogen

# 1. o defeito: so o verify diverge, e antes ele so falhava depois do impl
# shellcheck disable=SC2086
{
must_reject conflito-verify verify "conflicts with --effort=high" \
  LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high -- $A
must_reject conflito-impl impl "conflicts with --effort=high" \
  LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_AGY_EFFORT=high \
  LOOP_ENGINNER_VERIFY_MODEL=$FAMILIA -- $A
must_reject verify-desconhecido verify "is not recognized" LOOP_ENGINNER_VERIFY_MODEL=nao-existe -- $A
printf 'ok: combinacao recusada pela CLI aborta antes de qualquer sessao, no impl e no verify\n'

# 2. resposta que nao prova a selecao
must_reject formato impl "Qual modelo voce quer usar" MOCK_PROBE=texto LOOP_ENGINNER_AGY_EFFORT=low -- $A
must_reject saida impl "saida 3" MOCK_PROBE=rc LOOP_ENGINNER_AGY_EFFORT=low -- $A
must_reject prazo impl "saida 137" MOCK_PROBE=trava LOOP_ENGINNER_AGY_EFFORT=low -- $A
printf 'ok: formato inesperado, saida diferente de 0 e prazo estourado recusam\n'

# 3. combinacao valida: a sonda leva os argumentos da sessao, fora do repo
must_run valida LOOP_ENGINNER_AGY_MODEL=$FAMILIA LOOP_ENGINNER_AGY_EFFORT=low LOOP_ENGINNER_VERIFY_EFFORT=high -- $A
for mode in impl verify; do
  expect_calls valida probe 1 $mode
  expect_calls valida session 1 $mode
  [ "$(awk -F '\t' -v m=$mode '$1 == "probe" && $2 == m { print $4 }' "$TMP/mock-valida/calls")" = \
    "$(awk -F '\t' -v m=$mode '$1 == "session" && $2 == m { print $4 }' "$TMP/mock-valida/calls")" ] \
    || die_log valida "a sonda do $mode nao levou os argumentos da sessao"
done
if awk -F '\t' '$1 != "session" { print $3 }' "$TMP/mock-valida/calls" | grep -qF "$TMP/repo-valida"; then
  die_log valida 'a sonda ou a leitura da versao rodou dentro do repositorio'
fi
awk -F '\t' '$1 != "session" { print $3 }' "$TMP/mock-valida/calls" | while IFS= read -r dir; do
  [ ! -e "$dir" ] || fail "diretorio temporario da sonda ficou para tras: $dir"
done
printf 'ok: sonda igual a sessao, em diretorio temporario removido\n'

# 4. quando nao ha o que conferir
must_run sem-selecao -- $A
expect_calls sem-selecao probe 0
expect_calls sem-selecao version 0
must_run sem-verify LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high -- $A --no-verify
expect_calls sem-verify probe 1
expect_calls sem-verify probe 1 impl
printf 'ok: sem modelo nem esforco nao sonda; --no-verify confere so o impl\n'

# 5. versao: so a partir da provada, por numero e nao por texto
for v in 1.5.31 1.10.0; do
  must_run "versao-$v" MOCK_VERSION=$v LOOP_ENGINNER_AGY_EFFORT=low -- $A
  expect_calls "versao-$v" probe 2
done
for v in 1.5.30 1.5.4 ilegivel; do
  must_run "versao-$v" MOCK_VERSION=$v LOOP_ENGINNER_AGY_EFFORT=low -- $A
  expect_calls "versao-$v" probe 0
  in_log "versao-$v" 'modelo e esforco do AGY nao conferidos'
done
printf 'ok: versao anterior ou ilegivel avisa e segue sem sonda\n'
}

# 6. cadeia: explicita recusa antes do engine principal; auto deixa o AGY fora
must_reject cadeia verify "conflicts with --effort=high" LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium \
  LOOP_ENGINNER_VERIFY_EFFORT=high -- --no-supervise --engine codex --fallback-chain 'codex agy'
must_run auto LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high \
  -- --no-supervise --engine codex --fallback-chain auto
in_log auto "'agy' fora da cadeia auto"
expect_calls auto codex 2
grep -F 'Pre-checks OK' "$TMP/run-auto.log" | grep -qF 'codex claude' || die_log auto 'a cadeia deveria seguir com o claude'
! grep -F 'Pre-checks OK' "$TMP/run-auto.log" | grep -qw agy || die_log auto 'o AGY continuou na cadeia'
# o modelo padrao do verify do claude (sonnet) nao e do AGY
must_run padrao-claude LOOP_ENGINNER_AGY_MODEL=$FAMILIA -- --no-supervise --engine claude --fallback-chain 'claude agy'
expect_calls padrao-claude probe 2
printf 'ok: cadeia explicita recusa, auto segue sem o AGY e o verify usa o modelo do proprio provider\n'

# 7. processo deixado pela CLI nao segura o preflight nem a trava do repo
must_run daemon MOCK_DAEMON="$TMP/daemon.pid" LOOP_ENGINNER_AGY_EFFORT=low -- --no-supervise --engine agy --no-verify
kill -0 "$(cat "$TMP/daemon.pid")" 2>/dev/null || fail 'daemon: o processo do mock deveria seguir vivo'
printf '\n## Phase 2: Outra\n- [ ] Criar resultado\n' >> "$TMP/repo-daemon/PHASES.md"
git -C "$TMP/repo-daemon" commit -qam 'mais uma fase'
must_run daemon -- --no-supervise --engine agy --no-verify
printf 'ok: processo deixado pela sonda nao herda a trava do run\n'

# 8. executavel informado por caminho relativo ao projeto
new_repo "$TMP/repo-relativo"
mkdir "$TMP/repo-relativo/tools"
cp "$TMP/bin/agy" "$TMP/repo-relativo/tools/agy"
git -C "$TMP/repo-relativo" add tools
git -C "$TMP/repo-relativo" commit -qm agy
must_run relativo LOOP_ENGINNER_AGY_BIN=tools/agy LOOP_ENGINNER_AGY_EFFORT=low -- --no-supervise --engine agy
expect_calls relativo probe 2
printf 'ok: caminho relativo do executavel continua valendo\n'

# 9. a retomada automatica repete a selecao ja confirmada: uma queda de rede
# nessa hora nao pode virar recusa do preflight
must_run retomada MOCK_PROBE=depois LOOP_ENGINNER_AGY_EFFORT=low LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=6 \
  LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 -- --engine agy
in_log retomada 'Acionando retomada automatica 1/'
expect_calls retomada probe 2
expect_calls retomada session 2 impl
# na cadeia auto a recusa so exclui, e a retomada refaz a cadeia: sem a sonda,
# o AGY recusado na primeira tentativa voltaria
must_run retomada-auto MOCK_CODEX_TRAVA=1 LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high \
  LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=6 LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 -- --engine codex --fallback-chain auto
in_log retomada-auto 'Acionando retomada automatica 1/'
[ "$(grep -c 'Pre-checks OK' "$TMP/run-retomada-auto.log")" -eq 2 ] || die_log retomada-auto 'esperava dois preflights'
! grep -F 'Pre-checks OK' "$TMP/run-retomada-auto.log" | grep -qw agy || die_log retomada-auto 'o AGY recusado voltou a cadeia'
printf 'ok: retomada automatica nao repete a sonda obrigatoria nem devolve o AGY recusado a cadeia auto\n'

# 10. --isolate: a sessao grava no worktree e pode ter trocado o executavel que
# mora nele. Ele nunca roda no host. O mock so consegue gravar em calls fora do
# sandbox: cada linha ali e uma execucao no host. Por ultimo, porque
# require_isolation encerra a suite quando nao ha bwrap.
# shellcheck source=/dev/null
. "$ROOT/lib/isolate.sh"
require_isolation
mkdir -p "$TMP/home" "$TMP/tmpdir"
ISO=(HOME="$TMP/home" TMPDIR="$TMP/tmpdir" LOOP_ENGINNER_AGY_EFFORT=low)
must_run iso-fora "${ISO[@]}" -- --no-supervise --engine agy --isolate
expect_calls iso-fora probe 2
expect_calls iso-fora session 0
for caso in relativo absoluto link; do
  repo="$TMP/repo-iso-$caso"
  new_repo "$repo"
  mkdir "$repo/tools"
  bin=tools/agy
  case "$caso" in
    link)     ln -s "$TMP/bin/agy" "$repo/tools/agy" ;;
    absoluto) cp "$TMP/bin/agy" "$repo/tools/agy"; ln -s "$repo/tools/agy" "$TMP/bin/agy-por-link"; bin="$TMP/bin/agy-por-link" ;;
    *)        cp "$TMP/bin/agy" "$repo/tools/agy" ;;
  esac
  git -C "$repo" add tools
  git -C "$repo" commit -qm agy
  must_run "iso-$caso" "${ISO[@]}" LOOP_ENGINNER_AGY_BIN="$bin" -- --no-supervise --engine agy --isolate
  [ ! -e "$TMP/mock-iso-$caso/calls" ] || die_log "iso-$caso" 'executavel do worktree rodou no host'
  in_log "iso-$caso" "modelo e esforco de 'agy' nao conferidos"
done
printf 'ok: sob --isolate, executavel do worktree nao roda no host\n'
