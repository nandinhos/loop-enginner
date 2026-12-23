#!/usr/bin/env bash
# LOOP_ENGINNER_VERIFY_EFFORT: esforco proprio da sessao verificadora nos quatro
# providers, recusa de valor invalido antes de qualquer sessao e META
# verify_model/verify_effort do run.tsv iguais ao argv do verify.
# Mock no PATH grava os argumentos (nunca chama engine real).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap '[ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset

mkdir -p "$TMP/bin"
# Uma linha por chamada: provider, modo e argv, com o texto do prompt trocado
# por <PROMPT> (o prompt tem texto livre, que nao e argumento de configuracao).
cat > "$TMP/bin/provider" <<'MOCK'
#!/usr/bin/env bash
provider="${0##*/}"; mode=impl; line=""; prev=""
for a in "$@"; do
  case "$a" in
    --tools|read-only|plan) mode=verify ;;
  esac
  if [ "$prev" = -p ]; then line+="<PROMPT>"
  else
    case "$a" in
      --print=*) line+="<--print=PROMPT>" ;;
      *)         line+="<$a>" ;;
    esac
  fi
  prev="$a"
done
printf '%s\t%s\t%s\n' "$provider" "$mode" "$line" >> "$MOCK_DIR/args"
case "$provider" in codex|opencode) cat >/dev/null ;; esac
if [ "$provider" = "${MOCK_QUOTA_PROVIDER:-}" ]; then
  printf 'quota exceeded\n'
  exit 1
fi
[ "$mode" = verify ] || printf 'ok\n' > result.txt
[ "$provider" = claude ] || printf 'LOOP-TASK 1 DONE\nTASK 1: DONE\n'
if [ "$provider" = claude ]; then
  printf '%s\n' '{"type":"result","is_error":false,"result":"TASK 1: DONE"}'
fi
exit 0
MOCK
chmod +x "$TMP/bin/provider"
for p in codex claude agy opencode; do ln -s provider "$TMP/bin/$p"; done

# run_case NOME ENGINE CADEIA [VAR=valor...] [-- args extras do run...]
run_case() {
  local name="$1" engine="$2" chain="$3"; shift 3
  local -a vars=()
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
  [ "$#" -eq 0 ] || shift
  local repo="$TMP/repo-$name"
  mkdir -p "$TMP/mock-$name"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  (
    cd "$repo"
    env MOCK_DIR="$TMP/mock-$name" PATH="$TMP/bin:/usr/bin:/bin" \
      LOOP_ENGINNER_FALLBACK_CHAIN="$chain" ${vars[@]+"${vars[@]}"} \
      bash "$ROOT/bin/loop-enginner" run --no-supervise --engine "$engine" \
        --max-cycles 1 --debug-rounds 0 --test-cmd 'test -s result.txt' \
        "$@" PHASES.md > "$TMP/run-$name.log" 2>&1
  )
}

must_run() { run_case "$@" || { cat "$TMP/run-$1.log"; fail "run $1 falhou"; }; }

# argv NOME MODO [PROVIDER]: argumentos da unica chamada daquele modo.
argv() {
  awk -F '\t' -v m="$2" -v p="${3:-}" '$2 == m && (p == "" || $1 == p) { print $3 }' "$TMP/mock-$1/args"
}

meta() { awk -F '\t' -v k="$2" '$1 == "META" && $2 == k { print $3 }' "$TMP/repo-$1/.loop-enginner/state/run.tsv"; }

# Todos os esforcos presentes num argv, um por linha, qualquer que seja o flag.
efforts() {
  { grep -oE '<(--effort|--variant)><[^>]*>' <<< "$1" | sed -E 's/^<[^>]*><(.*)>$/\1/'
    grep -oE '<model_reasoning_effort=[^>]*>' <<< "$1" | sed -E 's/^<[^=]*=(.*)>$/\1/'
  } || true
}

