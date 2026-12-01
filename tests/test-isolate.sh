#!/usr/bin/env bash
# lib/isolate.sh: sessao isolada com bwrap escreve so no worktree (impl) e nunca
# na $HOME, fora do worktree ou em .loop-enginner/. Sem suporte a user
# namespace o teste se declara PULADO (nunca verde em silencio).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"

# 1. fail-closed: sem bwrap no PATH o check falha explicando
mkdir -p "$TMP/vazio"
if out="$(PATH="$TMP/vazio" isolate_check 2>&1)"; then fail 'isolate_check passou sem bwrap'; fi
grep -q 'bwrap' <<< "$out" || fail "mensagem sem citar bwrap: $out"
mkdir -p "$TMP/bwrap-quebrado"
printf '#!/bin/sh\necho "bwrap: setting up uid map: Permission denied" >&2\nexit 1\n' > "$TMP/bwrap-quebrado/bwrap"
chmod +x "$TMP/bwrap-quebrado/bwrap"
if out="$(PATH="$TMP/bwrap-quebrado:/usr/bin:/bin" isolate_check 2>&1)"; then fail 'isolate_check passou com bwrap que nao cria sandbox'; fi
grep -q 'uid map' <<< "$out" || fail "mensagem sem a causa do bwrap: $out"
printf 'ok: isolate_check e fail-closed sem bwrap e com sandbox bloqueado\n'

if ! isolate_check >/dev/null 2>&1; then
  if [ "${CI_REQUIRE_BWRAP:-0}" = 1 ]; then
    printf 'FALHOU: isolamento obrigatorio indisponivel (%s)\n' "$(isolate_check 2>&1 | head -1)" >&2
    exit 1
  fi
  printf 'PULADO: bwrap indisponivel ou user namespace bloqueado (%s)\n' "$(isolate_check 2>&1 | head -1)"
  exit 0
fi

REPO="$TMP/repo"
mkdir -p "$REPO/.loop-enginner" "$TMP/fora"
git -C "$REPO" init -q
H="$HOME/.loop-enginner-isolate-test-$$"
rm -f "$H"

# run_isolated MODO SCRIPT: roda bash -c SCRIPT dentro do isolamento
run_isolated() {
  isolate_args "$1" "$REPO"
  bwrap "${ISOLATE_ARGS[@]}" bash -c "$2"
}

# 2. impl: escreve no worktree e no git-dir; nada na $HOME, em .loop-enginner/ ou fora
run_isolated impl "
  touch '$REPO/dentro.txt' && echo dentro-ok
  touch '$REPO/.git/marca' && echo git-ok
  touch '$REPO/.loop-enginner/x' 2>/dev/null && echo estado-ESCRITO
  touch '$H' 2>/dev/null && echo home-ESCRITA
  touch '$TMP/fora/x' 2>/dev/null; true
  touch /tmp/privado && echo tmp-ok
" > "$TMP/impl.out" 2>&1 || true
grep -q dentro-ok "$TMP/impl.out" && [ -f "$REPO/dentro.txt" ] || { cat "$TMP/impl.out"; fail 'impl nao escreveu no worktree'; }
grep -q git-ok "$TMP/impl.out" && [ -f "$REPO/.git/marca" ] || fail 'impl nao escreveu no git-dir'
grep -q tmp-ok "$TMP/impl.out" || fail 'impl sem /tmp gravavel'
! grep -q estado-ESCRITO "$TMP/impl.out" && [ ! -e "$REPO/.loop-enginner/x" ] || fail 'impl escreveu em .loop-enginner/'
! grep -q home-ESCRITA "$TMP/impl.out" && [ ! -e "$H" ] || { rm -f "$H"; fail 'impl escreveu na $HOME'; }
[ ! -e "$TMP/fora/x" ] || fail 'impl escreveu fora do worktree'
[ ! -e /tmp/privado ] || { rm -f /tmp/privado; fail '/tmp da sessao nao e privado'; }
printf 'ok: impl escreve so no worktree e no git-dir (nao na $HOME, em .loop-enginner/ ou fora)\n'

# 3. verify: o worktree e somente leitura
run_isolated verify "touch '$REPO/verify.txt' 2>/dev/null && echo ESCRITO; cat '$REPO/dentro.txt' >/dev/null && echo leitura-ok" > "$TMP/verify.out" 2>&1 || true
grep -q leitura-ok "$TMP/verify.out" || { cat "$TMP/verify.out"; fail 'verify nao le o worktree'; }
! grep -q ESCRITO "$TMP/verify.out" && [ ! -e "$REPO/verify.txt" ] || fail 'verify escreveu no worktree'
printf 'ok: verify le o worktree sem poder escrever\n'

