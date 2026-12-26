#!/usr/bin/env bash
# Leitura do evento de resultado de um log stream-json, sem depender de jq.

# Texto de uma string JSON a partir do primeiro caractere, ate a aspa que a fecha.
# shellcheck disable=SC2034  # tambem usado por lib/trace.sh
STREAM_AWK_DECODIFICA='
  function decodifica(s,    out, i, c) {
    out = ""
    while ((i = match(s, /["\\]/)) > 0) {
      out = out substr(s, 1, i - 1)
      if (substr(s, i, 1) == "\"") return out
      c = substr(s, i + 1, 1)
      s = substr(s, i + 2)
      if (c == "n") out = out "\n"
      else if (c == "t") out = out "\t"
      else if (c == "u") out = out "\\u"
      else if (c !~ /[rbf]/) out = out c
    }
    return out s
  }
'

# stream_result log|texto < stream
#   log    repassa o que nao e JSON e o evento de resultado, seguido do texto
#          dele decodificado; descarta os outros eventos (conteudo de arquivos).
#   texto  so o texto do ultimo evento de resultado.
stream_result() {
  awk -v modo="$1" "$STREAM_AWK_DECODIFICA"'
    !/^[{]/ { if (modo == "log") { print; fflush() } next }
    !/"type"[[:space:]]*:[[:space:]]*"result"/ { next }
    {
      texto = ""
      # Aspas sem escape so existem na chave: dentro de um valor seriam \".
      if (match($0, /"result"[[:space:]]*:[[:space:]]*"/))
        texto = decodifica(substr($0, RSTART + RLENGTH))
      if (modo != "log") next
      print
      # Linha do texto nunca comeca por "{": nao pode passar por evento.
      gsub(/\n[{]/, "\n {", texto); sub(/^[{]/, " {", texto)
      print texto; fflush()
    }
    END { if (modo != "log") print texto }
  '
}