model_of() { { grep -oE '<--model><[^>]*>' <<< "$1" | sed -E 's/^<--model><(.*)>$/\1/'; } || true; }

# check_meta NOME [PROVIDER]: run.tsv igual ao argv do verify, ou '—' sem flag.
check_meta() {
  local v model effort
  v="$(argv "$1" verify "${2:-}")"
  [ -n "$v" ] || fail "$1: nenhuma chamada de verify"
  model="$(model_of "$v")"
  effort="$(efforts "$v")"
  [ "$(meta "$1" verify_model)" = "${model:-—}" ] \
    || fail "$1: META verify_model='$(meta "$1" verify_model)', argv='${model:-—}'"
  [ "$(meta "$1" verify_effort)" = "${effort:-—}" ] \
    || fail "$1: META verify_effort='$(meta "$1" verify_effort)', argv='${effort:-—}'"
}

no_dash() { ! grep -qF '—' "$TMP/mock-$1/args" || fail "$1: '—' chegou a uma CLI: $(cat "$TMP/mock-$1/args")"; }

CLAUDE_BASE='<--dangerously-skip-permissions><--strict-mcp-config><--setting-sources><project,local>'
CLAUDE_VERIFY_TAIL='<-p><PROMPT><--tools><Read,Glob,Grep><--output-format><stream-json><--verbose>'
CLAUDE_IMPL="$CLAUDE_BASE<--effort><low><-p><PROMPT><--output-format><stream-json><--verbose>"
CODEX_IMPL='<exec><--ignore-user-config><--sandbox><danger-full-access><-c><model_reasoning_effort=low><->'

# (a) com a variavel: um unico esforco no verify, impl intacta
for p in claude codex agy opencode; do
  must_run "set-$p" "$p" "" LOOP_ENGINNER_VERIFY_EFFORT=high -- --effort low
  v="$(argv "set-$p" verify)"
  [ "$(efforts "$v")" = high ] || fail "$p verify deveria ter so o esforco high: $v"
  [ "$(efforts "$(argv "set-$p" impl)")" = low ] || fail "$p impl deveria continuar com low: $(argv "set-$p" impl)"
  check_meta "set-$p"
  no_dash "set-$p"
done
[ "$(argv set-claude verify)" = "$CLAUDE_BASE<--model><sonnet><--effort><high>$CLAUDE_VERIFY_TAIL" ] \
  || fail "claude verify argv: $(argv set-claude verify)"
[ "$(argv set-claude impl)" = "$CLAUDE_IMPL" ] || fail "claude impl argv: $(argv set-claude impl)"
[ "$(argv set-codex verify)" = '<exec><--ignore-user-config><--sandbox><read-only><-c><model_reasoning_effort=high><->' ] \
  || fail "codex verify argv: $(argv set-codex verify)"
[ "$(argv set-codex impl)" = "$CODEX_IMPL" ] || fail "codex impl argv: $(argv set-codex impl)"
printf 'ok: LOOP_ENGINNER_VERIFY_EFFORT vale so no verify dos quatro providers, com um unico flag\n'

# (b) sem a variavel: claude e codex sem esforco; agy e opencode herdam o da impl
for p in claude codex agy opencode; do
  must_run "unset-$p" "$p" "" -- --effort low
  v="$(argv "unset-$p" verify)"
  case "$p" in
    claude|codex) [ -z "$(efforts "$v")" ] || fail "$p verify sem a variavel nao leva esforco: $v" ;;
    *)            [ "$(efforts "$v")" = low ] || fail "$p verify sem a variavel herda o da impl: $v" ;;
  esac
  [ "$(efforts "$(argv "unset-$p" impl)")" = low ] || fail "$p impl sem low: $(argv "unset-$p" impl)"
  check_meta "unset-$p"
  no_dash "unset-$p"
done
[ "$(argv unset-claude verify)" = "$CLAUDE_BASE<--model><sonnet>$CLAUDE_VERIFY_TAIL" ] \
  || fail "claude verify argv sem a variavel: $(argv unset-claude verify)"
