#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
source "$ROOT/tests/lib.sh"
TOOL="$ROOT/tools/measure-layout.sh"
[ -x "$TOOL" ] || fail 'ferramenta de medição ausente'
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

D="$TMP/fixture"
mkdir -p "$D" "$TMP/bin"
printf '/h/.codex\n/h/.codex/shell_snapshots\n' > "$D/dirs"
printf '0.172.0\n' > "$D/versao"
printf '%s\n' '#!/bin/sh' 'echo pessoa007' > "$TMP/bin/id"
printf '%s\n' '#!/bin/sh' 'echo maquina123' > "$TMP/bin/hostname"
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH"

run_fixture() {
  printf 'status\t%s\ncommit\t%s\nalerta\t%s\ncredencial\t%s\n' \
    "${1:-finished}" "${2:-sim}" "${3:-nao}" "${4:-ok}" > "$D/run"
}

analyze() {
  local expected="$1" rc=0
  HOME="${2:-/h}" "$TOOL" codex --analisar "$D" > "$TMP/out" 2> "$TMP/err" || rc=$?
  [ "$rc" = "$expected" ] || { cat "$TMP/out" "$TMP/err"; fail "saída $rc, esperada $expected"; }
}

run_fixture
cat > "$D/tr.1" <<'TRACE'
openat(AT_FDCWD</h/w>, "/h/.codex/shell_snapshots/a.sh", O_WRONLY|O_CREAT|O_TRUNC|O_CLOEXEC, 0666) = -1 EROFS (Read-only file system)
unlinkat(3</h/.codex/shell_snapshots>, "b.sh", 0) = -1 EROFS (Read-only file system)
fchdir(3</h/.codex/shell_snapshots>) = 0
mkdir("novo", 0777)                     = -1 EROFS (Read-only file system)
unlink("/h/.codex/shell_snapshots/c.sh") = -1 EROFS (Read-only file system)
unlinkat(AT_FDCWD</h/w>, "/h/.codex/shell_snapshots/c.sh", 0) = -1 EROFS (Read-only file system)
mkdir("/h/.claude.json.lock", 0777)     = -1 EROFS (Read-only file system)
unlinkat(AT_FDCWD</h/w>, "/h/.npm/_cacache/tmp/38d4f87b-32b4-4fa2-93f1-771e987b0cf8", 0) = -1 EROFS (Read-only file system)
access("/h/.opencode", W_OK)            = -1 EROFS (Read-only file system)
openat(AT_FDCWD</h/w>, "/h/.local/bin/env", O_RDONLY|O_CLOEXEC) = -1 EACCES (Permission denied)
TRACE

cat > "$D/tr.2" <<'TRACE'
openat(AT_FDCWD</h/w>, "/etc/ld.so.cache", O_RDONLY|O_CLOEXEC) = 3</etc/ld.so.cache>
mkdir("/tmp", 0777)                     = -1 EEXIST (File exists)
chdir("/tmp")                           = 0
mkdir("cache-1000", 0777)               = -1 EEXIST (File exists)
chdir("cache-1000")                     = 0
mkdir("oh-my-zsh", 0777)                = -1 EROFS (Read-only file system)
TRACE
sed 's|"/tmp"|"/h"|g' "$D/tr.2" > "$D/tr.3"
analyze 3
cat > "$TMP/esperado" <<'TSV'
versao	0.172.0
layout_version	0.172.0
status	finished
commit	sim
alerta	nao
credencial	ok
dentro	~/.codex/shell_snapshots	a.sh	1
dentro	~/.codex/shell_snapshots	b.sh	1
dentro	~/.codex/shell_snapshots	c.sh	2
dentro	~/.codex/shell_snapshots	novo	1
fora	.claude.json.lock	1
fora	.npm	1
fora	cache-<n>	1
TSV
diff -u "$TMP/esperado" "$TMP/out" || fail 'classificação das chamadas reais'

