#!/usr/bin/env bash
# Testes de parsing fail-closed de opcoes e ajuda na CLI (loop-enginner config/run).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert() { "$@" >/dev/null 2>&1 || fail "assert falhou: $*"; }
assert_not() { ! "$@" >/dev/null 2>&1 || fail "assert_not falhou: $*"; }

mkdir -p "$REPO"
git -C "$REPO" init -q
git -C "$REPO" config user.email "test@example.invalid"
git -C "$REPO" config user.name "Loop Test"
printf 'base\n' > "$REPO/base.txt"
git -C "$REPO" add base.txt
git -C "$REPO" commit -qm "base"

# 1. config --help e -h: exit 0, exibe uso e exemplos, sem criar arquivos no repo
out_help=""
if ! out_help="$(cd "$REPO" && bash "$CLI" config --help 2>&1)"; then
  fail "config --help retornou exit code diferente de zero: $out_help"
fi
assert grep -q "Uso:" <<< "$out_help"
assert grep -q "Exemplo:" <<< "$out_help"
assert grep -q -- "--engine" <<< "$out_help"

out_h=""
if ! out_h="$(cd "$REPO" && bash "$CLI" config -h 2>&1)"; then
  fail "config -h retornou exit code diferente de zero: $out_h"
fi
assert grep -q "Uso:" <<< "$out_h"

# Nenhum arquivo ou diretorio .loop-enginner deve ter sido criado
assert_not test -e "$REPO/.loop-enginner"
assert test -z "$(git -C "$REPO" status --porcelain)"
printf 'ok: config --help e -h retornam 0 e nao criam arquivos no repositorio\n'

# 2. config --opcao-inexistente: exit != 0, cita a opcao e sugere loop-enginner config --help
err_unknown=""
set +e
err_unknown="$(cd "$REPO" && bash "$CLI" config --opcao-inexistente 2>&1)"
rc_unknown="$?"
set -e
[ "$rc_unknown" -ne 0 ] || fail "config --opcao-inexistente deveria ter falhado com exit != 0"
assert grep -q "opcao desconhecida: --opcao-inexistente" <<< "$err_unknown"
assert grep -q "loop-enginner config --help" <<< "$err_unknown"

set +e
err_short="$(cd "$REPO" && bash "$CLI" config -z 2>&1)"
rc_short="$?"
set -e
[ "$rc_short" -ne 0 ] || fail "config -z deveria ter falhado com exit != 0"
assert grep -q "opcao desconhecida: -z" <<< "$err_short"
assert grep -q "loop-enginner config --help" <<< "$err_short"
printf 'ok: config rejeita opcao desconhecida com die citando opcao e sugerindo help\n'

# 3. config com opcoes que exigem valor: falha com die "<opcao> exige um valor"
for opt in --engine --model --effort --fallback-chain --test-cmd --target; do
  set +e
  err_val="$(cd "$REPO" && bash "$CLI" config "$opt" 2>&1)"
  rc_val="$?"
  set -e
  [ "$rc_val" -ne 0 ] || fail "config $opt sem valor deveria ter falhado"
  assert grep -q -- "$opt exige um valor" <<< "$err_val"
  assert_not grep -q "unbound variable" <<< "$err_val"

  # Quando o proximo argumento comeca com --
  set +e
  err_next="$(cd "$REPO" && bash "$CLI" config "$opt" --outra-flag 2>&1)"
  rc_next="$?"
  set -e
  [ "$rc_next" -ne 0 ] || fail "config $opt seguido de --outra-flag deveria ter falhado"
  assert grep -q -- "$opt exige um valor" <<< "$err_next"
  assert_not grep -q "unbound variable" <<< "$err_next"
done
printf 'ok: config exige valor para opcoes obrigatorias sem quebrar com unbound variable\n'

# 4. run --target sem valor: exit != 0, mensagem "exige um valor", sem unbound variable
set +e
err_run_target="$(cd "$REPO" && bash "$CLI" run --target 2>&1)"
rc_run_target="$?"
set -e
[ "$rc_run_target" -ne 0 ] || fail "run --target sem valor deveria ter falhado"
assert grep -q -- "--target exige um valor" <<< "$err_run_target"
assert_not grep -q "unbound variable" <<< "$err_run_target"

# Quando o proximo argumento comeca com --
set +e
err_run_next="$(cd "$REPO" && bash "$CLI" run --target --no-supervise 2>&1)"
rc_run_next="$?"
set -e
[ "$rc_run_next" -ne 0 ] || fail "run --target seguido de --no-supervise deveria ter falhado"
assert grep -q -- "--target exige um valor" <<< "$err_run_next"
assert_not grep -q "unbound variable" <<< "$err_run_next"
printf 'ok: run --target exige valor e nao quebra com unbound variable\n'

set +e
err_run_eq="$(cd "$REPO" && bash "$CLI" run --target= 2>&1)"
rc_run_eq="$?"
set -e
[ "$rc_run_eq" -ne 0 ] || fail "run --target= vazio deveria ter falhado"
assert grep -q -- "--target exige um valor" <<< "$err_run_eq"
printf 'ok: run --target= vazio exige valor\n'