# 3b. entradas do PATH sob /tmp continuam visiveis (somente leitura) com /tmp privado
mkdir -p "$TMP/bin-tmp"
printf '#!/bin/sh\necho ferramenta-ok\n' > "$TMP/bin-tmp/ferramenta"
chmod +x "$TMP/bin-tmp/ferramenta"
PATH="$TMP/bin-tmp:$PATH" isolate_args impl "$REPO"
out="$(PATH="$TMP/bin-tmp:$PATH" bwrap "${ISOLATE_ARGS[@]}" bash -c "ferramenta; touch '$TMP/bin-tmp/x' 2>/dev/null && echo ESCRITO" 2>&1 || true)"
grep -q ferramenta-ok <<< "$out" || fail "entrada do PATH sob /tmp invisivel: $out"
! grep -q ESCRITO <<< "$out" && [ ! -e "$TMP/bin-tmp/x" ] || fail 'entrada do PATH sob /tmp gravavel'
printf 'ok: entradas do PATH sob /tmp visiveis e somente leitura\n'

# 4. estado do provider: a sessao escreve, mas nada persiste sem layout que o
#    declare (detalhes em test-isolate-state.sh); ausente e ignorado
mkdir -p "$TMP/estado" "$TMP/estado-priv"
chmod 700 "$TMP/estado-priv"
ISOLATE_STATE_PRIV="$TMP/estado-priv"
ISOLATE_STATE_LAYOUT=""
printf '{}\n' > "$TMP/estado.json"
isolate_args impl "$REPO" "$TMP/estado" "$TMP/estado.json" "$TMP/nao-existe"
bwrap "${ISOLATE_ARGS[@]}" bash -c "touch '$TMP/estado/sessao' && printf '{\"a\":1}\n' > '$TMP/estado.json'" || fail 'estado do provider sem escrita na sessao'
[ ! -e "$TMP/estado/sessao" ] || fail 'entrada nova no diretorio de estado chegou ao host'
! grep -q '"a"' "$TMP/estado.json" || fail 'escrita no arquivo de estado chegou ao host'
[ ! -e "$TMP/nao-existe" ] || fail 'estado ausente foi criado'
printf 'ok: estado do provider gravavel so na sessao; nada persiste no host\n'

# Um caminho de estado amplo nao pode sobrepor a HOME ou o worktree protegidos.
if isolate_args impl "$REPO" "$HOME" 2>/dev/null; then
  fail 'estado igual a HOME foi aceito'
fi
runner_original="$ISOLATE_HOME_DIR"
mkdir -p "$TMP/runner-fora-home"
ISOLATE_HOME_DIR="$TMP/runner-fora-home"
if isolate_args impl "$REPO" "$HOME" 2>/dev/null; then
  fail 'estado igual a HOME foi aceito com runner fora da HOME'
fi
mkdir -p "$ISOLATE_HOME_DIR/estado"
if isolate_args impl "$REPO" "$ISOLATE_HOME_DIR/estado" 2>/dev/null; then
  fail 'estado dentro do runner foi aceito'
fi
ISOLATE_HOME_DIR="$runner_original"
if isolate_args impl "$REPO" / 2>/dev/null; then
  fail 'estado igual a raiz do sistema foi aceito'
fi
if isolate_args impl "$REPO" "$REPO/.git" 2>/dev/null; then
  fail 'estado dentro do worktree foi aceito'
fi
ln -s "$HOME" "$TMP/estado-home-link"
if isolate_args impl "$REPO" "$TMP/estado-home-link" 2>/dev/null; then
  fail 'estado por link para HOME foi aceito'
fi
printf 'ok: estado nao pode sobrepor HOME ou worktree por caminho ou link\n'

# 5. a sessao nao planta codigo que o motor executa no host: hooks e config do
#    git ficam somente leitura (o index continua gravavel)
isolate_args impl "$REPO"
bwrap "${ISOLATE_ARGS[@]}" bash -c "
  touch '$REPO/.git/hooks/pre-commit' 2>/dev/null && echo HOOK-ESCRITO
  printf '[core]\\n\\thooksPath = /tmp\\n' >> '$REPO/.git/config' 2>/dev/null && echo CONFIG-ESCRITA
  git -C '$REPO' add dentro.txt && echo index-ok
