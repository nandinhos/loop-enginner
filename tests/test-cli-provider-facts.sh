#!/usr/bin/env bash
# Fatos de cada provider que a CLI usa (config, status, doctor): binario,
# variaveis de modelo e esforco, chamada de verificacao e autenticacao. Mocks
# no PATH, nunca engine real.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# Rodada direto (juiz, sessao do loop), a suite nao herda a configuracao do
# chamador: o status abaixo leria um CLAUDE_MODEL exportado no lugar do arquivo.
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset

export HOME="$TMP/home" NO_COLOR=1 LC_ALL=C.UTF-8
mkdir -p "$HOME" "$TMP/bin" "$TMP/args"
export LOOP_ENGINNER_AGY_BIN=agy-custom LOOP_ENGINNER_OPENCODE_BIN=oc-custom
export ARGS_DIR="$TMP/args"

# Mock comum: grava argv (<arg> por argumento, vazio incluido) e se
# CLAUDECODE chegou; responde o token da verificacao; autenticacao conforme
# AUTH_OK; catalogo de modelos.
cat > "$TMP/bin/mock" <<'MOCK'
#!/usr/bin/env bash
name="${0##*/}"
{ printf 'CLAUDECODE=%s ' "${CLAUDECODE-unset}"; printf '<%s>' "$@"; printf '\n'; } >> "$ARGS_DIR/$name"
case "$*" in
  'auth status'|'login status') [ "${AUTH_OK:-1}" = 1 ]; exit ;;
  models*) printf 'modelo-a\nopencode-go/modelo-b\n'; exit 0 ;;
esac
for a in "$@"; do grep -oE 'LOOP_CHECK_[0-9]+_[0-9]+' <<< "$a" || true; done
MOCK
chmod +x "$TMP/bin/mock"
for b in codex claude agy-custom oc-custom; do ln -s mock "$TMP/bin/$b"; done
P="$TMP/bin:/usr/local/bin:/usr/bin:/bin"

new_repo() {
  local r="$TMP/repo-$1"
  mkdir -p "$r"
  git -C "$r" init -q
  bash "$CLI" install --target "$r" >/dev/null
  printf '%s' "$r"
}
token() { sed -E 's/LOOP_CHECK_[0-9]+_[0-9]+/TOKEN/g'; }
cfg_get() { bash -c 'source "$1"; printf "%s" "${!2-}"' _ "$1/.loop-enginner/config.env" "$2"; }

# 1. config --check: a chamada de verificacao de cada provider, argumento a
#    argumento, e as chaves gravadas no config.env
PROMPT='Responda exclusivamente com TOKEN. Não use ferramentas.'
check_case() { # provider binario modelo esforco argv-esperado chave-modelo chave-esforco
  local p="$1" bin="$2" model="$3" eff="$4" want="$5" mkey="$6" ekey="$7" r got
  r="$(new_repo "check-$p")"
  rm -f "$ARGS_DIR/$bin"
  CLAUDECODE=1 PATH="$P" bash "$CLI" config --target "$r" --check --engine "$p" \
    --model "$model" --effort "$eff" --fallback-chain none > "$TMP/check-$p.log" 2>&1 \
    || { cat "$TMP/check-$p.log"; fail "config --check de $p falhou"; }
  got="$(token < "$ARGS_DIR/$bin")"
  [ "$got" = "$want" ] || fail "verificacao de $p com argv inesperado:
  obtido:   $got
  esperado: $want"
  [ "$(cfg_get "$r" "$mkey")" = "$model" ] || fail "config de $p sem $mkey=$model"
  [ "$(cfg_get "$r" "$ekey")" = "$eff" ] || fail "config de $p sem $ekey=$eff"
}
check_case codex codex m1 high \
  "CLAUDECODE=1 <exec><--sandbox><read-only><--skip-git-repo-check><--ephemeral><--model><m1><-c><model_reasoning_effort=high><$PROMPT>" \
  LOOP_ENGINNER_CODEX_MODEL LOOP_ENGINNER_CODEX_REASONING_EFFORT
check_case claude claude m2 max \
  "CLAUDECODE=unset <--no-session-persistence><--tools><><--model><m2><--effort><max><--print><$PROMPT>" \
  CLAUDE_MODEL LOOP_ENGINNER_CLAUDE_EFFORT
