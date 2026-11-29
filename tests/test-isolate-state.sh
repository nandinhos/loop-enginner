#!/usr/bin/env bash
# Protecao do estado do provider sob --isolate (sem engine real): entradas
# existentes ficam somente leitura, entradas novas e as declaradas descartaveis
# somem com a sessao, e a credencial declarada volta ao host so por promocao
# condicionada (arquivo regular, original inalterado, rename atomico).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"

TMP="$(mktemp -d)"
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

# shellcheck source=lib/isolate.sh
source "$ROOT/lib/isolate.sh"

if ! isolate_check >/dev/null 2>&1; then
  if [ "${CI_REQUIRE_BWRAP:-0}" = 1 ]; then
    printf 'FALHOU: isolamento obrigatorio indisponivel (%s)\n' "$(isolate_check 2>&1 | head -1)" >&2
    exit 1
  fi
  printf 'PULADO: bwrap indisponivel\n'
  exit 0
fi

REPO="$TMP/repo"
git init -q "$REPO"
git -C "$REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base

novo_estado() {
  S="$TMP/estado"
  rm -rf "$S" "$TMP/priv"
  mkdir -p "$S/bin" "$S/cache" "$TMP/priv"
  chmod 700 "$TMP/priv"
  printf 'cfg\n' > "$S/config.toml"
  printf 'tool\n' > "$S/bin/tool"
  printf 'c0\n' > "$S/cache/c"
  printf 'token-antigo\n' > "$S/auth.json"
  chmod 600 "$S/auth.json"
  ln -s config.toml "$S/link-cfg"
  LAYOUT="$(printf 'cred\t%s\nscratch\t%s\nscratch\t%s\n' "$S/auth.json" "$S/cache" "$S/*.db*")"
}

sessao() {
  ISOLATE_STATE_PRIV="$TMP/priv"
  ISOLATE_STATE_LAYOUT="$LAYOUT"
  isolate_args impl "$REPO" "$S" || return 1
  bwrap "${ISOLATE_ARGS[@]}" bash -c "$1" _ "$S"
}

# 1. adulteracao de config, executavel e entrada nova nao persiste; credencial
#    trocada por rename e promovida
novo_estado
modo0="$(stat -c %a "$S/auth.json")"
sessao '
  S="$1"
  printf "hack\n" >> "$S/config.toml" 2>/dev/null && echo config-ESCRITO
  printf "hack\n" > "$S/link-cfg" 2>/dev/null && echo link-ESCRITO
  touch "$S/bin/evil" 2>/dev/null && echo bin-ESCRITO
  printf "{}\n" > "$S/hooks.json" || exit 11
  printf "c1\n" > "$S/cache/c" || exit 12
  printf "w\n" > "$S/state.db-wal" || exit 13
  grep -q token-antigo "$S/auth.json" || exit 14
  printf "token-novo\n" > "$S/auth.json.tmp" && mv "$S/auth.json.tmp" "$S/auth.json" || exit 15
' > "$TMP/s1.out" 2>&1 || { cat "$TMP/s1.out" >&2; fail 'sessao 1 falhou'; }
! grep -q ESCRITO "$TMP/s1.out" || fail "entrada existente gravavel: $(grep ESCRITO "$TMP/s1.out")"
isolate_state_promote > "$TMP/p1.out" 2>&1 || { cat "$TMP/p1.out" >&2; fail 'promocao legitima recusada'; }
[ "$(cat "$S/config.toml")" = cfg ] || fail 'config adulterada persistiu'
[ ! -e "$S/bin/evil" ] || fail 'executavel novo persistiu'
[ ! -e "$S/hooks.json" ] || fail 'entrada nova persistiu'
[ ! -e "$S/state.db-wal" ] || fail 'banco descartavel persistiu'
[ "$(cat "$S/cache/c")" = c0 ] || fail 'cache descartavel persistiu'
[ "$(cat "$S/auth.json")" = token-novo ] || fail 'credencial rotacionada nao foi promovida'
[ "$(stat -c %a "$S/auth.json")" = "$modo0" ] || fail 'promocao mudou o modo da credencial'
[ -L "$S/link-cfg" ] || fail 'link do estado foi substituido'
! grep -q token "$TMP/p1.out" || fail 'promocao registrou conteudo da credencial'
printf 'ok: config, executavel e entrada nova descartados; credencial promovida\n'

# 2. conflito: o host mudou a credencial durante a sessao -> nao sobrescreve
novo_estado
sessao '
  S="$1"
  printf "token-sessao\n" > "$S/auth.json.tmp" && mv "$S/auth.json.tmp" "$S/auth.json"
' > /dev/null 2>&1 || fail 'sessao 2 falhou'
printf 'token-host\n' > "$S/auth.json"
if isolate_state_promote > "$TMP/p2.out" 2>&1; then
  fail 'conflito de credencial foi aceito'
fi
[ "$(cat "$S/auth.json")" = token-host ] || fail 'conflito sobrescreveu a credencial do host'
grep -q 'conflito' "$TMP/p2.out" || fail "conflito sem mensagem explicita: $(cat "$TMP/p2.out")"
printf 'ok: conflito de credencial recusado sem sobrescrever o host\n'

# 3. candidata trocada por link -> recusada
novo_estado
sessao '
  S="$1"
  rm -f "$S/auth.json" && ln -s /etc/hostname "$S/auth.json"
' > /dev/null 2>&1 || fail 'sessao 3 falhou'
if isolate_state_promote > "$TMP/p3.out" 2>&1; then
  fail 'credencial candidata por link foi aceita'
fi
[ "$(cat "$S/auth.json")" = token-antigo ] || fail 'link candidato alterou a credencial'
[ ! -L "$S/auth.json" ] || fail 'credencial virou link'
printf 'ok: credencial candidata por link recusada\n'

# 4. sessao sem troca de credencial: nada a promover
novo_estado
sessao 'true' > /dev/null 2>&1 || fail 'sessao 4 falhou'
isolate_state_promote > /dev/null 2>&1 || fail 'sessao sem troca falhou na promocao'
[ "$(cat "$S/auth.json")" = token-antigo ] || fail 'credencial mudou sem troca'
printf 'ok: credencial inalterada nao e reescrita\n'

# 5. credencial declarada que ja e link -> isolamento recusado
novo_estado
mv "$S/auth.json" "$S/auth-real.json"
ln -s auth-real.json "$S/auth.json"
if sessao 'true' > /dev/null 2>&1; then
  fail 'credencial declarada como link foi aceita'
fi
printf 'ok: credencial declarada como link recusa o isolamento\n'

# 6. layout fora dos diretorios de estado -> recusado
novo_estado
LAYOUT="$(printf 'cred\t%s\n' "$TMP/fora/auth.json")"
if sessao 'true' > /dev/null 2>&1; then
  fail 'layout fora dos diretorios de estado foi aceito'
fi
LAYOUT="$(printf 'invalido\t%s\n' "$S/auth.json")"
if sessao 'true' > /dev/null 2>&1; then
  fail 'tipo de layout invalido foi aceito'
fi
printf 'ok: layout fora do estado ou com tipo invalido recusado\n'

# 7. socket no estado nao fica alcancavel pelo caminho original
novo_estado
if command -v python3 >/dev/null 2>&1; then
  python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$S/ipc.sock"
  [ -S "$S/ipc.sock" ] || fail 'socket de teste nao criado'
  sessao '[ -S "$1/ipc.sock" ] && echo socket-VISIVEL; true' > "$TMP/s7.out" 2>&1 || fail 'sessao 7 falhou'
  ! grep -q socket-VISIVEL "$TMP/s7.out" || fail 'socket do estado exposto na sessao'
  printf 'ok: socket do estado nao exposto\n'
else
  printf 'SKIP: python3 indisponivel para criar socket\n'
fi

# 8. diretorio inteiro descartavel e arquivo de estado avulso
novo_estado
printf '{"a":0}\n' > "$TMP/estado.json"
mkdir -p "$TMP/scratch-dir"
printf 'x\n' > "$TMP/scratch-dir/velho"
ISOLATE_STATE_PRIV="$TMP/priv"
ISOLATE_STATE_LAYOUT="$(printf 'scratch\t%s\n' "$TMP/scratch-dir")"
isolate_args impl "$REPO" "$TMP/estado.json" "$TMP/scratch-dir" || fail 'estado avulso recusado'
bwrap "${ISOLATE_ARGS[@]}" bash -c '
  grep -q "\"a\":0" "$1" || exit 21
  printf "{\"a\":1}\n" > "$1" || exit 22
  [ ! -e "$2/velho" ] || exit 23
  touch "$2/novo" || exit 24
' _ "$TMP/estado.json" "$TMP/scratch-dir" || fail 'sessao 8 falhou'
isolate_state_promote > /dev/null 2>&1 || fail 'promocao sem credencial falhou'
grep -q '"a":0' "$TMP/estado.json" || fail 'arquivo de estado avulso adulterado persistiu'
[ -e "$TMP/scratch-dir/velho" ] && [ ! -e "$TMP/scratch-dir/novo" ] || fail 'diretorio descartavel vazou para o host'
printf 'ok: arquivo avulso e diretorio descartavel nao persistem\n'

# 9. duas credenciais: uma em conflito impede gravar a outra (par consistente)
novo_estado
printf 'par-antigo\n' > "$S/par.json"
LAYOUT="$(printf 'cred\t%s\ncred\t%s\n' "$S/auth.json" "$S/par.json")"
sessao '
  S="$1"
  printf "token-novo\n" > "$S/auth.json"
  printf "par-novo\n" > "$S/par.json"
' > /dev/null 2>&1 || fail 'sessao 9 falhou'
printf 'par-host\n' > "$S/par.json"
if isolate_state_promote > /dev/null 2>&1; then
  fail 'promocao parcial com conflito foi aceita'
fi
[ "$(cat "$S/auth.json")" = token-antigo ] || fail 'credencial gravada apesar do conflito na outra'
[ "$(cat "$S/par.json")" = par-host ] || fail 'conflito sobrescreveu a segunda credencial'
printf 'ok: conflito numa credencial impede gravar qualquer outra\n'

# 10. copia: entrada existente vira copia privada gravavel, descartada (ex.:
#     bin/ do provider, que reescreve um script a cada sessao)
novo_estado
LAYOUT="$(printf 'copia\t%s\n' "$S/bin")"
sessao '
  S="$1"
  grep -q tool "$S/bin/tool" || exit 41
  printf "script\n" > "$S/bin/agentapi" || exit 42
  printf "hack\n" >> "$S/bin/tool" || exit 43
' > "$TMP/s10.out" 2>&1 || { cat "$TMP/s10.out" >&2; fail 'entrada copia nao gravavel na sessao'; }
[ ! -e "$S/bin/agentapi" ] || fail 'arquivo novo em entrada copia persistiu'
[ "$(cat "$S/bin/tool")" = tool ] || fail 'alteracao em entrada copia persistiu'
printf 'ok: entrada copia gravavel na sessao e descartada no host\n'

# 11. copia acima do limite e recusada (fail-closed, sem copiar)
novo_estado
LAYOUT="$(printf 'copia\t%s\n' "$S/bin")"
if ISOLATE_STATE_COPY_MAX=1 sessao 'true' > "$TMP/s11.out" 2>&1; then
  fail 'copia acima do limite foi aceita'
fi
grep -q 'limite' "$TMP/s11.out" || fail "recusa de copia sem citar o limite: $(cat "$TMP/s11.out")"
printf 'ok: copia acima do limite recusada\n'
