#!/usr/bin/env bash
# Recuperacao integral, checkpoints e exclusao mutua em repositorios descartaveis.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# a recovery usa a fail() de quem chama quando ela existe; aqui ela nao existe
unset -f fail
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
test_fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
init_repo() {
  git_init_repo "$1"
  printf 'original\n' > "$1/base.txt"
  printf 'remover\n' > "$1/delete.txt"
  printf 'renomear\n' > "$1/rename.txt"
  printf '\000\001original\377' > "$1/binary.dat"
  git -C "$1" add .
  git -C "$1" commit -qm base
  printf '/.loop-enginner/\n' >> "$1/.git/info/exclude"
}
init_repo "$TMP/backup"
(
  cd "$TMP/backup"
  source "$ROOT/lib/recovery.sh"
  recovery_init_dirs
  before="$RECOVERY_DIR/before.list"
  recovery_snapshot_untracked "$before"
  seq 1 150 > long.txt
  printf 'fim integral\n' >> long.txt
  _recovery_archive_dirty 1 "$(git rev-parse HEAD)" "$before" "$RECOVERY_DIR/probe.patch"
  if [ -n "${SESSION_META[backup_dir]:-}" ]; then
    tar -xOf "${SESSION_META[backup_dir]}/untracked.tar" long.txt | tail -n 1 | grep -qxF 'fim integral'
  else
    grep -qxF 'fim integral' "$RECOVERY_DIR/probe.patch" || test_fail 'backup truncou untracked longo'
  fi
)
printf 'ok: arquivamento preserva untracked integral\n'

init_repo "$TMP/restore"
(
  cd "$TMP/restore"
  source "$ROOT/lib/recovery.sh"
  recovery_init_dirs
  before="$RECOVERY_DIR/before.list"
  recovery_snapshot_untracked "$before"
  printf 'staged\n' > base.txt
  git add base.txt
  printf 'unstaged\n' >> base.txt
  git rm -q delete.txt
  git mv rename.txt renamed.txt
  printf 'apos rename\n' >> renamed.txt
  printf '\000\001modificado\377' > binary.dat
  chmod +x base.txt
  name=$'nome\ncom quebra'
  printf 'nome especial\n' > "$name"
  printf 'opcao literal\n' > --literal
  ln -s base.txt link.txt
  expected_index="$(git write-tree)"
  expected_state="$(recovery_fingerprint)"
  SESSION_META=([schema_version]=2 [state]=failed [phase_num]=1
    [base_head]="$(git rev-parse HEAD)" [base_branch]="$(git symbolic-ref HEAD)"
    [untracked_before_file]="$before" [untracked_format]=nul)
  recovery_checkpoint
  recovery_prepare_resume
  [ -z "$(git status --porcelain)" ] || test_fail 'resume nao limpou a tentativa'
  backup="${SESSION_META[backup_dir]}"
  (cd "$backup" && sha256sum -c checksums.sha256 >/dev/null)
  git apply --index "$backup/index.patch"
  git apply "$backup/worktree.patch"
  tar -xf "$backup/untracked.tar"
  [ "$(git write-tree)" = "$expected_index" ] || test_fail 'index nao restaurado'
  [ "$(recovery_fingerprint)" = "$expected_state" ] || test_fail 'worktree nao restaurada'
  [ -L link.txt ] || test_fail 'symlink nao preservado'
  grep -qxF 'nome especial' "$name" || test_fail 'nome especial nao preservado'
)
printf 'ok: restaura index, worktree, binarios, modos, links e nomes especiais\n'

init_repo "$TMP/manual"
(
  cd "$TMP/manual"
  source "$ROOT/lib/recovery.sh"
  recovery_init_dirs
  before="$RECOVERY_DIR/before.list"
  recovery_snapshot_untracked "$before"
  printf 'tentativa\n' > partial.txt
  SESSION_META=([schema_version]=2 [state]=failed [phase_num]=1
    [base_head]="$(git rev-parse HEAD)" [base_branch]="$(git symbolic-ref HEAD)"
    [untracked_before_file]="$before" [untracked_format]=nul)
  recovery_checkpoint
  printf 'manual posterior\n' >> base.txt
  if recovery_prepare_resume; then test_fail 'edicao posterior aceita'; fi
  grep -qxF 'manual posterior' base.txt || test_fail 'edicao posterior removida'
  unset 'SESSION_META[checkpoint]'
  recovery_session_write
  if recovery_prepare_resume; then test_fail 'sessao sem checkpoint aceita'; fi
  [ -f partial.txt ] || test_fail 'arquivo removido sem checkpoint'
)
printf 'ok: recusa alteracao posterior e sessao sem checkpoint\n'

