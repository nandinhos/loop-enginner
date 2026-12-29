#!/usr/bin/env bash
# Isolamento das sessoes do provider com bubblewrap (opt-in, --isolate).
# Protege a integridade contra escrita direta e contra os daemons do host
# com sockets de arquivo mascarados, inclusive sob a $HOME e por alias de
# bind mount. A raiz fica legivel e a rede aberta para acesso a API.
# Carregado via `source` por lib/loop.sh.

ISOLATE_HOME_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
ISOLATE_ARGS=()
_ISOLATE_MASKED=()
# A origem é interna, inclusive se a variável existir no ambiente.
export -n _ISOLATE_MOUNTINFO=/proc/self/mountinfo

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

# Sockets de arquivo do host: o bind de / e somente leitura, mas connect()
# nao e escrita, e um daemon (Docker, D-Bus, interop do WSL, IPC do editor)
# executaria no host a pedido da sessao. Mascara os diretorios de runtime
# (pelo destino real, symlink incluido), remonta os arquivos que o /etc
# aponta para dentro deles (resolv.conf) e tira do ambiente as variaveis que
# apontam para sockets. Diretorio de runtime que nao pode ser mascarado (/,
# a $HOME ou acima dela) recusa o isolamento. Os sockets avulsos fora deles
# ficam com _isolate_mask_socket_files, no fim da montagem.
# _isolate_addr_paths VALOR -> _ISOLATE_ADDR: caminhos absolutos citados num
# valor de ambiente. Varios enderecos (';' do D-Bus, ou linhas), pares
# chave=valor (','), formas unix:/c, unix:path=/c e unix:///c, escapes %xx
# do D-Bus. O valor inteiro (sem o prefixo) tambem entra: um caminho pode
# ter ',' ou ';'. Quem chama confere com -S.
_isolate_addr_paths() {
  local a kv p
  local -a addrs=() kvs=()
  _ISOLATE_ADDR=()
  IFS=';' read -r -a addrs <<< "${1//$'\n'/;}"
  addrs+=("$1")
  for a in ${addrs[@]+"${addrs[@]}"}; do
    a="${a#unix://}"; a="${a#unix:}"
    [[ "$a" = /* ]] && _ISOLATE_ADDR+=("$a")
    IFS=',' read -r -a kvs <<< "$a"
    for kv in ${kvs[@]+"${kvs[@]}"}; do
      p="${kv#path=}"
      [[ "$p" = /* ]] || continue
      _ISOLATE_ADDR+=("$p")
      [[ "$p" = *%* ]] && _ISOLATE_ADDR+=("$(printf '%b' "${p//%/\\x}")")
    done
  done
  return 0
}

_isolate_mask_sockets() {
  local d l t v val home seen
  local -a fixed=(DBUS_SESSION_BUS_ADDRESS DOCKER_HOST SSH_AUTH_SOCK
    GPG_AGENT_INFO WSL_INTEROP DISPLAY WAYLAND_DISPLAY PULSE_SERVER
    VSCODE_IPC_HOOK_CLI VSCODE_GIT_IPC_HANDLE)
  _ISOLATE_MASKED=()
  home="$(cd "$HOME" 2>/dev/null && pwd -P)" || home="$HOME"
  for d in /run /var/run /mnt/wsl /mnt/wslg "${XDG_RUNTIME_DIR:-}"; do
    [ -n "$d" ] && [ -d "$d" ] || continue
    l="$d"
    d="$(cd "$d" && pwd -P)" || { printf 'Isolamento recusado: diretorio de runtime %s nao pode ser mascarado (inacessivel).\n' "$l" >&2; return 1; }
    # nunca esconder / nem a $HOME (o provider mora la): recusa, nao pula
    if [ "$d" = / ] || [[ "$home/" = "$d/"* ]]; then
      printf 'Isolamento recusado: diretorio de runtime %s nao pode ser mascarado (cobre / ou a HOME: %s).\n' "$l" "$d" >&2
      return 1
    fi
    seen=0
    for t in ${_ISOLATE_MASKED[@]+"${_ISOLATE_MASKED[@]}"}; do [ "$t" = "$d" ] && seen=1; done
    [ "$seen" = 1 ] && continue
    _ISOLATE_MASKED+=("$d")
    ISOLATE_ARGS+=(--tmpfs "$d")
  done
  while IFS= read -r -d '' t; do
    [ -f "$t" ] || continue
    for d in ${_ISOLATE_MASKED[@]+"${_ISOLATE_MASKED[@]}"}; do
      [[ "$t" = "$d/"* ]] && ISOLATE_ARGS+=(--ro-bind "$t" "$t") && break
    done
  done < <(find /etc -maxdepth 2 -type l -print0 2>/dev/null | xargs -0r readlink -fz -- 2>/dev/null)
  for v in "${fixed[@]}"; do ISOLATE_ARGS+=(--unsetenv "$v"); done
  while IFS= read -r v; do
    _isolate_addr_paths "${!v-}"
    for val in ${_ISOLATE_ADDR[@]+"${_ISOLATE_ADDR[@]}"}; do
      [ -S "$val" ] && { ISOLATE_ARGS+=(--unsetenv "$v"); break; }
    done
  done < <(compgen -e)
  return 0
}

# Sockets de arquivo avulsos: cada socket do host (os que escutam, por
# /proc/net/unix, e os apontados pelo ambiente) que a sessao ainda veria
# vira /dev/null, no caminho em que ele aparece dentro do sandbox. Quem
# decide se aparece e a propria montagem: o ISOLATE_ARGS e percorrido em
# ordem, e vale a ultima operacao que cobre o caminho (bind mostra a origem;
# tmpfs, dev, proc e symlink escondem). Chamada no fim de isolate_args, para
# nenhuma montagem posterior reexpor o socket, inclusive sob a $HOME.
# Nao cobertos: socket criado (ou recriado) com o comando ja em andamento, socket que
# escuta em outro network namespace sem variavel apontando para ele.
# _isolate_mount_aliases MOUNTINFO CAMINHO... -> os outros caminhos de cada
# um pelas montagens do mesmo dispositivo cuja raiz o contem (bind mount),
# lidos de MOUNTINFO (/proc/self/mountinfo). Um por linha; quem chama
# confere com -S.
_isolate_mount_aliases() {
  local mi="$1"
  shift
  [ -r "$mi" ] || return 1
  [ "$#" -gt 0 ] || return 0
  awk '
    function unesc(s,  out, c) {
      out = ""
      while (match(s, /\\[0-7][0-7][0-7]/)) {
        c = substr(s, RSTART + 1, 1) * 64 + substr(s, RSTART + 2, 1) * 8 + substr(s, RSTART + 3, 1)
        out = out substr(s, 1, RSTART - 1) sprintf("%c", c); s = substr(s, RSTART + 4)
      }
      return out s
    }
    function covers(m, p) { return m == "/" || p == m || index(p, m "/") == 1 }
    NR == FNR { n++; dev[n] = $3; root[n] = unesc($4); mp[n] = unesc($5); next }
    {
      c = $0; best = 0
      for (i = 1; i <= n; i++)
        if (covers(mp[i], c) && (best == 0 || length(mp[i]) >= length(mp[best]))) best = i
      if (!best) next
      r = (root[best] == "/") ? "" : root[best]
      fr = r ((mp[best] == "/") ? c : substr(c, length(mp[best]) + 1))
      for (i = 1; i <= n; i++) {
        if (i == best || dev[i] != dev[best]) continue
        r2 = (root[i] == "/") ? "" : root[i]
        if (r2 != "" && fr != r2 && index(fr, r2 "/") != 1) continue
        a = ((mp[i] == "/") ? "" : mp[i]) substr(fr, length(r2) + 1)
        print (a == "" ? "/" : a)
      }
    }
  ' "$mi" <(printf '%s\n' "$@")
}

# _isolate_hardlinked CAMINHO... -> o primeiro com mais de um nome (hard
# link), ou nada. Decide so pela saida: sob pipefail, um caminho que sumiu no
# meio faria o find sair com erro e esconderia o achado.
_isolate_hardlinked() {
  local c
  c="$(printf '%s\0' "$@" | xargs -0 sh -c 'find "$@" -maxdepth 0 -links +1 -print 2>/dev/null; exit 0' _)" || true
  printf '%s' "${c%%$'\n'*}"
}

# socket mascarado: caminho dentro do sandbox -> caminho no host
declare -gA _ISOLATE_SOCK=()

_isolate_covers() { [ "$1" = / ] || [ "$2" = "$1" ] || [[ "$2" = "$1"/* ]]; }

# _isolate_visible CAMINHO -> _ISOLATE_VISIBLE: onde ele aparece dentro do
# sandbox (um por bind cuja origem o contem). Le kind, osrc e opath de quem chama.
_isolate_visible() {
  local c="$1" k i src dst q v last
  _ISOLATE_VISIBLE=()
  for k in "${!kind[@]}"; do
    [ "${kind[$k]}" = M ] || continue
    src="${osrc[$k]}"; dst="${opath[$k]}"
    _isolate_covers "$src" "$c" || continue
    if [ "$src" = / ]; then q="${dst%/}$c"; else q="$dst${c#"$src"}"; fi
    # a ultima operacao que cobre q tem que mostrar c
    last=-1
    for i in "${!kind[@]}"; do _isolate_covers "${opath[$i]}" "$q" && last=$i; done
    [ "$last" -ge 0 ] && [ "${kind[$last]}" = M ] || continue
    src="${osrc[$last]}"; dst="${opath[$last]}"
    if [ "$dst" = / ]; then v="${src%/}$q"; else v="${src%/}${q#"$dst"}"; fi
    [ "$v" = "$c" ] && _ISOLATE_VISIBLE+=("$q")
  done
  return 0
}

_isolate_mask_socket_files() {
  local p c v i n q k src
  local -a socks=() live=() kind=() opath=() osrc=() masks=()
  [ -r /proc/net/unix ] || { printf 'Isolamento recusado: /proc/net/unix ilegivel; sem a lista de sockets do host nao ha como mascara-los.\n' >&2; return 1; }
  # operacoes de montagem, em ordem: M (bind, com origem) ou H (esconde)
  n=${#ISOLATE_ARGS[@]}; i=0
  while [ "$i" -lt "$n" ]; do
    case "${ISOLATE_ARGS[$i]}" in
      --bind|--ro-bind)
        # origem pelo destino real (o bwrap segue links; o socket chega aqui
        # canonico). O destino fica como o bwrap o recebe: a mascara usa o
        # mesmo texto e cai no mesmo lugar.
        src="$(realpath -e -- "${ISOLATE_ARGS[$((i+1))]}")" || { printf 'Isolamento recusado: origem de montagem inacessivel: %s\n' "${ISOLATE_ARGS[$((i+1))]}" >&2; return 1; }
        kind+=(M); osrc+=("$src"); opath+=("${ISOLATE_ARGS[$((i+2))]}"); i=$((i+3)) ;;
      --tmpfs|--dev|--proc) kind+=(H); osrc+=(""); opath+=("${ISOLATE_ARGS[$((i+1))]}"); i=$((i+2)) ;;
      --symlink) kind+=(H); osrc+=(""); opath+=("${ISOLATE_ARGS[$((i+2))]}"); i=$((i+3)) ;;
      --remount-ro|--unsetenv) i=$((i+2)) ;;
      --setenv) i=$((i+3)) ;;
      --die-with-parent|--unshare-pid|--new-session) i=$((i+1)) ;;
      *) printf 'Isolamento recusado: opcao do bwrap sem regra de mascara de sockets: %s\n' "${ISOLATE_ARGS[$i]}" >&2; return 1 ;;
    esac
  done
  while IFS=' ' read -r _ _ _ _ _ _ _ p; do
    case "$p" in
      ''|@*) ;;
      /*) socks+=("$p") ;;
      *) printf 'Isolamento recusado: socket do host com caminho relativo (%s); sem saber onde ele esta, nao ha como mascara-lo.\n' "$p" >&2
         return 1 ;;
    esac
  done < <(tail -n +2 /proc/net/unix)
  while IFS= read -r v; do
    _isolate_addr_paths "${!v-}"
    socks+=(${_ISOLATE_ADDR[@]+"${_ISOLATE_ADDR[@]}"})
  done < <(compgen -e; echo CLAUDE_CODE_MESSAGING_SOCKET)  # sem export: ver lib/config.sh
  for p in ${socks[@]+"${socks[@]}"}; do [ -S "$p" ] && live+=("$p"); done
  [ "${#live[@]}" -gt 0 ] || return 0
  # um realpath em lote (por stdin, sem limite de argumentos); se ele falhar,
  # resolve um a um: socket que sumiu nao precisa de mascara, socket que
  # continua la sem resolucao recusa o isolamento.
  local -a resolved=()
  local rp
  rp="$(mktemp)" || { printf 'Isolamento recusado: sem arquivo temporario para resolver os sockets.\n' >&2; return 1; }
  if printf '%s\0' "${live[@]}" | xargs -0 realpath -ez -- > "$rp" 2>/dev/null; then
    mapfile -d '' -t resolved < "$rp"
  else
    for p in "${live[@]}"; do
      if c="$(realpath -e -- "$p" 2>/dev/null)"; then resolved+=("$c")
      elif [ -S "$p" ]; then
        rm -f "$rp"
        printf 'Isolamento recusado: socket do host sem caminho resolvivel: %s\n' "$p" >&2
        return 1
      fi
    done
  fi
  rm -f "$rp"
  # um socket com mais de um nome (hard link) teria nomes que so uma
  # varredura do disco acharia: recusa
  c="$(_isolate_hardlinked "${resolved[@]}")"
  if [ -n "$c" ]; then
    printf 'Isolamento recusado: socket do host com mais de um nome (hard link): %s; os outros nomes so seriam achados varrendo o disco.\n' "$c" >&2
    return 1
  fi
  # o mesmo socket por outro caminho (bind mount do host, por mountinfo)
  local aliases
  aliases="$(_isolate_mount_aliases "$_ISOLATE_MOUNTINFO" "${resolved[@]}")" || { printf 'Isolamento recusado: %s ilegivel; sem ele, um socket do host visto por outro caminho (bind mount) ficaria alcancavel.\n' "$_ISOLATE_MOUNTINFO" >&2; return 1; }
  while IFS= read -r c; do
    [ -n "$c" ] && [ -S "$c" ] && resolved+=("$c")
  done <<< "$aliases"
  # O host pode ter centenas de sockets de outros programas na mesma pasta: a
  # conta e feita uma vez por pasta. So nao vale para o socket com o mesmo nome
  # do destino ou da origem de uma montagem (pode ser ela propria): um a um.
  local dir
  local -A nomes=()
  _ISOLATE_SOCK=()
  local -a visiveis=()
  for k in "${!kind[@]}"; do nomes["n${osrc[$k]##*/}"]=1; nomes["n${opath[$k]##*/}"]=1; done
  dir=""
  while IFS= read -r -d '' c; do
    if [ -z "${c%/*}" ] || [ -n "${nomes["n${c##*/}"]+x}" ]; then
      _isolate_visible "$c"
      for q in ${_ISOLATE_VISIBLE[@]+"${_ISOLATE_VISIBLE[@]}"}; do masks+=("$q"); _ISOLATE_SOCK["$q"]="$c"; done
      continue
    fi
    # em ordem, os sockets de uma pasta vem quase sempre juntos
    if [ "${c%/*}" != "$dir" ]; then
      dir="${c%/*}"
      _isolate_visible "$dir"
      visiveis=(${_ISOLATE_VISIBLE[@]+"${_ISOLATE_VISIBLE[@]}"})
    fi
    for q in ${visiveis[@]+"${visiveis[@]}"}; do q="$q/${c##*/}"; masks+=("$q"); _ISOLATE_SOCK["$q"]="$c"; done
  done < <(printf '%s\0' "${resolved[@]}" | sort -zu)
  for q in ${masks[@]+"${masks[@]}"}; do ISOLATE_ARGS+=(--ro-bind /dev/null "$q"); done
  return 0
}

# isolate_live_args ARG... -> ISOLATE_LIVE: os argumentos sem a mascara de socket
# que o dono ja apagou no host. O bwrap nao consegue criar o ponto de montagem
# dela, e cada comando do motor falharia ate a proxima remontagem. Chamar logo
# antes do bwrap: o socket que voltar a existir volta a ser mascarado. Preenche
# tambem o ISOLATE_START, que recebe os caminhos dispensados.
isolate_live_args() {
  local sock
  local -a fora=()
  ISOLATE_LIVE=()
  while [ "$#" -gt 0 ]; do
    if [ "$1" = --ro-bind ] && [ "${2-}" = /dev/null ] && [ -n "${3-}" ]; then
      sock="${_ISOLATE_SOCK["$3"]-}"
      if [ -z "$sock" ] || [ -e "$sock" ]; then ISOLATE_LIVE+=("$1" "$2" "$3"); else fora+=("$3"); fi
      shift 3
      continue
    fi
    ISOLATE_LIVE+=("$1"); shift
  done
  ISOLATE_START=(sh -c "$_ISOLATE_START_SH" _ "${#fora[@]}" ${fora[@]+"${fora[@]}"})
}

# isolate_retry FUNCAO [ARG...]: roda a funcao, que chama
#   isolate_live_args ...; bwrap "${ISOLATE_LIVE[@]}" "${ISOLATE_START[@]}" COMANDO
# e a repete so quando o COMANDO nem comecou: um socket pode sumir entre a
# conferencia e a montagem, ou voltar antes do COMANDO, que ai nao comeca, para a
# repeticao montar a mascara. O ISOLATE_START avisa o inicio pelo descritor 9, ja
# dentro do sandbox, e o fecha: o que comecou nunca roda duas vezes. O stderr do
# COMANDO passa pelo 8; o do bwrap fica a parte e so aparece se nenhuma tentativa
# comecar (a impressao digital do git, por exemplo, le o stderr).
_ISOLATE_START_SH='n=$1; shift
while [ "$n" -gt 0 ]; do
  [ ! -e "$1" ] || { echo "isolate: socket voltou: $1" >&2; exit 1; }
  shift; n=$((n - 1))
done
printf x >&9; exec 2>&8 8>&- 9>&-; exec "$@"'
ISOLATE_START=(sh -c "$_ISOLATE_START_SH" _ 0)
isolate_retry() {
  local marca n alvo erro sumiu rc=0
  marca="$(mktemp)" || { printf 'Isolamento: sem arquivo temporario para acompanhar o sandbox.\n' >&2; return 1; }
  for ((n = 0; n < 100; n++)); do
    rc=0
    "$@" 8>&2 9> "$marca" 2> "$marca.err" || rc=$?
    [ "$rc" -ne 0 ] && [ ! -s "$marca" ] || break
    # so vale repetir se a mensagem do bwrap cita um socket que sumiu do host, ou
    # se um dispensado voltou
    erro="$(cat "$marca.err")"
    sumiu=0
    [[ "$erro" != *'isolate: socket voltou: '* ]] || sumiu=1
    for alvo in ${_ISOLATE_SOCK[@]+"${!_ISOLATE_SOCK[@]}"}; do
      [[ "$erro" = *"$alvo:"* ]] && [ ! -e "${_ISOLATE_SOCK["$alvo"]}" ] && { sumiu=1; break; }
    done
    [ "$sumiu" = 1 ] || break
  done
  [ -s "$marca" ] || cat "$marca.err" >&2
  rm -f "$marca" "$marca.err"
  return "$rc"
}

# isolate_args MODO RAIZ [DIR...] -> preenche ISOLATE_ARGS.
#   impl:   worktree, git-dir e git-common-dir gravaveis; somente leitura por
#           cima: .loop-enginner/ (estado e ledger do motor), o arquivo .git de
#           worktree ligado, config e hooks do git (o motor roda git no host).
#   verify: worktree somente leitura.
#   DIR:    diretorios ou arquivos de estado do provider, protegidos conforme
#           ISOLATE_STATE_LAYOUT sobre ISOLATE_STATE_PRIV (ausentes ignorados).
# /tmp e privado; por isso tudo que a sessao precisa ler e montado de novo.
isolate_args() {
  local mode="$1" root d hooks canon home runner protected
  shift
  root="$(cd "$1" && pwd -P)"
  shift
  # A HOME canonica delimita a arvore de estado do usuario; recusa a raiz.
  home="$(cd "$HOME" 2>/dev/null && pwd -P)" || { printf 'Isolamento recusado: HOME inacessivel: %s\n' "$HOME" >&2; return 1; }
  [ "$home" != / ] || { printf 'Isolamento recusado: HOME e /.\n' >&2; return 1; }
  # --new-session: sem terminal de controle, a sessao nao injeta teclas no
  # shell do operador (TIOCSTI).
  ISOLATE_ARGS=(--die-with-parent --unshare-pid --new-session
    --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --setenv TMPDIR /tmp
    --ro-bind "$ISOLATE_HOME_DIR" "$ISOLATE_HOME_DIR")
  _isolate_mask_sockets || return 1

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
    _isolate_state_mount "$d" || return 1
  done
  _isolate_layout_check "$@" || return 1
  _isolate_mask_socket_files || return 1
}

# ---------------------------------------------------------------------------
# Estado do provider protegido. O adapter declara o layout (state_layout),
# uma linha por entrada, "TIPO<TAB>CAMINHO":
#   cred     arquivo de credencial filho direto de um diretorio de estado;
#            entra como copia regular na raiz privada e volta ao host so por
#            isolate_state_promote.
#   copia    entrada existente que o provider reescreve (ex.: script em bin/):
#            copia privada gravavel, descartada; recusada acima de
#            ISOLATE_STATE_COPY_MAX bytes (64 MiB).
#   scratch  entrada descartavel (o nome final aceita glob) ou o proprio
#            diretorio de estado: diretorio comeca vazio, arquivo ausente, e o
#            que a sessao escrever some.
# Todo o resto que ja existe fica somente leitura; links sao recriados com o
# mesmo alvo; sockets, FIFOs e dispositivos nao sao expostos. A raiz de cada
# diretorio de estado e um diretorio privado do host (ISOLATE_STATE_PRIV),
# entao entradas novas tambem somem. Um arquivo de estado avulso vira copia
# privada (escrita no lugar vale so para a sessao).
# ---------------------------------------------------------------------------
ISOLATE_STATE_PRIV="${ISOLATE_STATE_PRIV:-}"
ISOLATE_STATE_LAYOUT="${ISOLATE_STATE_LAYOUT:-}"
ISOLATE_STATE_COPY_MAX="${ISOLATE_STATE_COPY_MAX:-67108864}"

# Valida o layout contra os diretorios de estado declarados (fail-closed).
_isolate_layout_check() {
  local kind path d ok
  while IFS=$'\t' read -r kind path; do
    [ -n "$kind$path" ] || continue
    case "$kind" in cred|scratch|copia) ;; *)
      printf 'Isolamento recusado: tipo de layout de estado invalido: %s\n' "$kind" >&2
      return 1 ;;
    esac
    ok=0
    for d in "$@"; do
      if [ "$path" = "$d" ] && [ "$kind" = scratch ]; then ok=1; break; fi
      if [ "$(dirname -- "$path")" = "$d" ]; then ok=1; break; fi
    done
    if [ "$ok" -ne 1 ]; then
      printf 'Isolamento recusado: layout fora dos diretorios de estado: %s %s\n' "$kind" "$path" >&2
      return 1
    fi
    if [ "$kind" != scratch ] && [[ "$(basename -- "$path")" == *[*?[]* ]]; then
      printf 'Isolamento recusado: %s com glob no layout: %s\n' "$kind" "$path" >&2
      return 1
    fi
  done <<< "$ISOLATE_STATE_LAYOUT"
}

# Tipo declarado para CAMINHO (cred, scratch ou vazio = somente leitura).
_isolate_layout_kind() {
  local alvo="$1" kind path
  while IFS=$'\t' read -r kind path; do
    [ -n "$path" ] || continue
    [ "$(dirname -- "$path")" = "$(dirname -- "$alvo")" ] || [ "$path" = "$alvo" ] || continue
    # shellcheck disable=SC2053 # glob intencional no nome final
    if [ "$path" = "$alvo" ] || { [ "$kind" = scratch ] && [[ "$(basename -- "$alvo")" == $(basename -- "$path") ]]; }; then
      printf '%s' "$kind"
      return 0
    fi
  done <<< "$ISOLATE_STATE_LAYOUT"
}

_isolate_state_mount() {
  local d="$1" priv e kind h n
  if [ -z "$ISOLATE_STATE_PRIV" ] || [ ! -d "$ISOLATE_STATE_PRIV" ] || [ -L "$ISOLATE_STATE_PRIV" ]; then
    printf 'Isolamento recusado: raiz privada do estado ausente.\n' >&2
    return 1
  fi
  n="$(find "$ISOLATE_STATE_PRIV" -mindepth 1 -maxdepth 1 -name 'd.*' | wc -l)"
  priv="$ISOLATE_STATE_PRIV/d.$n"
  mkdir -m 700 "$priv" || return 1
  if [ ! -d "$d" ]; then
    # arquivo de estado avulso: copia privada, descartada no fim
    if [ ! -f "$d" ]; then
      printf 'Isolamento recusado: estado do provider nao e arquivo nem diretorio: %s\n' "$d" >&2
      return 1
    fi
    cp -- "$d" "$priv/arquivo" || return 1
    ISOLATE_ARGS+=(--bind "$priv/arquivo" "$d")
    return 0
  fi
  ISOLATE_ARGS+=(--bind "$priv" "$d")
  [ "$(_isolate_layout_kind "$d")" = scratch ] && return 0
  : > "$priv.creds" || return 1
  while IFS= read -r -d '' e; do
    kind="$(_isolate_layout_kind "$e")"
    case "$kind" in
      scratch)
        # diretorio descartavel comeca vazio e gravavel; arquivo, ausente
        if [ -d "$e" ] && [ ! -L "$e" ]; then mkdir -m 700 "$priv/$(basename -- "$e")" || return 1; fi
        continue ;;
      copia)
        if [ -L "$e" ]; then
          printf 'Isolamento recusado: entrada copia e link: %s\n' "$e" >&2
          return 1
        fi
        h="$(du -sb -- "$e" | cut -f1)" || return 1
        if [ "$h" -gt "$ISOLATE_STATE_COPY_MAX" ]; then
          printf 'Isolamento recusado: entrada copia %s tem %s bytes, acima do limite de %s.\n' "$e" "$h" "$ISOLATE_STATE_COPY_MAX" >&2
          return 1
        fi
        cp -a -- "$e" "$priv/$(basename -- "$e")" || return 1
        continue ;;
      cred)
        if [ -L "$e" ] || [ ! -f "$e" ]; then
          printf 'Isolamento recusado: credencial declarada nao e arquivo regular: %s\n' "$e" >&2
          return 1
        fi
        cp --preserve=mode -- "$e" "$priv/$(basename -- "$e")" || return 1
        h="$(sha256sum < "$e" | cut -d' ' -f1)" || return 1
        printf '%s\t%s\t%s\n' "$h" "$priv/$(basename -- "$e")" "$e" >> "$priv.creds"
        continue ;;
    esac
    if [ -L "$e" ]; then
      ISOLATE_ARGS+=(--symlink "$(readlink -- "$e")" "$e")
    elif [ -d "$e" ] || [ -f "$e" ]; then
      ISOLATE_ARGS+=(--ro-bind "$e" "$e")
    fi
    # socket, FIFO ou dispositivo: nao exposto
  done < <(find -H "$d" -mindepth 1 -maxdepth 1 -print0 | LC_ALL=C sort -z)
}