# Instalacao incompleta: cada comando que delega a um script da lib recusa
# com a mesma mensagem quando o script falta.
HOME_COPY="$TMP/home-copia"
mkdir -p "$HOME_COPY"
cp -r "$ROOT/bin" "$ROOT/lib" "$ROOT/adapters" "$ROOT/templates" "$ROOT/VERSION" "$HOME_COPY/"
for par in run:loop.sh supervise:supervisor.sh report:report.sh watch:loop-watch.sh; do
  cmd="${par%%:*}" script="${par#*:}"
  mv "$HOME_COPY/lib/$script" "$HOME_COPY/lib/$script.fora"
  set +e
  err_lib="$(cd "$REPO" && LOOP_ENGINNER_HOME="$HOME_COPY" bash "$CLI" "$cmd" 2>&1)"
  rc_lib="$?"
  set -e
  mv "$HOME_COPY/lib/$script.fora" "$HOME_COPY/lib/$script"
  [ "$rc_lib" -ne 0 ] || fail "$cmd sem lib/$script deveria ter falhado"
  assert grep -qF "lib/$script nao encontrado em $HOME_COPY (clone incompleto?)" <<< "$err_lib"
done
printf 'ok: run, supervise, report e watch recusam instalacao sem o script da lib\n'

# doctor: uma linha por script da lib e por adapter, ok ou FALTA, na ordem.
mv "$HOME_COPY/lib/fallback.sh" "$HOME_COPY/lib/fallback.sh.fora"
chmod -x "$HOME_COPY/lib/report.sh"
set +e
doc_out="$(LOOP_ENGINNER_HOME="$HOME_COPY" bash "$CLI" doctor 2>&1)"
rc_doc="$?"
set -e
mv "$HOME_COPY/lib/fallback.sh.fora" "$HOME_COPY/lib/fallback.sh"
chmod +x "$HOME_COPY/lib/report.sh"
[ "$rc_doc" -ne 0 ] || fail "doctor sem lib/fallback.sh deveria ter falhado"
esperado_doc='  ok      bash
  ok      git
  ok      lib/loop.sh executavel
  FALTA   lib/fallback.sh presente
  ok      lib/recovery.sh presente
  ok      lib/supervisor.sh executavel
  FALTA   lib/report.sh executavel
  ok      lib/loop-watch.sh executavel
  ok      adapters/codex.sh presente
  ok      adapters/claude.sh presente
  ok      adapters/agy.sh presente
  ok      adapters/opencode.sh presente'
obtido_doc="$(sed -n '2,13p' <<< "$doc_out")"
[ "$obtido_doc" = "$esperado_doc" ] || fail "doctor mudou as linhas da lib/adapters:
$obtido_doc"
printf 'ok: doctor lista lib e adapters com ok/FALTA na ordem\n'

# Script da lib presente mas sem permissao de execucao tambem e recusado.
chmod -x "$HOME_COPY/lib/report.sh"
set +e
err_x="$(cd "$REPO" && LOOP_ENGINNER_HOME="$HOME_COPY" bash "$CLI" report 2>&1)"
rc_x="$?"
set -e
chmod +x "$HOME_COPY/lib/report.sh"
[ "$rc_x" -ne 0 ] || fail "report com lib/report.sh sem +x deveria ter falhado"
assert grep -qF "lib/report.sh nao encontrado em $HOME_COPY (clone incompleto?)" <<< "$err_x"
printf 'ok: script da lib sem permissao de execucao e recusado\n'

# Mocks das engines: os testes abaixo nunca alcancam binario real, e o
# resultado nao depende de haver engine instalada na maquina.
ENG_BIN="$TMP/eng-bin"
mkdir -p "$ENG_BIN"
for b in codex claude agy opencode; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$0 $*" >> "%s/eng-chamadas"\n' "$TMP" > "$ENG_BIN/$b"
  chmod +x "$ENG_BIN/$b"
done

# resume --target vale de fora do repositorio: o run roda no alvo (aqui para
# por falta de plano), nao no diretorio atual.
mkdir -p "$TMP/fora"
set +e
err_resume="$(cd "$TMP/fora" && PATH="$ENG_BIN:$PATH" bash "$CLI" resume --target "$REPO" </dev/null 2>&1)"
set -e
assert_not grep -q "nao esta dentro de um repositorio Git" <<< "$err_resume"
assert grep -q "Nenhum documento de fases encontrado" <<< "$err_resume"
printf 'ok: resume --target roda no repositorio alvo\n'

# run --menu abre o menu do config antes do run (sem terminal, so o cabecalho).
# O menu detecta engines e lista o catalogo pelos mocks.
set +e
out_menu="$(cd "$REPO" && PATH="$ENG_BIN:$PATH" timeout 20 bash "$CLI" run --menu </dev/null 2>&1)"
set -e
assert grep -q "CONFIGURAÇÃO PRÉVIA DO LOOP ENGINNER" <<< "$out_menu"
[ -s "$TMP/eng-chamadas" ] || fail "run --menu nao consultou o catalogo pelo mock"
printf 'ok: run --menu abre o config interativo\n'