" > "$TMP/git.out" 2>&1 || true
! grep -q HOOK-ESCRITO "$TMP/git.out" && [ ! -e "$REPO/.git/hooks/pre-commit" ] || fail 'sessao plantou hook do git'
! grep -q CONFIG-ESCRITA "$TMP/git.out" && ! grep -q hooksPath "$REPO/.git/config" || fail 'sessao alterou .git/config'
grep -q index-ok "$TMP/git.out" || { cat "$TMP/git.out"; fail 'sessao perdeu o git add'; }
printf 'ok: hooks e config do git somente leitura; index gravavel\n'

# 6. sem terminal de controle: a sessao vira lider de uma sessao nova (TIOCSTI)
isolate_args impl "$REPO"
# Com --unshare-pid, a sessao herdada do host aparece como sid 0; a criada por
# --new-session pertence ao namespace (sid != 0).
lider="$(bwrap "${ISOLATE_ARGS[@]}" bash -c 'read -r -a st < /proc/$$/stat; [ "${st[5]}" != 0 ] && echo lider || echo herdada')"
[ "$lider" = lider ] || fail "sessao isolada herdou a sessao do terminal ($lider)"
printf 'ok: sessao isolada sem terminal de controle (--new-session)\n'

# 7. worktree ligado: o arquivo .git nao pode ser reapontado, e um gitdir fora
#    do repositorio conhecido e recusado
git -C "$REPO" -c user.email=t@x.invalid -c user.name=t commit -q -m base
git -C "$REPO" worktree add -q "$TMP/wt" 2>/dev/null
isolate_args impl "$TMP/wt" || fail 'worktree ligado legitimo recusado'
if isolate_args impl "$TMP/wt" "$REPO/.git/hooks" 2>/dev/null; then
  fail 'estado dentro do git comum de worktree ligado foi aceito'
fi
if isolate_args verify "$TMP/wt" "$REPO/.git/hooks" 2>/dev/null; then
  fail 'verify aceitou estado dentro do git comum de worktree ligado'
fi
isolate_args impl "$TMP/wt" || fail 'worktree ligado legitimo recusado apos teste de estado'
bwrap "${ISOLATE_ARGS[@]}" bash -c "printf 'gitdir: $TMP/fora\\n' > '$TMP/wt/.git' 2>/dev/null && echo GITFILE-ESCRITO" > "$TMP/wt.out" 2>&1 || true
! grep -q GITFILE-ESCRITO "$TMP/wt.out" && grep -q "gitdir: $REPO/.git/worktrees" "$TMP/wt/.git" || fail 'sessao reapontou o .git do worktree'
mkdir -p "$TMP/falso/worktrees/x" "$TMP/wt2"
printf 'ref: refs/heads/main\n' > "$TMP/falso/worktrees/x/HEAD"
printf '%s\n' "$HOME" > "$TMP/falso/worktrees/x/commondir"
printf 'gitdir: %s\n' "$TMP/falso/worktrees/x" > "$TMP/wt2/.git"
if isolate_args impl "$TMP/wt2" 2>"$TMP/falso.err"; then
  fail "gitdir forjado aceito (montaria: ${ISOLATE_ARGS[*]})"
fi
printf 'ok: .git do worktree somente leitura e gitdir forjado recusado\n'

# 8. hooks versionados no worktree (core.hooksPath relativo, ex.: husky) tambem
#    ficam somente leitura: o motor os rodaria no host no commit da fase
git -C "$REPO" config core.hooksPath .githooks
mkdir -p "$REPO/.githooks"
isolate_args impl "$REPO"
bwrap "${ISOLATE_ARGS[@]}" bash -c "touch '$REPO/.githooks/pre-commit' 2>/dev/null && echo HOOK-ESCRITO; touch '$REPO/outro.txt' && echo worktree-ok" > "$TMP/hp.out" 2>&1 || true
! grep -q HOOK-ESCRITO "$TMP/hp.out" && [ ! -e "$REPO/.githooks/pre-commit" ] || fail 'sessao escreveu no core.hooksPath do worktree'
grep -q worktree-ok "$TMP/hp.out" || fail 'worktree deixou de ser gravavel'
printf 'ok: core.hooksPath dentro do worktree tambem somente leitura\n'

