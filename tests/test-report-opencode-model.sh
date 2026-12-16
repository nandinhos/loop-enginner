#!/usr/bin/env bash
# O relatorio mostra o modelo que o OpenCode usou, lido do cabecalho
# "> <agente> · <modelo>" que a CLI imprime no log. Caminho real: run da CLI
# com mock no PATH (nunca chama engine real), sem modelo configurado.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
TMP="$(mktemp -d)"
trap '[ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin"
# Saida como a do opencode run 1.18.33: cabecalho entre duas linhas ESC[0m. O
# corpo repete a linha com outro nome (codigo ou log que o agente imprimiu).
cat > "$TMP/bin/opencode" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
modelo="$MOCK_IMPL"; agente=build
for a in "$@"; do [ "$a" != plan ] || { modelo="$MOCK_VERIFY"; agente=plan; }; done
[ "$agente" = plan ] || printf 'ok\n' > result.txt
[ -z "$modelo" ] || printf '\033[0m\n> %s · %s\n\033[0m\n' "$agente" "$modelo"
printf 'Lendo um log antigo:\n\033[0m\n> build · modelo-do-corpo\n\033[0m\nTASK 1: DONE\n'
MOCK
chmod +x "$TMP/bin/opencode"

roda() { # <repo> <modelo impl> <modelo verify>
  git_init_repo "$1"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$1/PHASES.md"
  git -C "$1" add PHASES.md
  git -C "$1" commit -qm base
  ( cd "$1"
    MOCK_IMPL="$2" MOCK_VERIFY="$3" PATH="$TMP/bin:/usr/bin:/bin" \
      bash "$ROOT/bin/loop-enginner" run --no-supervise --engine opencode \
        --max-cycles 1 --debug-rounds 0 --test-cmd 'test -s result.txt' PHASES.md > "$1.log" 2>&1
  ) || { cat "$1.log"; fail "run com o mock do opencode falhou: $1"; }
  md="$(bash "$ROOT/lib/report.sh" --target "$1" --md)"
  term="$(bash "$ROOT/lib/report.sh" --target "$1" --no-color)"
}

roda "$TMP/igual" minimax-m4 minimax-m4
assert_contains "$md" '| Modelos observados nos logs | `minimax-m4` |' 'report.md sem o modelo do cabecalho'
assert_contains "$term" 'Observado: minimax-m4 ' 'relatorio do terminal sem o modelo do cabecalho'
case "$md$term" in *modelo-do-corpo*) fail 'linha impressa no corpo virou modelo observado' ;; esac
printf 'ok: relatorio mostra o modelo do cabecalho do OpenCode, e so ele\n'

roda "$TMP/dois" step-5 gpt-6.1-terra
for m in step-5 gpt-6.1-terra; do
  grep -F '| Modelos observados nos logs |' <<< "$md" | grep -qF "$m" || fail "modelo $m ausente com impl e verify diferentes"
done
printf 'ok: impl e verify com modelos diferentes aparecem os dois\n'

roda "$TMP/sem" '' ''
assert_contains "$md" '| Modelos observados nos logs | `n/d` |' 'sem cabecalho, o modelo deveria continuar n/d'
printf 'ok: sem cabecalho, continua n/d\n'
