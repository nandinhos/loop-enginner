#!/usr/bin/env bash
# Medição manual do layout de estado. O modo real consome cota.
set -euo pipefail
export LC_ALL=C
unset CDPATH
umask 077

# Modos: padrão mascara tudo; literal troca só HOME, usuário e máquina
# (versões e caminho do DIR); chave preserva a contagem do último campo.
mascarar() {
  MEDIDA_MODO="${1:-}" MEDIDA_USUARIO="$usuario" MEDIDA_MAQUINA="$maquina" awk '
    function literal(s, de, para,    i, r) {
      if (de == "") return s
      while ((i = index(s, de))) {
        r = r substr(s, 1, i - 1) para
        s = substr(s, i + length(de))
      }
      return r s
    }
    BEGIN {
      h = ENVIRON["HOME"]
      usuario = ENVIRON["MEDIDA_USUARIO"]
      maquina = ENVIRON["MEDIDA_MAQUINA"]
      modo = ENVIRON["MEDIDA_MODO"]
      hex = "[[:xdigit:]]"
      uuid = hex hex hex hex
      uuid = uuid uuid "-" uuid "-" uuid "-" uuid "-" uuid uuid uuid
      longo = hex
      for (i = 2; i <= 12; i++) longo = longo hex
    }
    {
      s = $0
      fim = ""
      if (modo == "chave" && match(s, /\t[0-9]+$/)) {
        fim = substr(s, RSTART)
        s = substr(s, 1, RSTART - 1)
      }
      s = literal(s, h, "~")
      s = literal(s, usuario, "<usuario>")
      s = literal(s, maquina, "<maquina>")
      if (modo != "literal") {
        gsub(uuid, "<id>", s)
        gsub(longo hex "*", "<id>", s)
        gsub(/[0-9][0-9][0-9]+/, "<n>", s)
      }
      print s fim
    }'
}

recusar() {
  printf '%s\n' "$*" | mascarar >&2
  exit 2
}

ascii() {
  [[ "$1" != *[![:print:]]* ]]
}

