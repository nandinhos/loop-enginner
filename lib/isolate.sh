#!/usr/bin/env bash
# Isolamento das sessoes do provider com bubblewrap (opt-in, --isolate).
# Protege integridade, nao confidencialidade: a raiz fica legivel e a rede
# aberta (o provider precisa da API). Carregado via `source` por lib/loop.sh.

ISOLATE_HOME_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
ISOLATE_ARGS=()

# Disponibilidade so conta por sonda real: o binario pode existir e o user
# namespace estar bloqueado (AppArmor no Ubuntu 24.04+).
isolate_check() {
  if ! command -v bwrap >/dev/null 2>&1; then
    printf "Isolamento pedido, mas o bwrap (bubblewrap) nao esta no PATH. Instale o pacote bubblewrap ou rode sem --isolate.\n" >&2
    return 1
  fi
  local err
  if ! err="$(bwrap --ro-bind / / --dev /dev --proc /proc true 2>&1)"; then
    printf "Isolamento pedido, mas o bwrap nao conseguiu criar o sandbox (user namespace bloqueado?): %s\n" "${err:-sem mensagem}" >&2
    return 1
  fi
  return 0
}

# isolate_args MODO RAIZ [DIR...] -> preenche ISOLATE_ARGS.
#   impl:   worktree, git-dir e git-common-dir gravaveis; .loop-enginner/
#           (estado e ledger do motor) somente leitura por cima.
#   verify: worktree somente leitura.
#   DIR:    diretorios de estado do provider, gravaveis (ausentes ignorados).
# /tmp e privado; por isso tudo que a sessao precisa ler e montado de novo.
isolate_args() {
  local mode="$1" root d git_dir common_dir
  shift
  root="$(cd "$1" && pwd -P)"
  shift
  ISOLATE_ARGS=(--die-with-parent --unshare-pid
    --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --setenv TMPDIR /tmp
    --ro-bind "$ISOLATE_HOME_DIR" "$ISOLATE_HOME_DIR")

  case "$mode" in
    impl)
      ISOLATE_ARGS+=(--bind "$root" "$root")
      git_dir="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null || true)"
      common_dir="$(git -C "$root" rev-parse --git-common-dir 2>/dev/null || true)"
      [ -z "$common_dir" ] || common_dir="$(cd "$root" && cd "$common_dir" && pwd -P)"
      for d in "$git_dir" "$common_dir"; do
        [ -n "$d" ] && [ -d "$d" ] && ISOLATE_ARGS+=(--bind "$d" "$d")
      done
      [ -d "$root/.loop-enginner" ] && ISOLATE_ARGS+=(--ro-bind "$root/.loop-enginner" "$root/.loop-enginner")
      ;;
    verify)
      ISOLATE_ARGS+=(--ro-bind "$root" "$root")
      ;;
    *)
      printf "isolate_args: modo invalido '%s'. Use 'impl' ou 'verify'.\n" "$mode" >&2
      return 2
      ;;
  esac

  for d in "$@"; do
    [ -d "$d" ] && ISOLATE_ARGS+=(--bind "$d" "$d")
  done
  return 0
}
