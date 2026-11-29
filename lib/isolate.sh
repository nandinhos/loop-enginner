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

# Resolve git-dir e common-dir de RAIZ e recusa destino forjado: os dois tem
# que ser repositorios git (HEAD), nunca / nem a $HOME, e um worktree ligado
# so vale dentro de <common-dir>/worktrees/. Preenche ISOLATE_GIT_DIR e
# ISOLATE_COMMON_DIR.
isolate_resolve_git() {
  local root="$1" gd cd d
  gd="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null)" || { printf "Isolamento: %s nao e um repositorio git.\n" "$root" >&2; return 1; }
  cd="$(git -C "$root" rev-parse --git-common-dir 2>/dev/null)" || return 1
  cd="$(cd "$root" && cd "$cd" 2>/dev/null && pwd -P)" || { printf "Isolamento: common-dir de %s inacessivel.\n" "$root" >&2; return 1; }
  gd="$(cd "$gd" && pwd -P)"
  for d in "$gd" "$cd"; do
    if [ "$d" = / ] || [ "$d" = "$(cd "$HOME" && pwd -P)" ] || [ ! -f "$d/HEAD" ]; then
      printf "Isolamento recusado: diretorio git suspeito para %s: %s\n" "$root" "$d" >&2
      return 1
    fi
  done
  if [ "$gd" != "$cd" ] && [[ "$gd" != "$cd/worktrees/"* ]]; then
    printf "Isolamento recusado: gitdir %s fora de %s/worktrees/.\n" "$gd" "$cd" >&2
    return 1
  fi
  ISOLATE_GIT_DIR="$gd"
  ISOLATE_COMMON_DIR="$cd"
}

# Monta DEST somente leitura; ausente vira diretorio vazio somente leitura,
# para a sessao nao poder cria-lo (hooks que o motor rodaria no host).
_isolate_ro_dir() {
  if [ -e "$1" ]; then
    ISOLATE_ARGS+=(--ro-bind "$1" "$1")
  else
    ISOLATE_ARGS+=(--tmpfs "$1" --remount-ro "$1")
  fi
}