validar_dirs() {
  local d
  while IFS= read -r d || [ -n "$d" ]; do
    ascii "$d" || recusar 'dirs contém caminho fora do ASCII imprimível.'
    [[ "$d" = /* ]] || recusar 'dirs contém caminho que não é absoluto.'
  done < "$1"
}

contar() (
  cd -- "$1" || exit 2
  # Passa os nomes pela entrada padrão para suportar muitos processos.
  printf '%s\n' tr.* | awk '
    function normalizar(p,    partes, pilha, n, topo, i, item, r) {
      n = split(p, partes, "/")
      for (i = 1; i <= n; i++) {
        item = partes[i]
        if (item == "..") { if (topo > 0) topo-- }
        else if (item != "" && item != ".") pilha[++topo] = item
      }
      for (i = 1; i <= topo; i++) r = r "/" pilha[i]
      return r == "" ? "/" : r
    }
    function prefixo(d) { return d == "/" ? "/" : d "/" }
    function sob(p, d) { return p == d || index(p, prefixo(d)) == 1 }
    function componente(p, d,    resto) {
      if (p == d) return "."
      resto = substr(p, length(prefixo(d)) + 1)
      sub(/\/.*/, "", resto)
      return resto
    }
    # Decodifica os escapes de caminho que podem casar com bases ASCII.
    # Preserva os outros na grafia do trace, inclusive os caracteres de controle.
    function decodificar(s,    r, e, digitos, byte, i) {
      while (match(s, /\\([0-7][0-7]?[0-7]?|.)/)) {
        i = RSTART + RLENGTH
        r = r substr(s, 1, RSTART - 1)
        e = substr(s, RSTART + 1, RLENGTH - 1)
        if (e == "\"" || e == "\\") r = r e
        else if (e ~ /^[0-7]+$/) {
          byte = 0
          for (digitos = 1; digitos <= length(e); digitos++)
            byte = byte * 8 + substr(e, digitos, 1)
          if (byte >= 32 && byte <= 126) r = r sprintf("%c", byte)
          else r = r "\\" e
        } else r = r "\\" e
        s = substr(s, i)
      }
      return r s
    }
    function fd_base(arg,    d) {
      if (arg !~ /^(AT_FDCWD|[0-9]+)<\/[^>]*>$/) return ""
      d = substr(arg, index(arg, "<") + 1)
      return normalizar(decodificar(substr(d, 1, length(d) - 1)))
    }
    function caminho(arg, base,    p) {
      if (arg !~ isolado) return ""
      p = decodificar(substr(arg, 2, length(arg) - 2))
      if (p ~ /^\//) return normalizar(p)
      if (base == "" || p == "") return ""
      return normalizar(base "/" p)
    }
    function classificar(chamada, arg, base,    p, d, melhor, escrito) {
      p = caminho(arg, base)
      if (p == "") {
        escrito = arg ~ isolado ? substr(arg, 2, length(arg) - 2) : arg
        contagem["2\tindeterminado\t" chamada "\t" escrito]++
        return
      }
      # Um diretório aninhado é dono dos seus próprios componentes.
      for (d in dirs) if (sob(p, d) && length(d) > length(melhor)) melhor = d
      if (melhor != "") contagem["1\tdentro\t" melhor "\t" componente(p, melhor)]++
      else if (sob(p, home)) contagem["3\tfora\t" componente(p, home)]++
    }
    # Os argumentos consultados são strings, descritores ou valores simples.
    # Separadores internos de strings e descritores não separam argumentos.
    function argumentos(texto, args,    n) {
      while (match(texto, token)) {
        args[++n] = substr(texto, RSTART, RLENGTH)
        texto = substr(texto, RLENGTH + 1)
        if (!sub(/^, */, "", texto)) break
      }
    }
    function ler(linha,    decoracoes, resultado, chamada, texto, at, primeiro, ultimo, args, fim) {
      decoracoes = linha
      gsub(citado, "", decoracoes)
      # Com -ff, a thread encerrada no meio da chamada fecha o próprio arquivo
      # com "<unfinished ...>) = ?": não há resultado nem trace partido.
      if (decoracoes ~ /<unfinished \.\.\.>\) += \?[[:space:]]*$/) return
      if (decoracoes ~ /<unfinished \.\.\.>|resumed>/) return 2
      resultado = decoracoes
      gsub(/(AT_FDCWD|[0-9]+)<[^>]*>/, "", resultado)
      while (match(decoracoes, /AT_FDCWD<\/[^>]*>/)) {
        fim = RSTART + RLENGTH
        cwd = fd_base(substr(decoracoes, RSTART, RLENGTH))
        decoracoes = substr(decoracoes, fim)
      }
      if (!match(linha, /^[a-zA-Z0-9_]+\(/)) return
      chamada = substr(linha, 1, RLENGTH - 1)
      texto = substr(linha, RLENGTH + 1)
      if (chamada == "chdir" || chamada == "fchdir") {
        if (resultado ~ /\) += 0[[:space:]]*$/) {
          argumentos(texto, args)
          if (chamada == "chdir") cwd = caminho(args[1], cwd)
          else cwd = fd_base(args[1])
        }
        return
      }
      if (resultado !~ /\) += -1 (EROFS|EACCES)( \([^)]*\))?[[:space:]]*$/) return
      if (chamada !~ /^(open(at2?)?|creat|mkdir(at)?|mknod(at)?|unlink(at)?|rmdir|rename(at2?)?|link(at)?|symlink(at)?|truncate)$/) return
      argumentos(texto, args)
      at = chamada ~ /^(open|mkdir|mknod|unlink|rename|link|symlink)at2?$/
      if (chamada ~ /^open/ && args[at ? 3 : 2] !~ /(^|[=|])(O_WRONLY|O_RDWR|O_CREAT|O_TRUNC)([|, }]|$)/) return
      if (chamada ~ /^(link|symlink|rename)/) {
        if (chamada ~ /^rename/)
          classificar(chamada, args[at ? 2 : 1], at ? fd_base(args[1]) : cwd)
        ultimo = at ? (chamada == "symlinkat" ? 3 : 4) : 2
        classificar(chamada, args[ultimo], at ? fd_base(args[ultimo - 1]) : cwd)
      } else {
        primeiro = at ? 2 : 1
        classificar(chamada, args[primeiro], at ? fd_base(args[1]) : cwd)
      }
    }
    BEGIN {
      citado = "\"([^\"\\\\]|\\\\.)*\""
      isolado = "^" citado "$"
      token = "^(" citado "|(AT_FDCWD|[0-9]+)<[^>]*>|[^,)]+)"
      home = normalizar(ENVIRON["HOME"])
      while ((rc = (getline d < "dirs")) > 0) dirs[normalizar(d)] = 1
      if (rc < 0) exit 2
      close("dirs")
    }
    {
      cwd = ""
      while ((rc = (getline linha < $0)) > 0) {
        if (ler(linha) == 2) exit 3
      }
      if (rc < 0) exit 2
      close($0)
    }
    END {
      for (k in contagem) print k "\t" contagem[k]
    }'
)