check_case agy agy-custom m3 low \
  "CLAUDECODE=1 <--mode><plan><--sandbox><--output-format><text><--model><m3><--effort><low><--print=$PROMPT>" \
  LOOP_ENGINNER_AGY_MODEL LOOP_ENGINNER_AGY_EFFORT
check_case opencode oc-custom p/m4 var_1 \
  "CLAUDECODE=1 <run><--agent><plan><--format><default><--model><p/m4><--variant><var_1><$PROMPT>" \
  LOOP_ENGINNER_OPENCODE_MODEL LOOP_ENGINNER_OPENCODE_VARIANT
printf 'ok: config --check monta a verificacao e grava as chaves de cada provider\n'

# 2. esforco: niveis fixos para codex/claude/agy, variante livre no opencode
r="$(new_repo esforco)"
for p in codex claude agy; do
  if PATH="$P" bash "$CLI" config --target "$r" --engine "$p" --effort var_1 > "$TMP/eff.log" 2>&1; then
    fail "$p aceitou esforco fora dos niveis"
  fi
  grep -q 'esforco invalido: var_1' "$TMP/eff.log" || fail "$p sem mensagem de esforco invalido: $(cat "$TMP/eff.log")"
done
if PATH="$P" bash "$CLI" config --target "$r" --engine opencode --effort 'a b' > "$TMP/eff.log" 2>&1; then
  fail 'opencode aceitou variante com espaco'
fi
grep -q 'variante invalida: a b' "$TMP/eff.log" || fail "opencode sem mensagem de variante invalida: $(cat "$TMP/eff.log")"
printf 'ok: esforco validado por tipo (niveis ou variante)\n'

# 3. status: binarios (inclusive os nomes customizados) e modelo/esforco do
#    provider configurado
for p in codex claude agy opencode; do
  out="$(PATH="$P" bash "$CLI" status --target "$TMP/repo-check-$p")"
  case "$p" in
    codex) want='engine=codex modelo=m1 esforço=high' ;;
    claude) want='engine=claude modelo=m2 esforço=max' ;;
    agy) want='engine=agy modelo=m3 esforço=low' ;;
    opencode) want='engine=opencode modelo=p/m4 esforço=var_1' ;;
  esac
  grep -qF "config:   $want fallback=nenhum" <<< "$out" || fail "status de $p sem '$want': $out"
done
grep -qxF "engines:  codex=$TMP/bin/codex claude=$TMP/bin/claude agy=$TMP/bin/agy-custom opencode=$TMP/bin/oc-custom" <<< "$out" \
  || fail "status sem os binarios: $out"
out="$(PATH=/usr/bin:/bin bash "$CLI" status --target "$TMP/repo-check-codex")"
grep -qxF 'engines:  codex=ausente claude=ausente agy=ausente opencode=ausente' <<< "$out" || fail "status sem 'ausente': $out"
printf 'ok: status mostra binarios e a configuracao de cada provider\n'