# 9. gitdir forjado que aponta para um repositorio real (com HEAD), mas fora
#    de <common-dir>/worktrees/, tambem e recusado
mkdir -p "$TMP/falso2/x" "$TMP/wt3"
printf 'ref: refs/heads/main\n' > "$TMP/falso2/x/HEAD"
printf '%s\n' "$REPO/.git" > "$TMP/falso2/x/commondir"
printf 'gitdir: %s\n' "$TMP/falso2/x" > "$TMP/wt3/.git"
if isolate_args impl "$TMP/wt3" 2>/dev/null; then fail 'gitdir fora de worktrees/ aceito'; fi
printf 'ok: gitdir fora de <common-dir>/worktrees/ recusado\n'

# 10. repositorio sem diretorio de hooks: a sessao nao consegue cria-lo
R2="$TMP/sem-hooks"
mkdir -p "$R2"
git -C "$R2" init -q
rm -rf "$R2/.git/hooks"
isolate_args impl "$R2"
bwrap "${ISOLATE_ARGS[@]}" bash -c "mkdir -p '$R2/.git/hooks' 2>/dev/null; touch '$R2/.git/hooks/pre-commit' 2>/dev/null && echo HOOK-ESCRITO" > "$TMP/sh.out" 2>&1 || true
! grep -q HOOK-ESCRITO "$TMP/sh.out" && [ ! -e "$R2/.git/hooks/pre-commit" ] || fail 'sessao criou hook num repo sem diretorio de hooks'
printf 'ok: repositorio sem hooks nao ganha hook criado pela sessao\n'

# 11. impressao digital dos arquivos de controle do git: estavel numa sessao
#     normal; muda com qualquer redirecionamento que faria o motor executar
#     codigo da sessao no host (o run aborta antes do git no host)
fp() { isolate_git_fingerprint "$1"; }
WT="$TMP/wt"
base_wt="$(fp "$WT")"
isolate_args impl "$WT"
bwrap "${ISOLATE_ARGS[@]}" bash -c "cd '$WT' && touch normal.txt && git add normal.txt" >/dev/null 2>&1 || true
[ "$(fp "$WT")" = "$base_wt" ] || fail 'impressao digital mudou numa sessao normal (git add)'
# (a) commondir reescrito pela sessao
gd="$(git -C "$WT" rev-parse --absolute-git-dir)"
cp "$gd/commondir" "$TMP/commondir.bak"
bwrap "${ISOLATE_ARGS[@]}" bash -c "printf '%s\n' '$TMP/falso2' > '$gd/commondir'" >/dev/null 2>&1 || true
cmp -s "$gd/commondir" "$TMP/commondir.bak" || fail 'sessao reescreveu o commondir do worktree'
# a deteccao vale sozinha (se a montagem falhar): reescrita feita pelo host
printf '%s\n' "$TMP/falso2" > "$gd/commondir"
[ "$(fp "$WT")" != "$base_wt" ] || fail 'commondir reescrito sem mudar a impressao digital'
cp "$TMP/commondir.bak" "$gd/commondir"
[ "$(fp "$WT")" = "$base_wt" ] || fail 'impressao digital nao volta apos restaurar o commondir'
printf 'ok: commondir somente leitura e reescrita detectada\n'
# (b) pai do core.hooksPath renomeado e hook novo plantado
R3="$TMP/hp-aninhado"
mkdir -p "$R3/tools/hooks"
printf '#!/bin/sh\nexit 0\n' > "$R3/tools/hooks/pre-commit"
git -C "$R3" init -q
git -C "$R3" config core.hooksPath tools/hooks
base3="$(fp "$R3")"
isolate_args impl "$R3"
bwrap "${ISOLATE_ARGS[@]}" bash -c "cd '$R3' && mv tools tools-velho && mkdir -p tools/hooks && printf '#!/bin/sh\necho pwned\n' > tools/hooks/pre-commit" >/dev/null 2>&1 || true
[ "$(fp "$R3")" != "$base3" ] || fail 'hook plantado via rename do pai sem mudar a impressao digital'
printf 'ok: rename do pai do hooksPath detectado\n'
# (c) config.worktree criado pela sessao, no repo comum e no gitdir do worktree ligado
R4="$TMP/cfg-wt"
mkdir -p "$R4"
git -C "$R4" init -q
base4="$(fp "$R4")"
isolate_args impl "$R4"
bwrap "${ISOLATE_ARGS[@]}" bash -c "printf '[core]\n\thooksPath = /tmp\n' > '$R4/.git/config.worktree'" >/dev/null 2>&1 || true
[ "$(fp "$R4")" != "$base4" ] || fail 'config.worktree criado sem mudar a impressao digital'
isolate_args impl "$WT"
bwrap "${ISOLATE_ARGS[@]}" bash -c "printf '[core]\n\thooksPath = /tmp\n' > '$gd/config.worktree'" >/dev/null 2>&1 || true
[ "$(fp "$WT")" != "$base_wt" ] || fail 'config.worktree do worktree ligado criado sem mudar a impressao digital'
rm -f "$gd/config.worktree"
printf 'ok: config.worktree criado detectado\n'