# Cada arquivo começa com cwd desconhecido, inclusive após outro com decoração.
cat > "$D/tr.4" <<'TRACE'
mkdir("sembase", 0777) = -1 EROFS (Read-only file system)
TRACE
cat > "$D/tr.5" <<'TRACE'
chdir(".codex") = 0
mkdir("x", 0777) = -1 EROFS (Read-only file system)
TRACE
cat > "$D/tr.6" <<'TRACE'
faccessat(AT_FDCWD</h/.codex>, "ignorar", W_OK) = 0
chdir("/tmp") = -1 EACCES (Permission denied)
fchdir(9</tmp>) = -1 EBADF (Bad file descriptor)
mkdir("cwd-preservado", 0777) = -1 EROFS (Read-only file system)
TRACE
cat > "$D/tr.7" <<'TRACE'
mkdir("/h//w/.././.codex/x", 0777) = -1 EROFS (Read-only file system)
mkdir("/../../../h/.codex", 0777) = -1 EROFS (Read-only file system)
TRACE
cat > "$D/tr.8" <<'TRACE'
renameat2(AT_FDCWD</h/.codex>, "origem", 5</h/.codex>, "destino", 0) = -1 EACCES (Permission denied)
TRACE
cat > "$D/tr.9" <<'TRACE'
linkat(AT_FDCWD</h/.codex>, "ignorar", 5</h/.codex>, "link-duro", 0) = -1 EROFS (Read-only file system)
TRACE
cat > "$D/tr.10" <<'TRACE'
symlinkat("/h/.codex/ignorar", 5</h/.codex>, "link-simbolico") = -1 EROFS (Read-only file system)
TRACE
cat > "$D/tr.11" <<'TRACE'
chdir("/h/.codex") = 0
unlinkat(5, "sem-decoracao", 0) = -1 EROFS (Read-only file system)
openat2(5</h/.codex>, "arquivo", {flags=O_RDWR|O_CLOEXEC, resolve=0}, 24) = -1 EACCES (Permission denied)
open("/h/.codex/O_WRONLY", O_RDONLY) = -1 EACCES (Permission denied)
open("/h/.codex/ignorar) = -1 EACCES sucesso", O_WRONLY) = 3</h/.codex/sucesso>
creat("/h/.codex/criado", 0600) = -1 EACCES (Permission denied)
rmdir("/h/.codex/removido") = -1 EROFS (Read-only file system)
truncate("/h/.codex/truncado", 0) = -1 EACCES (Permission denied)
TRACE
cat > "$D/tr.12" <<'TRACE'
mkdir("/h/.codex/z-pessoa007-maquina123", 0700) = -1 EROFS (Read-only file system)
mkdir("/h/.codex/Z-38d4f87b-32b4-4fa2-93f1-771e987b0cf8", 0700) = -1 EROFS (Read-only file system)
mkdir("/h/.codex/A-abcDEF012345", 0700) = -1 EROFS (Read-only file system)
mkdir("/h/.codex/n-123", 0700) = -1 EROFS (Read-only file system)
TRACE
# Chaves iguais depois da máscara viram uma linha, e a contagem não é mascarada.
cat > "$D/tr.14" <<'TRACE'
mkdir("/h/.codex/tmp.1234", 0700) = -1 EROFS (Read-only file system)
mkdir("/h/.codex/tmp.5678", 0700) = -1 EROFS (Read-only file system)
TRACE
for _ in $(seq 150); do
  printf '%s\n' 'mkdir("/h/.codex/repetido", 0700) = -1 EROFS (Read-only file system)'
done >> "$D/tr.14"
analyze 3
assert grep -Fxq $'dentro\t~/.codex\ttmp.<n>\t2' "$TMP/out"
assert grep -Fxq $'dentro\t~/.codex\trepetido\t150' "$TMP/out"
[ -z "$(awk -F '\t' -v OFS='\t' 'NF > 2 { NF--; print }' "$TMP/out" | LC_ALL=C sort | uniq -d)" ] ||
  fail 'chave repetida depois da máscara'
for entry in . x cwd-preservado origem destino link-duro link-simbolico arquivo criado removido truncado A-\<id\> Z-\<id\> n-\<n\>; do
  assert grep -Fxq $'dentro\t~/.codex\t'"$entry"$'\t1' "$TMP/out"