# 4. doctor: engines no PATH (nomes customizados) e autenticacao de claude e
#    codex, nessa ordem
out="$(PATH="$P" bash "$CLI" doctor 2>&1)" || fail "doctor falhou: $out"
grep -qF 'ok      engines no PATH: codex claude agy opencode' <<< "$out" || fail "doctor sem as engines: $out"
auth="$(grep -E '^  (ok|--) +[a-z]+: autenticacao' <<< "$out")"
[ "$auth" = '  ok      claude: autenticacao informada pela CLI (modelo nao testado)
  ok      codex: autenticacao informada pela CLI (modelo nao testado)' ] || fail "doctor com autenticacao inesperada: $auth"
grep -qx 'CLAUDECODE=unset <auth><status>' "$ARGS_DIR/claude" || grep -qx 'CLAUDECODE=1 <auth><status>' "$ARGS_DIR/claude" \
  || fail "doctor nao chamou 'claude auth status': $(cat "$ARGS_DIR/claude")"
grep -q '<login><status>' "$ARGS_DIR/codex" || fail "doctor nao chamou 'codex login status'"
out="$(AUTH_OK=0 PATH="$P" bash "$CLI" doctor 2>&1)" || fail "doctor falhou sem autenticacao: $out"
auth="$(grep -E '^  (ok|--) +[a-z]+: autenticacao' <<< "$out")"
[ "$auth" = '  --      claude: autenticacao indisponivel ou nao confirmada
  --      codex: autenticacao indisponivel ou nao confirmada' ] || fail "doctor sem o aviso de autenticacao: $auth"
printf 'ok: doctor detecta engines e autenticacao de cada provider\n'

# 5. config interativo (pseudoterminal): deteccao no menu, catalogo de
#    modelos, padroes de modelo e esforco lidos das variaveis do provider
if command -v script >/dev/null 2>&1; then
  interativo() { # repo entradas...
    local r="$1"; shift
    printf '%s\n' "$@" '' '' '' '' '' '' | PATH="${IPATH:-$P}" timeout 30 script -qec "bash '$CLI' config --target '$r'" /dev/null \
      | sed 's/\x1b\[[0-9;]*m//g; s/\r//g'
  }
  out="$(interativo "$TMP/repo-check-claude" 4)"
  for p in agy opencode codex claude; do
    grep -qE "^  [1-4]\) $p +instalada +login (confirmado|não confirmado|não verificável)( |$)" <<< "$out" || fail "menu sem $p detectado: $out"
  done
  grep -qF 'Escolha [1-1, padrao: m2]: ' <<< "$out" || fail "menu sem o modelo atual do claude: $out"
  grep -qE '^  5\) max +\[atual\]' <<< "$out" || fail "menu sem o esforco atual do claude: $out"
  out="$(interativo "$TMP/repo-check-opencode" 2)"
  grep -qE '^  1\) opencode-go/modelo-b' <<< "$out" || fail "menu sem o catalogo do opencode: $out"
  out="$(interativo "$TMP/repo-check-agy" 1)"
  grep -qE '^  2\) opencode-go/modelo-b' <<< "$out" || fail "menu sem o catalogo do agy: $out"
  grep -qE '^  1\) low +\[atual\]' <<< "$out" || fail "menu sem o esforco atual do agy: $out"
  out="$(interativo "$TMP/repo-check-opencode" 2)"
  grep -qF 'Variante [Enter para var_1]: ' <<< "$out" || fail "menu sem a variante atual do opencode: $out"
  out="$(IPATH=/usr/bin:/bin interativo "$TMP/repo-check-codex" 3)"
  ! grep -qE '^  [1-4]\) [a-z]+ +instalada( |$)' <<< "$out" || fail "menu detectou engine fora do PATH: $out"
  printf 'ok: config interativo detecta engines e le padroes de cada provider\n'
else
  printf 'PULADO: script (util-linux) ausente; menu interativo nao testado\n'
fi

# 6. contrato: todo adapter publica os fatos que a CLI le e esta na lista de
#    providers da CLI (um quinto adapter nao esquece nenhum)
provs="$(sed -n 's/^CLI_PROVIDERS=(\(.*\))$/\1/p' "$CLI")"
[ -n "$provs" ] || fail 'CLI_PROVIDERS nao encontrado na CLI'
for f in "$ROOT"/adapters/*.sh; do
  p="$(basename "$f" .sh)"
  grep -qw -- "$p" <<< "$provs" || fail "adapter $p fora de CLI_PROVIDERS ($provs)"
  out="$(bash -c 'source "$1" || exit 1
    for c in bin model_var effort_var effort_kind; do printf "%s=%s\n" "$c" "$("adapter_$2_meta" "$c")"; done
    declare -F "adapter_$2_probe_args" >/dev/null && echo probe=ok' _ "$f" "$p")" || fail "adapter $p nao carrega"
  for c in bin model_var effort_var; do
    v="$(sed -n "s/^$c=//p" <<< "$out")"
    [ -n "$v" ] && [ "$v" != '—' ] || fail "adapter $p sem o campo $c no meta"
  done
  grep -qxE 'effort_kind=(levels|variant)' <<< "$out" || fail "adapter $p com effort_kind invalido: $out"
  grep -qx 'probe=ok' <<< "$out" || fail "adapter $p sem adapter_${p}_probe_args"
done
printf 'ok: todo adapter publica bin, model_var, effort_var, effort_kind e probe_args\n'
