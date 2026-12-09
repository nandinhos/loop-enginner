#!/usr/bin/env bash
# Versões verificadas nos adapters e diagnóstico informativo da CLI.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
[ -f "$ROOT/lib/provider-version.sh" ] || fail 'leitor de versão do provider ausente'
# shellcheck source=/dev/null
. "$ROOT/lib/provider-version.sh"

TEST_HOME="$TMP/home"
export LC_ALL=C.UTF-8 CODEX_HOME="$TEST_HOME/.codex"
mkdir -p "$TEST_HOME" "$TMP/mock" "$TMP/tree"
cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/adapters" "$TMP/tree/"
export LOOP_ENGINNER_HOME="$TMP/tree"
export LOOP_ENGINNER_AGY_BIN=agy-mock LOOP_ENGINNER_OPENCODE_BIN=opencode-mock

check_parse() {
  local input="$1" expected="$2" actual
  actual="$(provider_version_parse "$input")" || fail "parser falhou para '$input'"
  [ "$actual" = "$expected" ] || fail "parser: esperado '$expected', obtido '$actual'"
}
check_parse 'codex-cli 0.172.0' 0.172.0
check_parse '1.5.25' 1.5.25
check_parse '2.1.337 (Claude Code)' 2.1.337
check_parse '1.18.33' 1.18.33
check_parse 'versão indisponível' ''
check_parse $'aviso\n1.18.33' ''
check_parse 'versões 1.2.3.4 e 9.8' 1.2.3.4
printf 'ok: parser extrai a primeira versão da primeira linha\n'

for entry in codex:0.172.0 agy:1.5.27 claude:2.1.340 opencode:1.18.33; do
  p="${entry%%:*}"
  # shellcheck source=/dev/null
  . "$ROOT/adapters/$p.sh"
  version="$("adapter_${p}_meta" layout_version)"
  [ "$version" = "${entry#*:}" ] || fail "layout_version inesperado em $p: $version"
  check_parse "$version" "$version"
done
layout="$(adapter_codex_meta state_layout)"
grep -Fxq "scratch"$'\t'"$CODEX_HOME/shell_snapshots" <<< "$layout" || fail 'shell_snapshots ausente do scratch'
printf 'ok: quatro versões verificadas e snapshots do Codex descartáveis\n'

sed -i "/layout_version)/s/1\.5\.27/1.5.24/" "$TMP/tree/adapters/agy.sh"
sed -i '/layout_version)/d' "$TMP/tree/adapters/claude.sh"
cat > "$TMP/mock/provider" <<'MOCK'
#!/usr/bin/env bash
case "$*" in
  'auth status'|'login status') exit 0 ;;
  --version)
    case "${0##*/}" in
      codex) printf 'codex-cli 0.172.0\n' ;;
      agy-mock) printf '1.5.25\n' ;;
      claude) printf '2.1.337 (Claude Code)\n' ;;
      opencode-mock)
        if [ "${MOCK_VERSION_MODE:-}" = lento ]; then
          : > "$HOME/mock-versao-lenta"
          trap '' TERM
          exec sleep 60
        fi
        printf 'versão indisponível\n' ;;
    esac ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$TMP/mock/provider"
for bin in codex agy-mock claude opencode-mock; do ln -s provider "$TMP/mock/$bin"; done
export PATH="$TMP/mock:/usr/bin:/bin"

run_doctor() {
  HOME="$TEST_HOME" timeout -k 1 19 bash "$TMP/tree/bin/loop-enginner" doctor > "$TMP/doctor.log" 2>&1 ||
    { cat "$TMP/doctor.log"; fail 'doctor falhou ou excedeu o limite'; }
}
check_doctor_line() {
  grep -Fxq "  $1" "$TMP/doctor.log" || { cat "$TMP/doctor.log"; fail "doctor sem a linha '$1'"; }
}
run_doctor
check_doctor_line 'ok      codex: versao 0.172.0, layout verificado nesta versao'
check_doctor_line '--      agy: versao 1.5.25, layout verificado em 1.5.24 (meça: tools/measure-layout.sh agy)'
check_doctor_line '--      claude: versao 2.1.337, layout sem versao verificada'
check_doctor_line '--      opencode: versao nao lida'

start=$SECONDS
MOCK_VERSION_MODE=lento run_doctor
[ -f "$TEST_HOME/mock-versao-lenta" ] || fail 'consulta lenta não foi executada'
(( SECONDS - start < 20 )) || fail 'doctor demorou 20 s ou mais'
check_doctor_line '--      opencode: versao nao lida'
printf 'ok: doctor informa versão, deriva, ausência de metadado e falhas de leitura\n'