analisar() {
  local dir="$1" f versao linhas status commit alerta credencial
  for f in dirs versao run; do
    [ -f "$dir/$f" ] && [ -r "$dir/$f" ] || recusar "Arquivo ausente ou ilegível: $f."
  done
  local -a traces
  shopt -s nullglob
  traces=("$dir"/tr.*)
  shopt -u nullglob
  [ "${#traces[@]}" -gt 0 ] || recusar 'Trace ausente: tr.*.'
  for f in "${traces[@]}"; do
    [ -f "$f" ] && [ -r "$f" ] || recusar 'Arquivo de trace ilegível.'
    [[ "${f##*/}" != *$'\n'* ]] || recusar 'Nome de arquivo de trace inválido.'
  done
  validar_dirs "$dir/dirs"
  versao="$(cat -- "$dir/versao")" || recusar 'Não foi possível ler versao.'
  # A versão sai sem a máscara numérica, então só passa no formato numérico.
  [[ -z "$versao" || "$versao" = ausente || "$versao" =~ ^[0-9]+(\.[0-9]+)+$ ]] ||
    recusar 'versao fora do formato numérico.'
  local resumo
  resumo="$(cat -- "$dir/run")" || recusar 'Não foi possível ler run.'
  linhas="$(contar "$dir" 2>/dev/null)" || {
    [ "$?" != 3 ] || recusar 'Trace partido: use strace com -ff.'
    recusar 'Não foi possível analisar o trace.'
  }
  printf 'versao\t%s\nlayout_version\t%s\n' "${versao:-ausente}" "$layout_version" |
    mascarar literal
  printf '%s\n' "$resumo" | mascarar
  if [ -n "$linhas" ]; then
    # Agrupa depois da máscara: chaves que ficam iguais somam a contagem.
    printf '%s\n' "$linhas" | mascarar chave |
      awk -F '\t' '{ n = $NF; sub(/\t[0-9]+$/, ""); soma[$0] += n }
        END { for (k in soma) print k "\t" soma[k] }' |
      LC_ALL=C sort | cut -f2-
  fi
  status='' commit='' alerta='' credencial=''
  local chave valor
  while IFS=$'\t' read -r chave valor; do
    case "$chave" in
      status) status="$valor" ;;
      commit) commit="$valor" ;;
      alerta) alerta="$valor" ;;
      credencial) credencial="$valor" ;;
    esac
  done <<< "$resumo"
  local -a motivos=()
  [ "$status" = finished ] || motivos+=("status: ${status:-ausente}")
  [ "$commit" = sim ] || motivos+=("commit: ${commit:-ausente}")
  [ "$alerta" = nao ] || motivos+=("alerta: ${alerta:-ausente}")
  [ "$credencial" = ok ] || motivos+=("credencial: ${credencial:-ausente}")
  if [ "${#motivos[@]}" -gt 0 ]; then
    printf '%s\n' "${motivos[@]}" | mascarar >&2
    return 4
  fi
  if [[ "$linhas" = [12]$'\t'* || "$linhas" = *$'\n'[12]$'\t'* ]]; then
    return 3
  fi
  if [ -n "$versao" ] && [ "$versao" != ausente ] && [ "$versao" != "$layout_version" ]; then
    printf 'atualize layout_version de %s para %s em adapters/%s.sh\n' \
      "$layout_version" "$versao" "$provider" | mascarar literal
  fi
}