# isolate_args MODO RAIZ [DIR...] -> preenche ISOLATE_ARGS.
#   impl:   worktree, git-dir e git-common-dir gravaveis; somente leitura por
#           cima: .loop-enginner/ (estado e ledger do motor), o arquivo .git de
#           worktree ligado, config e hooks do git (o motor roda git no host).
#   verify: worktree somente leitura.
#   DIR:    diretorios ou arquivos de estado do provider, gravaveis (ausentes
#           ignorados).
# /tmp e privado; por isso tudo que a sessao precisa ler e montado de novo.
isolate_args() {
  local mode="$1" root d hooks
  shift
  root="$(cd "$1" && pwd -P)"
  shift
  # --new-session: sem terminal de controle, a sessao nao injeta teclas no
  # shell do operador (TIOCSTI).
  ISOLATE_ARGS=(--die-with-parent --unshare-pid --new-session
    --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --setenv TMPDIR /tmp
    --ro-bind "$ISOLATE_HOME_DIR" "$ISOLATE_HOME_DIR")

  case "$mode" in
    impl)
      isolate_resolve_git "$root" || return 1
      ISOLATE_ARGS+=(--bind "$root" "$root" --bind "$ISOLATE_GIT_DIR" "$ISOLATE_GIT_DIR")
      [ "$ISOLATE_COMMON_DIR" = "$ISOLATE_GIT_DIR" ] || ISOLATE_ARGS+=(--bind "$ISOLATE_COMMON_DIR" "$ISOLATE_COMMON_DIR")
      [ -d "$root/.loop-enginner" ] && ISOLATE_ARGS+=(--ro-bind "$root/.loop-enginner" "$root/.loop-enginner")
      [ -f "$root/.git" ] && ISOLATE_ARGS+=(--ro-bind "$root/.git" "$root/.git")
      for d in "$ISOLATE_COMMON_DIR/config" "$ISOLATE_GIT_DIR/config.worktree" \
               "$ISOLATE_GIT_DIR/commondir" "$ISOLATE_GIT_DIR/gitdir"; do
        [ -f "$d" ] && ISOLATE_ARGS+=(--ro-bind "$d" "$d")
      done
      hooks="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null || printf '%s' "$ISOLATE_COMMON_DIR/hooks")"
      [[ "$hooks" = /* ]] || hooks="$root/$hooks"
      _isolate_ro_dir "$hooks"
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
    [ -e "$d" ] && ISOLATE_ARGS+=(--bind "$d" "$d")
  done
  return 0
}

# Impressao digital dos arquivos de controle do git que decidem o que o motor
# executa no host (config, hooks, redirecionamentos do worktree). As montagens
# somente leitura nao cobrem tudo (renomear o pai do hooksPath, criar
# config.worktree): o motor compara a impressao antes e depois de cada sessao
# e aborta antes de rodar git no host se ela mudou.
isolate_git_fingerprint() {
  local root gd cd hooks f
  root="$(cd "$1" && pwd -P)" || { printf 'raiz-inacessivel\n'; return 0; }
  gd="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null || printf 'erro')"
  cd="$(git -C "$root" rev-parse --git-common-dir 2>/dev/null || printf 'erro')"
  [[ "$cd" = /* ]] || cd="$root/$cd"
  hooks="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null || printf 'erro')"
  [[ "$hooks" = /* ]] || hooks="$root/$hooks"
  {
    printf 'git-dir %s\ncommon-dir %s\nhooks %s\n' "$gd" "$cd" "$hooks"
    for f in "$root/.git" "$cd/config" "$cd/config.worktree" "$gd/config.worktree" "$gd/commondir" "$gd/gitdir"; do
      if [ -f "$f" ]; then
        printf '%s %s\n' "$f" "$(sha256sum < "$f" | cut -d' ' -f1)"
      elif [ -e "$f" ]; then
        printf '%s nao-arquivo\n' "$f"
      else
        printf '%s ausente\n' "$f"
      fi
    done
    # Diretorio de hooks vazio equivale a ausente (o ponto de montagem vazio
    # criado por _isolate_ro_dir nao e mudanca).
    # Links sao seguidos (-L): um hook simbolico vale pelo conteudo e modo do alvo.
    if [ -d "$hooks" ] && [ -n "$(ls -A "$hooks" 2>/dev/null)" ]; then
      (cd "$hooks" && find . -printf '%p %y %l\n' | LC_ALL=C sort \
        && find -L . -printf '%p %y %m\n' 2>/dev/null | LC_ALL=C sort \
        && find -L . -type f -print0 2>/dev/null | LC_ALL=C sort -z | xargs -0 -r sha256sum)
    elif [ -e "$hooks" ] && [ ! -d "$hooks" ]; then
      printf 'hooks nao-diretorio %s\n' "$(readlink "$hooks" 2>/dev/null)"
    else
      printf 'hooks vazio\n'
    fi
    # Config efetiva com a origem de cada valor: cobre include.path/includeIf.
    git -C "$root" config --list --show-origin --show-scope 2>&1 || true
    # Submodulos: config e hooks em <common-dir>/modules/.
    if [ -d "$cd/modules" ]; then
      (cd "$cd/modules" && find -L . \( -name config -o -name config.worktree -o -path '*/hooks/*' \) -type f -print0 2>/dev/null \
        | LC_ALL=C sort -z | xargs -0 -r sha256sum)
    fi
    # Repositorios aninhados no worktree (git status recursivo leria a config deles).
    find "$root" -mindepth 1 \( -path "$root/.git" -o -path "$root/.loop-enginner" \) -prune -o -name .git -print 2>/dev/null | LC_ALL=C sort
  } | sha256sum | cut -d' ' -f1
}