[ "$(argv unset-claude impl)" = "$CLAUDE_IMPL" ] || fail "claude impl argv: $(argv unset-claude impl)"
[ "$(argv unset-codex verify)" = '<exec><--ignore-user-config><--sandbox><read-only><->' ] \
  || fail "codex verify argv sem a variavel: $(argv unset-codex verify)"
[ "$(argv unset-codex impl)" = "$CODEX_IMPL" ] || fail "codex impl argv: $(argv unset-codex impl)"
[ "$(meta unset-claude verify_model)" = sonnet ] && [ "$(meta unset-claude verify_effort)" = '—' ] \
  || fail 'claude sem variaveis deveria registrar sonnet e —'
printf 'ok: sem a variavel os argumentos de verify e impl continuam os de antes\n'

# (b2) o modelo da impl que o verify herda tambem vai para o run.tsv
must_run inherit-agy agy "" LOOP_ENGINNER_AGY_MODEL=m LOOP_ENGINNER_AGY_EFFORT=low
[ "$(meta inherit-agy verify_model)" = m ] && [ "$(meta inherit-agy verify_effort)" = low ] \
  || fail "agy deveria registrar m e low: $(meta inherit-agy verify_model) $(meta inherit-agy verify_effort)"
check_meta inherit-agy
must_run inherit-opencode opencode "" LOOP_ENGINNER_OPENCODE_MODEL=prov/m LOOP_ENGINNER_OPENCODE_VARIANT=minimal
check_meta inherit-opencode
[ "$(meta inherit-opencode verify_model)" = prov/m ] || fail 'opencode deveria registrar o modelo herdado'
printf 'ok: run.tsv registra o modelo e o esforco herdados da implementacao\n'

# (b3) fallback: o run.tsv acompanha o provider que passou a verificar
must_run fallback codex "codex claude" MOCK_QUOTA_PROVIDER=codex
[ "$(meta fallback provider)" = claude ] || fail "fallback nao trocou de provider: $(meta fallback provider)"
check_meta fallback claude
[ "$(meta fallback verify_model)" = sonnet ] || fail 'fallback manteve o verify_model do provider anterior'
no_dash fallback
printf 'ok: troca de provider atualiza verify_model e verify_effort\n'

# (c) valor fora da regra: saida 1, mensagem, nenhuma chamada ao provider
# rejected NOME ENGINE CADEIA VALOR PROVIDER_CITADO
rejected() {
  local name="$1" rc=0
  run_case "$name" "$2" "$3" "LOOP_ENGINNER_VERIFY_EFFORT=$4" || rc=$?
  [ "$rc" -eq 1 ] || { cat "$TMP/run-$name.log"; fail "$name: esperava saida 1, veio $rc"; }
  grep -qF "LOOP_ENGINNER_VERIFY_EFFORT: '$4' no provider '$5'" "$TMP/run-$name.log" \
    || { cat "$TMP/run-$name.log"; fail "$name: mensagem sem a variavel, o valor e o provider"; }
  [ ! -e "$TMP/mock-$name/args" ] || fail "$name: o provider foi chamado: $(cat "$TMP/mock-$name/args")"
}

rejected bad-claude claude "" altissimo claude
rejected minimal-claude claude "" minimal claude
rejected minimal-chain opencode "opencode claude" minimal claude
rejected bad-variant opencode "" 'com espaco' opencode
rejected dash opencode "" '—' opencode
must_run minimal-opencode opencode "" LOOP_ENGINNER_VERIFY_EFFORT=minimal
[ "$(efforts "$(argv minimal-opencode verify)")" = minimal ] || fail 'opencode deveria aceitar minimal'
check_meta minimal-opencode
no_dash minimal-opencode
printf 'ok: valor invalido para qualquer provider da cadeia aborta antes de qualquer sessao\n'