# Depois da sessao (sandbox encerrado): promove cada credencial trocada se a
# candidata for arquivo regular pequeno e o original nao tiver mudado desde o
# inicio; grava por rename atomico no mesmo diretorio, com o modo original.
# Conflito ou candidata invalida falham explicando, sem tocar o host e sem
# registrar conteudo. A candidata recusada fica na raiz privada.
isolate_state_promote() {
  local f h0 cand orig h1 hc tmp modo rc=0
  local -a pend=()
  [ -n "$ISOLATE_STATE_PRIV" ] || return 0
  # 1a passada: valida todas; qualquer falha impede gravar qualquer uma (o
  # host nunca fica com um par de credenciais inconsistente).
  for f in "$ISOLATE_STATE_PRIV"/d.*.creds; do
    [ -f "$f" ] || continue
    while IFS=$'\t' read -r h0 cand orig; do
      [ -n "$orig" ] || continue
      if [ -L "$cand" ] || [ ! -f "$cand" ]; then
        printf 'isolate: credencial candidata invalida (ausente, link ou nao regular) para %s; host preservado.\n' "$orig" >&2
        rc=1; continue
      fi
      h1="$(sha256sum < "$cand" | cut -d' ' -f1)" || { rc=1; continue; }
      [ "$h1" != "$h0" ] || continue
      if [ "$(stat -c %s -- "$cand")" -gt 1048576 ]; then
        printf 'isolate: credencial candidata acima de 1 MiB para %s; host preservado.\n' "$orig" >&2
        rc=1; continue
      fi
      if [ -L "$orig" ] || [ ! -f "$orig" ] || ! hc="$(sha256sum < "$orig" | cut -d' ' -f1)" || [ "$hc" != "$h0" ]; then
        printf 'isolate: conflito na credencial %s: o original mudou durante a sessao; nada sobrescrito. Candidata mantida em %s.\n' "$orig" "$cand" >&2
        rc=1; continue
      fi
      pend+=("$h0"$'\t'"$cand"$'\t'"$orig")
    done < "$f"
  done
  [ "$rc" -eq 0 ] || return 1
  # 2a passada: grava por rename atomico no mesmo diretorio, modo original,
  # conferindo o original de novo logo antes.
  local p
  for p in ${pend[@]+"${pend[@]}"}; do
    IFS=$'\t' read -r h0 cand orig <<< "$p"
    modo="$(stat -c %a -- "$orig")" || { rc=1; continue; }
    tmp="$(mktemp "$(dirname -- "$orig")/.loop-enginner-cred.XXXXXX")" || { rc=1; continue; }
    if cat -- "$cand" > "$tmp" && chmod "$modo" "$tmp" \
       && hc="$(sha256sum < "$orig" | cut -d' ' -f1)" && [ "$hc" = "$h0" ] \
       && mv -f -- "$tmp" "$orig"; then
      printf 'isolate: credencial renovada promovida: %s\n' "$orig" >&2
    else
      rm -f -- "$tmp"
      printf 'isolate: falha ao promover a credencial %s; host preservado.\n' "$orig" >&2
      rc=1
    fi
  done
  return "$rc"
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