done
for entry in sembase x; do
  assert grep -Fxq $'indeterminado\tmkdir\t'"$entry"$'\t1' "$TMP/out"
done
assert grep -Fxq $'indeterminado\tunlinkat\tsem-decoracao\t1' "$TMP/out"
assert_not grep -Eq 'ignorar|pessoa(007|<n>)|maquina(123|<n>)|O_WRONLY' "$TMP/out"
assert grep -Fxq $'dentro\t~/.codex\tz-<usuario>-<maquina>\t1' "$TMP/out"
for type in dentro indeterminado fora; do
  awk -F '\t' -v type="$type" '$1 == type' "$TMP/out" | LC_ALL=C sort -c
done

printf '%s\n' 'mkdir("x", 0700 <unfinished ...>' > "$D/tr.13"
analyze 2
assert grep -Fq -- '-ff' "$TMP/err"
printf '%s\n' '<... mkdir resumed>) = -1 EROFS (Read-only file system)' > "$D/tr.13"
analyze 2
rm -- "$D/tr.13"
# Com -ff, a thread encerrada no meio de uma chamada fecha o próprio arquivo
# com uma linha sem resultado. Isso não parte o trace nem conta como recusa.
printf '%s\n' 'newfstatat(AT_FDCWD</h/w>, "/h/.codex/x",  <unfinished ...>) = ?' > "$D/tr.13"
printf '%s\n' 'mkdir("/h/.codex/morto", 0700 <unfinished ...>) = ?' > "$D/tr.15"
analyze 3
assert_not grep -Fq morto "$TMP/out"
rm -- "$D/tr.13" "$D/tr.15"
analyze 2 /á
printf '/h/á\n' >> "$D/dirs"
analyze 2
printf '/h/.codex\n' > "$D/dirs"

run_fixture failed
analyze 4
assert grep -Fq status "$TMP/err"
assert grep -q '^dentro' "$TMP/out"
rm -- "$D"/tr.*
: > "$D/tr.1"
run_fixture failed
analyze 4
assert grep -Fq status "$TMP/err"
run_fixture finished nao
analyze 4
assert grep -Fq commit "$TMP/err"
run_fixture finished sim sim
analyze 4
assert grep -Fq alerta "$TMP/err"
run_fixture finished sim nao 'modo mudou'
analyze 4
assert grep -Fq credencial "$TMP/err"
run_fixture
analyze 0
assert_not grep -Fq 'atualize layout_version' "$TMP/out"
printf '0.173.0\n' > "$D/versao"
analyze 0
assert grep -Fxq $'versao\t0.173.0' "$TMP/out"
assert grep -Fxq 'atualize layout_version de 0.172.0 para 0.173.0 em adapters/codex.sh' "$TMP/out"
# Versão fora do formato numérico é recusada, nunca impressa sem máscara.
printf 'pessoa007-1.2.3\n' > "$D/versao"
analyze 2
assert grep -Fq versao "$TMP/err"
assert_not grep -Fq pessoa007 "$TMP/out" "$TMP/err"
: > "$D/versao"
analyze 0
assert grep -Fxq $'versao\tausente' "$TMP/out"
assert_not grep -Fq "atualize layout_version" "$TMP/out"
rm -- "$D/run"
analyze 2
assert grep -Fq run "$TMP/err"

mkdir "$TMP/sem-strace"
for cmd in bash awk dirname id hostname sort; do
  ln -s "$(command -v "$cmd")" "$TMP/sem-strace/$cmd"
done
rc=0
PATH="$TMP/sem-strace" HOME=/h "$TOOL" codex > "$TMP/out" 2> "$TMP/err" || rc=$?
[ "$rc" = 2 ] || fail "sem strace: saída $rc"
assert grep -Fq strace "$TMP/err"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$TMP/sem-strace/strace"
chmod +x "$TMP/sem-strace/strace"
rc=0
PATH="$TMP/sem-strace" HOME=/h "$TOOL" inexistente > "$TMP/out" 2> "$TMP/err" || rc=$?
[ "$rc" = 2 ] || fail "provider desconhecido: saída $rc"
assert grep -Fq provider "$TMP/err"
printf 'ok: análise de layout e recusas do modo real\n'

