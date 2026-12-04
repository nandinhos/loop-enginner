#!/usr/bin/env bash
# O assistente do config le as respostas da entrada padrao, nunca do
# /dev/tty: quem redireciona a entrada (teste, script, gate 2, pipe) nao tem
# o terminal do operador tomado. Roda num pseudoterminal (script), como no
# terminal de quem chama a suite; sem terminal de controle a falha nao aparece.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

command -v script >/dev/null || fail 'script (util-linux) ausente: necessario para o pseudoterminal'

REPO="$TMP/repo"
git_init_repo "$REPO"
git -C "$REPO" commit -q --allow-empty -m base
ENG_BIN="$TMP/eng-bin"
mkdir -p "$ENG_BIN"
for b in codex claude agy opencode; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$0 $*" >> "%s/eng-chamadas"\n' "$TMP" > "$ENG_BIN/$b"
  chmod +x "$ENG_BIN/$b"
done

# 1. com terminal, mas entrada redirecionada de /dev/null: o assistente usa os
#    padroes e termina; antes ele esperava a resposta no terminal ate o timeout
rc=0
TTY_CMD="cd '$REPO' && PATH='$ENG_BIN':\$PATH timeout 20 bash '$CLI' run --menu </dev/null"
# a entrada do pseudoterminal fica aberta e muda (ninguem digita), como num
# terminal real: quem le do terminal espera ate o timeout de 20 s
timeout 60 script -qec "$TTY_CMD" "$TMP/tty.log" < <(sleep 25) >/dev/null 2>&1 || rc=$?
out="$(tr -d '\r' < "$TMP/tty.log")"
assert_contains "$out" "CONFIGURAÇÃO PRÉVIA DO LOOP ENGINNER" "menu nao abriu no pseudoterminal"
! grep -q 'COMMAND_EXIT_CODE="124"' <<< "$out" \
  || { printf '%s\n' "$out" >&2; fail "assistente tomou o terminal: com a entrada em /dev/null, esperou resposta no terminal ate o timeout (rc=$rc)"; }
[ -s "$TMP/eng-chamadas" ] || { printf '%s\n' "$out" >&2; fail "assistente nao seguiu ate o catalogo (rc=$rc)"; }
printf 'ok: assistente com entrada redirecionada nao toma o terminal\n'

# 2. a resposta vem da entrada padrao, mesmo com terminal: responder 'codex'
#    (o padrao e agy) por pipe grava o codex no config.env
rm -f "$TMP/eng-chamadas" "$REPO/.loop-enginner/config.env"
TTY_CMD="cd '$REPO' && printf 'codex\\n\\n\\n\\n\\n\\n' | PATH='$ENG_BIN':\$PATH timeout 20 bash '$CLI' config --target '$REPO'"
timeout 60 script -qec "$TTY_CMD" "$TMP/tty2.log" </dev/null >/dev/null 2>&1 || true
grep -qx 'LOOP_ENGINNER_ENGINE=codex' "$REPO/.loop-enginner/config.env" 2>/dev/null \
  || { tr -d '\r' < "$TMP/tty2.log" >&2; fail "resposta por pipe ignorada com terminal presente"; }
printf 'ok: assistente le a resposta da entrada padrao\n'

# 3. doctor: a CLI consultada sobre o login que mexe no terminal nao trava.
#    Sob timeout ela fica num grupo de processos em segundo plano; no
#    terminal, mexer nele a para (SIGTTOU). Se ela trata o SIGTERM mexendo no
#    terminal de novo, para outra vez, e o doctor esperava para sempre.
mkdir -p "$TMP/doc-bin"
cp "$ENG_BIN"/* "$TMP/doc-bin/"
# como uma CLI que restaura o terminal ao receber SIGTERM: o tratador mexe
# no terminal de novo e a para outra vez, e sem SIGKILL ela nunca termina
cat > "$TMP/doc-bin/claude" <<'MOCK'
#!/bin/sh
trap 'stty sane < /dev/tty 2>/dev/null; exit 1' TERM
stty -echo < /dev/tty 2>/dev/null
sleep 30
MOCK
chmod +x "$TMP/doc-bin/claude"
TTY_CMD="PATH='$TMP/doc-bin':/usr/bin:/bin timeout 30 bash '$CLI' doctor"
rc=0
timeout 60 script -qec "$TTY_CMD" "$TMP/tty3.log" </dev/null >/dev/null 2>&1 || rc=$?
# a CLI falsa parada (codigo antigo) nao pode sobrar
pkill -KILL -f "$TMP/doc-bin/claude" 2>/dev/null || true
out="$(tr -d '\r' < "$TMP/tty3.log")"
! grep -q 'COMMAND_EXIT_CODE="124"' <<< "$out" \
  || { printf '%s\n' "$out" >&2; fail "doctor travou na consulta de login de uma CLI que mexe no terminal (rc=$rc)"; }
assert_contains "$out" "doctor: verificacao local concluida" "doctor nao concluiu no pseudoterminal"
printf 'ok: doctor nao trava com CLI que mexe no terminal\n'