modo_credencial() {
  [[ -f "$1" && ! -L "$1" ]] || { printf 'arquivo ausente ou não regular'; return; }
  [[ -s "$1" ]] || { printf 'arquivo vazio'; return; }
  stat -c %a -- "$1" 2>/dev/null || printf 'modo indisponível'
}

medir() {
  strace -ff -y --seccomp-bpf -qq -e trace=%file,fchdir -e signal=none true \
    </dev/null >/dev/null 2>&1 || recusar 'strace não conseguiu rastrear um processo.'
  # shellcheck source=lib/isolate.sh
  source "$root/lib/isolate.sh"
  local motivo
  motivo="$(isolate_check 2>&1)" || recusar "$motivo"

  local base dirs layout bin versao tipo path modo
  local status commit=nao alerta=nao credencial=ok
  local -a cred_paths=() cred_modos=()
  dirs="$("$meta" state_dirs)" || recusar 'Não foi possível obter os diretórios de estado.'
  [ -n "$dirs" ] && [ "$dirs" != '—' ] || recusar 'Adapter sem diretórios de estado.'
  layout="$("$meta" state_layout)" || recusar 'Não foi possível obter o layout.'
  [ -n "$layout" ] && [ "$layout" != '—' ] || recusar 'Adapter sem layout de estado.'
  bin="$("$meta" bin)" || recusar 'Não foi possível obter o executável do provider.'

  # Impede que variáveis Git herdadas apontem para o repositório do operador.
  local git_vars var
  git_vars="$(git rev-parse --local-env-vars 2>/dev/null)" || recusar 'Git indisponível.'
  while IFS= read -r var; do unset "$var"; done <<< "$git_vars"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  base="$(cd -- "${TMPDIR:-/tmp}" && pwd -P)" || recusar 'Diretório temporário inacessível.'
  if git -C "$base" rev-parse --git-dir >/dev/null 2>&1; then
    recusar 'O diretório temporário deve ficar fora de repositórios Git.'
  fi
  dir="$(mktemp -d -- "${base%/}/medicao-layout.XXXXXXXX")" || recusar 'Não foi possível criar o diretório privado.'
  repo="$dir/repo"
  # O DIR guarda metadados, traces e o repo descartável com os logs e o
  # estado da sessão, para diagnosticar um run que falhou.
  trap 'printf "diretorio\t%s\n" "$dir" | mascarar literal' EXIT

  printf '%s\n' "$dirs" > "$dir/dirs"
  validar_dirs "$dir/dirs"
  # shellcheck source=lib/provider-version.sh
  source "$root/lib/provider-version.sh"
  versao="$(provider_version_installed "$bin")"
  printf '%s\n' "${versao:-ausente}" > "$dir/versao"
  while IFS=$'\t' read -r tipo path; do
    [ "$tipo" = cred ] || continue
    cred_paths+=("$path")
    cred_modos+=("$(modo_credencial "$path")")
  done <<< "$layout"

  git init -q --template= "$repo"
  git -C "$repo" config user.email medicao@example.invalid
  git -C "$repo" config user.name 'Medição de layout'
  # A task começa pelo estado conferível. Só com o comando de escrita, o
  # verificador somente leitura do Codex recusou executá-lo e reprovou a fase.
  cat > "$repo/PHASES.md" <<'PLANO'
## Phase 1: Medição do layout
- [ ] O arquivo `ola.txt` existe na raiz do repositório e contém a linha `ola`. Crie-o pela ferramenta de shell com `printf 'ola\n' > ola.txt`.
PLANO
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm 'Base da medição'
  (
    cd -- "$repo"
    "$root/bin/loop-enginner" install
  ) >/dev/null 2>&1 || recusar 'Falha ao instalar no repositório descartável.'

  # Um ciclo, sem fallback ou rodada adicional de debug herdada do ambiente.
  (
    cd -- "$repo"
    unset LOOP_ENGINNER_HOOK
    export LOOP_ENGINNER_FALLBACK_CHAIN='' LOOP_ENGINNER_DEBUG_ROUNDS=0 LOOP_ENGINNER_VERIFY=always
    setsid -w timeout -k 10s 30m strace -ff -y --seccomp-bpf -qq \
      -e trace=%file,fchdir -e signal=none -o "$dir/tr" \
      "$root/bin/loop-enginner" run --isolate --no-supervise --engine "$provider" \
      --max-cycles 1 --test-cmd 'test -s ola.txt' PHASES.md
  ) </dev/null >/dev/null 2>&1 || true

  status=ausente
  if [ -f "$repo/.loop-enginner/state/run.tsv" ]; then
    status="$(awk -F '\t' '$1 == "META" && $2 == "status" {s = $3} END {print s}' \
      "$repo/.loop-enginner/state/run.tsv")"
  fi
  if [ "$(git -C "$repo" rev-list --count HEAD 2>/dev/null)" = 2 ]; then commit=sim; fi
  if [ -e "$repo/.loop-enginner/state/isolate.alert" ]; then alerta=sim; fi
  local i
  for i in "${!cred_paths[@]}"; do
    modo="$(modo_credencial "${cred_paths[i]}")"
    if [[ ! "$modo" =~ ^[0-7]+$ ]]; then
      credencial="$modo"
    elif [[ ! "${cred_modos[i]}" =~ ^[0-7]+$ ]]; then
      credencial="antes do run: ${cred_modos[i]}"
    elif [ "$modo" != "${cred_modos[i]}" ]; then
      credencial='modo alterado'
    fi
    [ "$credencial" = ok ] || break
  done
  printf 'status\t%s\ncommit\t%s\nalerta\t%s\ncredencial\t%s\n' \
    "${status:-ausente}" "$commit" "$alerta" "$credencial" > "$dir/run"
  analisar "$dir"
}

usuario="$(id -un 2>/dev/null)" || usuario=''
maquina="$(hostname 2>/dev/null)" || maquina=''
provider="${1:-}"
case "$#:${2:-}" in
  1:) command -v strace >/dev/null || recusar 'strace não está no PATH.' ;;
  3:--analisar) ;;
  *) recusar 'Uso: measure-layout.sh PROVIDER [--analisar DIR]' ;;
esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
[[ "$provider" =~ ^[a-z]+$ ]] && [ -f "$root/adapters/$provider.sh" ] ||
  recusar 'provider desconhecido ou inválido.'
[[ "${HOME:-}" = /* ]] && ascii "$HOME" || recusar 'HOME deve ser absoluta e em ASCII imprimível.'
# shellcheck source=/dev/null
source "$root/adapters/$provider.sh" 2>/dev/null || recusar 'Falha ao carregar adapter.'
meta="adapter_${provider}_meta"
layout_version="$("$meta" layout_version 2>/dev/null)" || recusar 'Falha ao consultar layout_version.'
layout_version="${layout_version:-ausente}"

if [ "$#" = 3 ]; then
  analisar "$3"
else
  medir
fi
