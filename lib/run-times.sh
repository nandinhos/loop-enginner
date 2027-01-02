#!/usr/bin/env bash
# run-times.sh — tempo de um run por etapa, a partir do diario da caixa-preta
# (lib/blackbox.sh). Carregado por report.sh e history.sh; so leitura.

# run_times <diario.tsv>: uma linha por fase, em segundos,
#   FASE  <n>  impl  correcao  teste  reteste  verificador  espera
# e a soma, que inclui a conferencia final (fora de qualquer fase):
#   TOTAL  —  impl  correcao  teste  reteste  verificador  espera  outros \
#     relogio  suites  abertas  commits  inicio  terminou  plano
# Correcao e reteste sao o que veio depois de um gate vermelho na mesma fase, em
# qualquer execucao; a suite repetida por instabilidade e a conferencia final tambem
# contam como reteste. relogio soma as execucoes: a pausa entre elas fica de fora.
# abertas conta sessao ou suite que morreu sem registrar o fim, cujo tempo so
# aparece ate o ultimo evento, em "outros". Sem execucao no diario, nao escreve nada.
run_times() {
  [ -f "$1" ] && [ ! -L "$1" ] || return 0
  LC_ALL=C awk -F '\t' '
    function soma(tipo, seg) {
      if (seg < 0) seg = 0
      T[fase, tipo] += seg; G[tipo] += seg
    }
    function fecha_abertas() {
      if (sessao != "") abertas++
      if (suite) abertas++
      sessao = ""; suite = 0; repete = 0
    }
    function inteiro(x) { return sprintf("%d", x + 0.5) }
    NF < 8 || $2 != "loop" || $3 == "—" || $1 !~ /^[0-9]+([.][0-9]+)?$/ { next }
    {
      t = $1 + 0; fase = $4
      if ($3 != exec) {
        fecha_abertas()
        relogio += fim - ini; exec = $3; ini = t; execucoes++; terminou = 0
        if (execucoes == 1) inicio = t
      }
      fim = t
      if (fase ~ /^[0-9]+$/ && !(fase in vista)) { vista[fase] = 1; ordem[++nf] = fase }
    }
    $6 == "execucao_inicio" && match($7, / · plano [^ ]+/) {
      plano = substr($7, RSTART, RLENGTH); sub(/^.* plano /, "", plano); sub(/@sha256:.*/, "", plano)
    }
    $6 == "execucao_fim" { terminou = 1 }
    $6 == "sessao_inicio" { sessao = $7; sub(/ .*/, "", sessao); ts = t }
    $6 == "sessao_fim" && sessao != "" {
      if (sessao == "verify") soma("verif", t - ts)
      else if (fase in vermelha) soma("corr", t - ts)
      else soma("impl", t - ts)
      sessao = ""
    }
    $6 == "log" && $7 ~ /^Gate 2 — rodando a suite do projeto/ { suite = 1; tg = t }
    $6 == "log" && $7 ~ /^Conferencia final — houve fase/ { suite = 1; tg = t; repete = 1 }
    $6 == "gate2_repeticao" { repete = 1 }
    $6 == "gate2_fim" && suite {
      suites++
      if (repete || (fase in vermelha)) soma("rete", t - tg); else soma("teste", t - tg)
      suite = 0; repete = 0
    }
    $6 == "gate" && $7 ~ /^G[0-3] fail$/ { vermelha[fase] = 1 }
    $6 == "historico:limit_wait" && $7 ~ /^[0-9]+$/ { soma("espera", $7) }
    $6 == "historico:phase_commit" { commits++ }
    END {
      if (!execucoes) exit
      fecha_abertas()
      relogio += fim - ini
      n = split("impl corr teste rete verif espera", tipos, " ")
      for (i = 1; i <= nf; i++) {
        linha = "FASE\t" ordem[i]
        for (j = 1; j <= n; j++) linha = linha "\t" inteiro(T[ordem[i], tipos[j]])
        print linha
      }
      linha = "TOTAL\t—"; usado = 0
      for (j = 1; j <= n; j++) { linha = linha "\t" inteiro(G[tipos[j]]); usado += inteiro(G[tipos[j]]) }
      outros = inteiro(relogio) - usado; if (outros < 0) outros = 0
      print linha "\t" outros "\t" inteiro(relogio) "\t" suites + 0 "\t" abertas + 0 "\t" commits + 0 \
        "\t" inteiro(inicio) "\t" terminou "\t" (plano == "" ? "—" : plano)
    }
  ' "$1"
}

run_pct() { # <parte> <todo> -> inteiro, arredondado
  [ "$2" -gt 0 ] || { printf 0; return 0; }
  printf '%d' $((($1 * 200 + $2) / ($2 * 2)))
}