# shellcheck source=lib/isolate.sh
source "$ROOT/lib/isolate.sh"
if ! command -v strace >/dev/null || ! strace -ff -y --seccomp-bpf -qq -e trace=%file,fchdir \
    -e signal=none -o "$TMP/sonda" true </dev/null 2>/dev/null; then
  printf 'PULADO: strace indisponível ou incapaz de rastrear true\n'
  exit 0
fi
if ! why="$(isolate_check 2>&1)"; then
  printf 'PULADO: isolamento indisponível (%s)\n' "$why"
  exit 0
fi
_isolation_lock "$BASHPID" compartilhada

# Três dígitos no TMPDIR: o caminho do DIR sai só com a máscara literal.
export HOME="$TMP/home" CODEX_HOME="$TMP/home/.codex" TMPDIR="$TMP/runtime-123"
mkdir -p "$CODEX_HOME" "$TMPDIR"
printf 'credencial-fixture-privada\n' > "$CODEX_HOME/auth.json"
chmod 600 "$CODEX_HOME/auth.json"
mkdir "$CODEX_HOME/congelado"
touch "$CODEX_HOME/congelado/entrada"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == --version ]]; then
  printf 'codex 9.8.7\n'
  exit 0
fi
cat >/dev/null
if [[ " $* " == *' --sandbox read-only '* ]]; then
  printf 'TASK 1: DONE\n'
  exit 0
fi
if [[ "${MEDICAO_APAGA:-0}" == 1 ]]; then
  [ -f "$CODEX_HOME/congelado/entrada" ]
  if rm -- "$CODEX_HOME/congelado/entrada" 2>/dev/null; then exit 1; fi
fi
printf 'ola\n' > ola.txt
printf 'TASK 1: DONE\n'
MOCK
chmod +x "$TMP/bin/codex"

for apaga in 1 0; do
  rc=0
  antes="$(find "$TMPDIR" -maxdepth 1 -name 'medicao-layout.*' | LC_ALL=C sort)"
  MEDICAO_APAGA="$apaga" "$TOOL" codex > "$TMP/out" 2> "$TMP/err" || rc=$?
  novo="$(find "$TMPDIR" -maxdepth 1 -name 'medicao-layout.*' | LC_ALL=C sort |
    comm -13 <(printf '%s\n' "$antes") -)"
  [ -n "$novo" ] && [ "$novo" = "${novo%%$'\n'*}" ] || fail "medição sem DIR novo único: $novo"
  case "$apaga:$rc" in
    1:3) assert grep -Eq '^dentro[[:space:]]+~/\.codex[[:space:]]+congelado[[:space:]]+1$' "$TMP/out" ;;
    0:0) assert_not grep -Eq '^(dentro|indeterminado)[[:space:]]' "$TMP/out" ;;
    *) cat "$TMP/out" "$TMP/err"; fail "medição com mock (apaga=$apaga): saída $rc" ;;
  esac
  assert grep -Fxq $'versao\t9.8.7' "$TMP/out"
  assert grep -Fxq $'credencial\tok' "$TMP/out"
  assert grep -Fxq $'diretorio\t'"$novo" "$TMP/out"
  # Os logs e o estado da sessão ficam no DIR para diagnóstico.
  assert test -f "$novo/repo/.loop-enginner/state/run.tsv"
  assert grep -rFq 'TASK 1: DONE' "$novo/repo/.loop-enginner/logs"
  # A task diz o estado que o verificador somente leitura confere.
  assert grep -Eq '^- \[ \] O arquivo `ola\.txt` existe' "$novo/repo/PHASES.md"
  assert test -f "$CODEX_HOME/congelado/entrada"
  [ -z "$(find "$TMPDIR" -name 'loop-enginner-estado.*' -print -quit)" ] ||
    fail 'sobrou raiz privada do isolamento'
  assert_not grep -rFq 'credencial-fixture-privada' "$TMPDIR"
  assert test -z "$(find "$TMPDIR" -name auth.json -print -quit)"
done
printf 'ok: medição com strace e isolamento, usando apenas mock\n'