init_repo "$TMP/archive-fail"
(
  cd "$TMP/archive-fail"
  source "$ROOT/lib/recovery.sh"
  recovery_init_dirs
  before="$RECOVERY_DIR/before.list"
  recovery_snapshot_untracked "$before"
  printf 'tentativa\n' > partial.txt
  SESSION_META=([schema_version]=2 [state]=failed [phase_num]=1
    [base_head]="$(git rev-parse HEAD)" [base_branch]="$(git symbolic-ref HEAD)"
    [untracked_before_file]="$before" [untracked_format]=nul)
  recovery_checkpoint
  tar() { return 9; }
  if recovery_prepare_resume >/dev/null 2>&1; then test_fail 'falha de backup aceita'; fi
  [ -f partial.txt ] || test_fail 'arquivo removido apos falha de backup'
)
printf 'ok: falha de arquivamento impede limpeza\n'

init_repo "$TMP/lock"
cat > "$TMP/contender.sh" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail
cd "$REPO"
source "$ROOT/lib/recovery.sh"
: > "$BARRIER/ready-$BASHPID"
while [ ! -f "$BARRIER/go" ]; do sleep 0.01; done
if recovery_lock_acquire 2>/dev/null; then
  printf 'dono\n' >> "$BARRIER/accepted"
  sleep 1
  recovery_lock_release
fi
SCRIPT
mkdir -p "$TMP/barrier"
pids=()
for n in 1 2 3 4 5 6 7 8; do
  REPO="$TMP/lock" BARRIER="$TMP/barrier" ROOT="$ROOT" bash "$TMP/contender.sh" &
  pids+=("$!")
done
for n in $(seq 1 200); do
  count="$(find "$TMP/barrier" -name 'ready-*' | wc -l)"
  [ "$count" -lt 8 ] || break
  sleep 0.01
done
[ "$count" -eq 8 ] || test_fail 'contendores nao chegaram a barreira'
: > "$TMP/barrier/go"
for pid in "${pids[@]}"; do wait "$pid"; done
[ "$(wc -l < "$TMP/barrier/accepted")" -eq 1 ] || test_fail 'mais de um dono adquiriu lock'
printf 'ok: oito aquisicoes simultaneas produzem um unico dono\n'

(
  cd "$TMP/lock"
  source "$ROOT/lib/recovery.sh"
  recovery_lock_acquire
  ROOT="$ROOT" bash -c 'source "$ROOT/lib/recovery.sh"; recovery_lock_acquire; recovery_lock_release'
  if (unset LOOP_ENGINNER_LOCK_FD LOOP_ENGINNER_LOCK_OWNER; source "$ROOT/lib/recovery.sh"; recovery_lock_acquire) >/dev/null 2>&1; then
    test_fail 'participante liberou lock do dono'
  fi
  recovery_lock_release
)
printf 'ok: participante fecha copia sem liberar lock do controlador\n'

(
  cd "$TMP/lock"
  source "$ROOT/lib/recovery.sh"
  recovery_lock_acquire
  (recovery_close_lock_fd; sleep 2) &
  external_pid=$!
  recovery_lock_release
  ROOT="$ROOT" bash -c 'source "$ROOT/lib/recovery.sh"; recovery_lock_acquire; recovery_lock_release'
  kill "$external_pid" 2>/dev/null || true
  wait "$external_pid" 2>/dev/null || true
)
printf 'ok: fronteira externa nao prolonga o lock apos saida do dono\n'

init_repo "$TMP/supervisor"
printf '## Phase 1: Entrega\n- [ ] Criar feature\n' > "$TMP/supervisor/PHASES.md"
git -C "$TMP/supervisor" add PHASES.md
git -C "$TMP/supervisor" commit -qm plano
mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat >/dev/null
: > "$READY"
while [ ! -f "$RELEASE" ]; do sleep 0.02; done
printf 'feature\n' > feature.txt
MOCK
chmod +x "$TMP/bin/codex"
(
  cd "$TMP/supervisor"
  READY="$TMP/ready" RELEASE="$TMP/release" PATH="$TMP/bin:$PATH" \
    LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=0 \
    bash "$ROOT/lib/supervisor.sh" --engine codex --no-verify --test-cmd true PHASES.md > "$TMP/first.log" 2>&1
) &
supervisor_pid=$!
for n in $(seq 1 300); do [ ! -f "$TMP/ready" ] || break; sleep 0.02; done
if [ ! -f "$TMP/ready" ]; then cat "$TMP/first.log"; test_fail 'supervisor nao iniciou'; fi
before_state="$(sha256sum < "$TMP/supervisor/.loop-enginner/state/recovery.tsv")"
if (cd "$TMP/supervisor"; bash "$ROOT/lib/supervisor.sh" --engine codex --no-verify --test-cmd true PHASES.md) > "$TMP/second.log" 2>&1; then
  : > "$TMP/release"
  wait "$supervisor_pid" || true
  test_fail 'segundo supervisor aceito'
fi
[ "$(sha256sum < "$TMP/supervisor/.loop-enginner/state/recovery.tsv")" = "$before_state" ] || test_fail 'supervisor recusado alterou estado ativo'
: > "$TMP/release"
wait "$supervisor_pid" || { cat "$TMP/first.log"; test_fail 'primeiro supervisor falhou'; }
printf 'ok: supervisor recusado preserva estado da execucao ativa\n'