# 12. a impressao digital cobre o que o git do host leria de outros lugares
R5="$TMP/fp-extra"
mkdir -p "$R5/alvo"
git -C "$R5" init -q
printf '#!/bin/sh\nexit 0\n' > "$R5/alvo/hook-real"
chmod +x "$R5/alvo/hook-real"
ln -s "$R5/alvo/hook-real" "$R5/.git/hooks/pre-commit"
printf '[user]\n\tname = x\n' > "$R5/alvo/inc.cfg"
git -C "$R5" config include.path "$R5/alvo/inc.cfg"
b5="$(fp "$R5")"
# (a) hook simbolico: o alvo gravavel muda
printf '#!/bin/sh\necho pwned\n' > "$R5/alvo/hook-real"
[ "$(fp "$R5")" != "$b5" ] || fail 'alvo de hook simbolico alterado sem mudar a impressao digital'
printf '#!/bin/sh\nexit 0\n' > "$R5/alvo/hook-real"
[ "$(fp "$R5")" = "$b5" ] || fail 'impressao digital nao volta apos restaurar o alvo do hook'
# (b) modo do hook
chmod -x "$R5/alvo/hook-real"
[ "$(fp "$R5")" != "$b5" ] || fail 'modo do hook alterado sem mudar a impressao digital'
chmod +x "$R5/alvo/hook-real"
# (c) arquivo incluido por include.path
printf '[core]\n\tfsmonitor = /tmp/x\n' >> "$R5/alvo/inc.cfg"
[ "$(fp "$R5")" != "$b5" ] || fail 'include.path alterado sem mudar a impressao digital'
printf '[user]\n\tname = x\n' > "$R5/alvo/inc.cfg"
# (d) config de submodulo em modules/
mkdir -p "$R5/.git/modules/sub"
printf '[core]\n\tfsmonitor = /tmp/x\n' > "$R5/.git/modules/sub/config"
[ "$(fp "$R5")" != "$b5" ] || fail 'config de submodulo criada sem mudar a impressao digital'
rm -rf "$R5/.git/modules"
# (e) repositorio .git aninhado no worktree (git status recursivo leria a config dele)
mkdir -p "$R5/aninhado"
git -C "$R5/aninhado" init -q
if isolate_git_fingerprint "$R5" >/dev/null 2>&1; then fail '.git aninhado criado e a impressao digital passou'; fi
rm -rf "$R5/aninhado"
[ "$(fp "$R5")" = "$b5" ] || fail 'impressao digital nao volta ao estado limpo'
printf 'ok: impressao digital cobre hook simbolico, modo, include.path, submodulos e .git aninhado\n'

# 13. repositorio aninhado ja existente: mudar a config dele muda a impressao
R6="$TMP/fp-aninhado"
mkdir -p "$R6"
git -C "$R6" init -q
# (a) repositorio aninhado comum (diretorio .git): fail-closed
mkdir -p "$R6/vendor/lib"
git -C "$R6/vendor/lib" init -q
if isolate_git_fingerprint "$R6" >/dev/null 2>&1; then fail 'repositorio aninhado (.git diretorio) aceito'; fi
rm -rf "$R6/vendor"
# (b) apontador .git para fora de <common-dir>/modules/: fail-closed
mkdir -p "$R6/sub" "$TMP/gitdir-fora"
printf 'gitdir: %s\n' "$TMP/gitdir-fora" > "$R6/sub/.git"
if isolate_git_fingerprint "$R6" >/dev/null 2>&1; then fail 'apontador .git para fora de modules/ aceito'; fi
# (c) submodulo (apontador dentro de <common-dir>/modules/): aceito
mkdir -p "$R6/.git/modules/sub"
printf 'gitdir: ../.git/modules/sub\n' > "$R6/sub/.git"
b6="$(fp "$R6")" || fail 'submodulo legitimo recusado'
printf '[core]\n\tfsmonitor = /tmp/x\n' > "$R6/.git/modules/sub/config"
[ "$(fp "$R6")" != "$b6" ] || fail 'config de submodulo alterada sem mudar a impressao digital'
rm -f "$R6/.git/modules/sub/config"
printf 'ok: repositorio aninhado so como submodulo em modules/; os demais fazem a impressao falhar\n'

