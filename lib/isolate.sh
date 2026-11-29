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
  local mode="$1" root d hooks canon home runner protected
  shift
  root="$(cd "$1" && pwd -P)"
  shift
  # --new-session: sem terminal de controle, a sessao nao injeta teclas no
  # shell do operador (TIOCSTI).
  ISOLATE_ARGS=(--die-with-parent --unshare-pid --new-session
    --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --setenv TMPDIR /tmp
    --ro-bind "$ISOLATE_HOME_DIR" "$ISOLATE_HOME_DIR")

  # Ferramentas no PATH que moram em /tmp somem com o /tmp privado: monta de
  # novo, somente leitura.
  local -a path_dirs=()
  IFS=: read -r -a path_dirs <<< "${PATH:-}"
  for d in ${path_dirs[@]+"${path_dirs[@]}"}; do
    [[ "$d" = /tmp/* ]] && [ -d "$d" ] && ISOLATE_ARGS+=(--ro-bind "$d" "$d")
  done

  isolate_resolve_git "$root" || return 1
  case "$mode" in
    impl)
      ISOLATE_ARGS+=(--bind "$root" "$root" --bind "$ISOLATE_GIT_DIR" "$ISOLATE_GIT_DIR")
      [ "$ISOLATE_COMMON_DIR" = "$ISOLATE_GIT_DIR" ] || ISOLATE_ARGS+=(--bind "$ISOLATE_COMMON_DIR" "$ISOLATE_COMMON_DIR")
      # sempre somente leitura: o motor executa .loop-enginner/hook.sh no host
      _isolate_ro_dir "$root/.loop-enginner"
      [ -f "$root/.git" ] && ISOLATE_ARGS+=(--ro-bind "$root/.git" "$root/.git")
      for d in "$ISOLATE_COMMON_DIR/config" "$ISOLATE_GIT_DIR/config.worktree" \
               "$ISOLATE_GIT_DIR/commondir" "$ISOLATE_GIT_DIR/gitdir"; do
        [ -f "$d" ] && ISOLATE_ARGS+=(--ro-bind "$d" "$d")
      done
      hooks="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null || printf '%s' "$ISOLATE_COMMON_DIR/hooks")"
      [[ "$hooks" = /* ]] || hooks="$root/$hooks"
      _isolate_ro_dir "$hooks"
      _isolate_ro_dir "$ISOLATE_COMMON_DIR/modules"
      ;;
    verify)
      ISOLATE_ARGS+=(--ro-bind "$root" "$root")
      ;;
    *)
      printf "isolate_args: modo invalido '%s'. Use 'impl' ou 'verify'.\n" "$mode" >&2
      return 2
      ;;
  esac

  home="$(cd "$HOME" && pwd -P)" || return 1
  runner="$(cd "$ISOLATE_HOME_DIR" && pwd -P)" || return 1
  for d in "$@"; do
    [ -e "$d" ] || continue
    canon="$(realpath -e -- "$d")" || return 1
    case "$home/" in "${canon%/}/"*)
      printf 'Isolamento recusado: estado do provider sobrepoe a HOME: %s\n' "$d" >&2
      return 1 ;;
    esac
    case "$root/" in "${canon%/}/"*)
      printf 'Isolamento recusado: estado do provider sobrepoe o worktree: %s\n' "$d" >&2
      return 1 ;;
    esac
    case "$canon/" in "$root/"*)
      printf 'Isolamento recusado: estado do provider dentro do worktree: %s\n' "$d" >&2
      return 1 ;;
    esac
    for protected in "$ISOLATE_GIT_DIR" "$ISOLATE_COMMON_DIR" "$runner"; do
        case "$protected/" in "${canon%/}/"*)
          printf 'Isolamento recusado: estado do provider sobrepoe diretorio protegido: %s\n' "$d" >&2
          return 1 ;;
        esac
        case "$canon/" in "$protected/"*)
          printf 'Isolamento recusado: estado do provider dentro de diretorio protegido: %s\n' "$d" >&2
          return 1 ;;
        esac
    done
    ISOLATE_ARGS+=(--bind "$d" "$d")
  done
  return 0
}

# Lista e hashes de DIR seguindo links (conteudo e modo do alvo). Com FILTRO
# = controle, so config, config.worktree e hooks. Qualquer erro de leitura
# (diretorio ilegivel, link quebrado) faz a funcao falhar: impressao
# incompleta nao pode passar por igual.
_isolate_hash_tree() {
  local dir="$1" filtro="${2:-}" err
  err="$(mktemp)" || return 1
  (
    set -o pipefail
    cd "$dir" || exit 1
    local -a sel=()
    [ "$filtro" = controle ] && sel=(\( -type d -o -name config -o -name config.worktree -o -path '*/hooks/*' \))
    find . "${sel[@]}" -printf '%p %y %l\n' 2>>"$err" | LC_ALL=C sort
    find -L . "${sel[@]}" -printf '%p %y %m\n' 2>>"$err" | LC_ALL=C sort
    find -L . "${sel[@]}" -type f -print0 2>>"$err" | LC_ALL=C sort -z | xargs -0 -r sha256sum 2>>"$err"
  )
  local rc=$?
  if [ "$rc" -ne 0 ] || [ -s "$err" ]; then
    printf 'isolate: impressao digital incompleta em %s: %s\n' "$dir" "$(head -c 300 "$err")" >&2
    rm -f "$err"
    return 1
  fi
  rm -f "$err"
}

# Impressao digital dos arquivos de controle do git que decidem o que o git
# executa no host (config, hooks, redirecionamentos, submodulos, repositorios
# aninhados). As montagens somente leitura nao cobrem tudo: o motor compara a
# impressao antes e depois de cada sessao e aborta se ela mudou ou se a
# varredura falhou (retorno != 0, fail-closed).
isolate_git_fingerprint() {
  local root gd cd hooks f n
  root="$(cd "$1" && pwd -P)" || return 1
  gd="$(git -C "$root" rev-parse --absolute-git-dir 2>/dev/null || printf 'erro')"
  cd="$(git -C "$root" rev-parse --git-common-dir 2>/dev/null || printf 'erro')"
  [[ "$cd" = /* ]] || cd="$root/$cd"
  hooks="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null || printf 'erro')"
  [[ "$hooks" = /* ]] || hooks="$root/$hooks"
  local stream
  stream="$(mktemp)" || return 1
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
    if [ -d "$hooks" ] && [ -n "$(ls -A "$hooks" 2>/dev/null)" ]; then
      _isolate_hash_tree "$hooks" || printf 'FALHA\n'
    elif [ -e "$hooks" ] && [ ! -d "$hooks" ]; then
      printf 'hooks nao-diretorio %s\n' "$(readlink "$hooks" 2>/dev/null)"
    else
      printf 'hooks vazio\n'
    fi
    # Config efetiva com a origem de cada valor: cobre include.path/includeIf.
    git -C "$root" config --list --show-origin --show-scope 2>&1 || true
    # Submodulos: config e hooks em <common-dir>/modules/ (vazio = ausente).
    if [ -d "$cd/modules" ] && [ -n "$(ls -A "$cd/modules" 2>/dev/null || printf x)" ]; then
      _isolate_hash_tree "$cd/modules" controle || printf 'FALHA\n'
    fi
    # Repositorios aninhados: o git do host (status recursivo, submodulos) leria
    # a config e os hooks deles. So vale submodulo cujo gitdir fica dentro de
    # <common-dir>/modules/ (somente leitura e ja na impressao); qualquer outro
    # .git aninhado faz a impressao falhar (fail-closed).
    local alvo lista err_find rc_find=0
    lista="$(mktemp)" && err_find="$(mktemp)" || { printf 'FALHA\n'; lista=/dev/null; err_find=/dev/null; }
    find "$root" -mindepth 1 \( -path "$root/.git" -o -path "$root/.loop-enginner" \) -prune -o -name .git -print0 \
      > "$lista" 2> "$err_find" || rc_find=$?
    # erro ou exit != 0 na varredura (diretorio ilegivel) pode esconder repositorio aninhado
    if [ "$rc_find" -ne 0 ] || [ -s "$err_find" ]; then
      printf 'isolate: varredura de repositorios aninhados incompleta (exit %s): %s\n' "$rc_find" "$(head -c 300 "$err_find")" >&2
      printf 'FALHA\n'
    fi
    while IFS= read -r -d '' n; do
      alvo=""
      if [ -f "$n" ]; then
        alvo="$(sed -n 's/^gitdir: //p' "$n" | head -1)"
        [[ "$alvo" = /* ]] || alvo="$(dirname "$n")/$alvo"
        # cd -P: links resolvidos antes do '..', como o git resolve.
        alvo="$(cd -P -- "$alvo" 2>/dev/null && pwd -P)" || alvo=""
      fi
      if [ -n "$alvo" ] && [[ "$alvo" = "$(cd -P -- "$cd" 2>/dev/null && pwd -P)/modules/"* ]]; then
        printf 'submodulo %s -> %s\n' "$n" "$alvo"
      else
        printf 'isolate: repositorio aninhado fora de submodulo: %s\n' "$n" >&2
        printf 'FALHA\n'
      fi
    done < <(LC_ALL=C sort -z "$lista")
    [ "$lista" = /dev/null ] || rm -f "$lista" "$err_find"
  } > "$stream"
  if grep -qx 'FALHA' "$stream"; then
    rm -f "$stream"
    return 1
  fi
  sha256sum < "$stream" | cut -d' ' -f1
  rm -f "$stream"
}