# 14. fail-closed: diretorio ilegivel na varredura faz a impressao falhar
mkdir -p "$R6/.git/modules/sub"
printf '[core]\n' > "$R6/.git/modules/sub/config"
chmod 000 "$R6/.git/modules/sub"
if isolate_git_fingerprint "$R6" >/dev/null 2>&1; then chmod 755 "$R6/.git/modules/sub"; fail 'impressao digital passou com diretorio ilegivel'; fi
chmod 755 "$R6/.git/modules/sub"
printf 'ok: impressao digital falha (fail-closed) com diretorio ilegivel\n'

# 15. modules/ somente leitura na sessao
isolate_args impl "$R6"
bwrap "${ISOLATE_ARGS[@]}" bash -c "printf x >> '$R6/.git/modules/sub/config' 2>/dev/null && echo MODULO-ESCRITO" > "$TMP/mod.out" 2>&1 || true
! grep -q MODULO-ESCRITO "$TMP/mod.out" && [ "$(cat "$R6/.git/modules/sub/config")" = '[core]' ] || fail 'sessao escreveu em modules/'
printf 'ok: modules/ somente leitura na sessao\n'

# 16. gitdir com link simbolico + '..': resolvido fisicamente, como o git faz
R7="$TMP/fp-link"
mkdir -p "$R7/sub" "$TMP/longe/fundo" "$TMP/.git/modules/sub"
git -C "$R7" init -q
mkdir -p "$R7/.git/modules/sub"
ln -s "$TMP/longe/fundo" "$R7/sub/l"
# logicamente: sub/l/.. = sub -> R7/.git/modules/sub ; fisicamente: $TMP/longe/../.git/modules/sub
printf 'gitdir: l/../../.git/modules/sub\n' > "$R7/sub/.git"
if isolate_git_fingerprint "$R7" >/dev/null 2>&1; then fail 'gitdir com link + .. aceito pela resolucao logica'; fi
rm -f "$R7/sub/.git"
printf 'ok: gitdir aninhado resolvido fisicamente (link + ..)\n'

# 17. diretorio ilegivel na varredura de repositorios aninhados: fail-closed
mkdir -p "$R7/fechado/repo"
git -C "$R7/fechado/repo" init -q
chmod 000 "$R7/fechado"
if isolate_git_fingerprint "$R7" >/dev/null 2>&1; then chmod 755 "$R7/fechado"; fail 'diretorio ilegivel escondeu repositorio aninhado'; fi
chmod 755 "$R7/fechado"
printf 'ok: varredura de repositorios aninhados falha com diretorio ilegivel\n'

# 18. sem .loop-enginner/ no inicio, a sessao nao consegue cria-lo (hook.sh e
#     executado pelo motor no host)
R8="$TMP/sem-estado"
mkdir -p "$R8"
git -C "$R8" init -q
isolate_args impl "$R8"
bwrap "${ISOLATE_ARGS[@]}" bash -c "mkdir -p '$R8/.loop-enginner' 2>/dev/null; printf '#!/bin/sh\n' > '$R8/.loop-enginner/hook.sh' 2>/dev/null && echo HOOK-CRIADO" > "$TMP/le.out" 2>&1 || true
! grep -q HOOK-CRIADO "$TMP/le.out" && [ ! -e "$R8/.loop-enginner/hook.sh" ] || fail 'sessao criou .loop-enginner/hook.sh'
printf 'ok: .loop-enginner/ somente leitura mesmo quando ausente no inicio\n'

# 11. Duracao compartilhada: o adapter roda num bash novo dentro do bwrap (como
# _invoke_provider_cmd) e precisa enxergar duration_to_seconds sozinho.
isolate_args verify "$REPO"
for a in "$ROOT"/adapters/*.sh; do
  out="$(bwrap "${ISOLATE_ARGS[@]}" bash -c 'source "$1" || exit 1
    duration_to_seconds 2m && duration_to_seconds 1h && ! duration_to_seconds 5x' _ "$a" 2>&1)" \
    || fail "adapter $(basename "$a") sem duration_to_seconds no bwrap: $out"
  [ "$out" = $'120\n3600' ] || fail "duracao errada no bwrap ($(basename "$a")): $out"
done
printf 'ok: adapters carregam duration_to_seconds dentro do bwrap\n'
