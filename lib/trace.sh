#!/usr/bin/env bash
# trace.sh — monta a rota completa de um run (caixa-preta) a partir do diario
# (lib/blackbox.sh), dos logs das sessoes, do historico e do git. O que nao tiver
# registro sai como lacuna, nunca omitido. Nao muda nada fora da pasta do run.
set -euo pipefail

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/stream-result.sh
source "$LIB/stream-result.sh"

ALVO="." RUN="" SO_SALVA=false IMPRIME=false
SILENCIO="${LOOP_ENGINNER_TRACE_SILENCE:-900}"
erro() { printf 'loop-enginner trace: %s\n' "$*" >&2; exit 1; }
while [ "$#" -gt 0 ]; do
  case "$1" in
    --target|--run) [ "$#" -ge 2 ] || erro "$1 exige um valor"
      if [ "$1" = --run ]; then RUN="$2"; else ALVO="$2"; fi; shift 2 ;;
    --target=*) ALVO="${1#*=}"; shift ;;
    --run=*) RUN="${1#*=}"; shift ;;
    --save-only) SO_SALVA=true; shift ;;
    --md) IMPRIME=true; shift ;;
    -h|--help)
      cat <<'EOF'
Uso: loop-enginner trace [--target DIR] [--run RUN] [--md] [--save-only]
Monta a rota completa do run: fase, ciclo, sessao, ferramentas, gates, erros,
tratamento e commit. Grava CAIXA-PRETA.md, a copia do estado e os hashes em
.loop-enginner/logs/<run>/. Sem --run, usa o ultimo.
EOF
      exit 0 ;;
    *) erro "opcao desconhecida: $1" ;;
  esac
done
[[ "$SILENCIO" =~ ^[0-9]+$ ]] || erro "LOOP_ENGINNER_TRACE_SILENCE invalido: $SILENCIO"

cd -P -- "$ALVO" 2> /dev/null || erro "diretorio inacessivel: $ALVO"
while [ ! -d .loop-enginner ] && [ "$PWD" != / ]; do cd ..; done
ESTADO=.loop-enginner/state
[ -d "$ESTADO" ] || erro "sem estado de run em $PWD"
# Sob --isolate, ou com alerta pendente, a sessao pode ter plantado config de git:
# como o report.sh, nenhum git roda aqui fora.
GIT_OK=true
dir="$PWD"
while :; do
  if [ -e "$dir/.loop-enginner/state/isolate.alert" ] || [ -L "$dir/.loop-enginner/state/isolate.alert" ]; then GIT_OK=false; fi
  # Pasta aninhada em outro alvo do loop pode ter sido plantada por uma sessao
  # isolada, mesmo que o ultimo run de la nao seja isolado: sem git. Se for, recusa.
  if [ "$dir" != "$PWD" ] && [ -d "$dir/.loop-enginner/state" ]; then GIT_OK=false; fi
  if [ "$dir" != "$PWD" ] && grep -qsE $'^META\tisolate\tbwrap$' "$dir/.loop-enginner/state/run.tsv"; then
    erro "$PWD fica dentro do run isolado de $dir; use --target $dir"
  fi
  [ -n "$dir" ] && [ "$dir" != / ] || break
  dir="${dir%/*}"
done
meta() { awk -F'\t' -v k="$1" '$1 == "META" && $2 == k { v = $3 } END { print v }' "$ESTADO/run.tsv" 2> /dev/null; }
[ "$(meta isolate)" != bwrap ] || GIT_OK=false
ULTIMO="$(meta logical_run)"
[ -n "$RUN" ] || RUN="$ULTIMO"
[[ "$RUN" =~ ^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$ ]] || erro "nenhum run encontrado"
RAIZ=".loop-enginner/logs/$RUN"
[ -d "$RAIZ" ] || erro "sem logs do run $RUN"
DIARIO="$RAIZ/diario.tsv"
# Nenhum link nas pastas de trabalho, nem nos arquivos lidos ou gravados: um
# link plantado levaria a leitura ou a escrita para fora do alvo.
for p in .loop-enginner "$ESTADO" .loop-enginner/logs "$RAIZ" "$RAIZ/estado" .loop-enginner/lessons.tsv; do
  [ ! -L "$p" ] || erro "$p e um link simbolico; recusado"
done
link="$(find "$ESTADO" "$RAIZ" -maxdepth 2 -type l ! -name isolate.alert -print -quit)"
[ -z "$link" ] || erro "$link e um link simbolico; recusado"
git_seguro() { GIT_NO_LAZY_FETCH=1 git -c safe.bareRepository=explicit "$@"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
EV="$TMP/eventos" # epoch  execucao  fase  ciclo  tipo  detalhe  arquivo
: > "$EV"
novo() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$@" >> "$EV"; }

# 1. Diario; ou, em run anterior a ele, historico e arquivos.
if [ -s "$DIARIO" ]; then
  awk -F'\t' 'BEGIN { OFS = "\t" } NF == 8 {
    if ($6 ~ /^historico:/ && $6 !~ /:(phase_commit|limit_wait|phase_stopped)$/) next
    print $1, $3, $4, $5, $6, ($2 == "supervisor" ? "[supervisor] " : "") $7, $8
  }' "$DIARIO" >> "$EV"
elif [ -f "$ESTADO/history.tsv" ]; then
  awk -F'\t' -v run="$RUN" 'BEGIN { OFS = "\t" } $6 == run && $2 != "phase_already_done" {
    print $1, $7, $3, "—", ($2 ~ /^phase_(commit|stopped)$|^limit_wait$/ ? "historico:" : "") $2, $4, "—"
  }' "$ESTADO/history.tsv" >> "$EV"
fi

# 2. Passos de cada sessao (texto e ferramentas) nos streams JSON. As aspas sem
#    escape so existem na estrutura: dentro de um valor elas viriam como \".
AWK_PASSOS="$STREAM_AWK_DECODIFICA"'
  function valor(s, chave) {
    return match(s, "\"" chave "\"[[:space:]]*:[[:space:]]*\"") ? decodifica(substr(s, RSTART + RLENGTH)) : ""
  }
  function limpa(s) { gsub(/[\t\r\n]+/, " ", s); return length(s) > 300 ? substr(s, 1, 300) "…" : s }
  function hora(s,    t, ms) {
    t = valor(s, "timestamp"); if (t == "") return ultimo
    ms = match(t, /\.[0-9]+/) ? substr(t, RSTART, 4) : ""
    gsub(/[-T:Z]/, " ", t); sub(/\..*/, "", t)
    ultimo = mktime(t) ms; return ultimo
  }
  function sai(tipo, texto) { n++; printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", h, exec, fase, ciclo, tipo, limpa(texto), arq }
  !/^[{]/ { next }
  /"type":"assistant"/ {
    h = hora($0); resto = $0
    if (match(resto, /"type":"text","text":"/)) sai("agente", decodifica(substr(resto, RSTART + RLENGTH)))
    while (match(resto, /"type":"tool_use"/)) {
      resto = substr(resto, RSTART + RLENGTH)
      nome = valor(resto, "name"); id = valor(resto, "id"); d = ""
      if (match(resto, /"input":[{]/)) {
        ent = substr(resto, RSTART + RLENGTH)
        d = valor(ent, "command"); if (d == "") d = valor(ent, "file_path")
        if (d == "") d = valor(ent, "pattern"); if (d == "") d = valor(ent, "description")
        if (d == "") { d = ent; sub(/[}].*/, "", d) }
      }
      if (id != "") uso[id] = nome
      sai("ferramenta", nome ": " d)
    }
    next
  }
  /"type":"user"/ && /"is_error":true/ {
    h = hora($0); resto = $0
    if (match(resto, /"type":"tool_result"/)) {
      id = valor(resto, "tool_use_id")
      sai("ferramenta_erro", uso[id] ": " (match(resto, /"content":"/) ? decodifica(substr(resto, RSTART + RLENGTH)) : "erro"))
    }
    next
  }
  /"type":"result"/ {
    if (match($0, /"total_cost_usd":[0-9.eE+-]+/)) custo = substr($0, RSTART + 17, RLENGTH - 17)
  }
  END { if (custo != "" && n) { h = ultimo; sai("custo", "US$ " custo) } }
'
passos() { # arquivo execucao fase ciclo
  TZ=UTC LC_ALL=C awk -v exec="$2" -v fase="$3" -v ciclo="$4" -v arq="$1" "$AWK_PASSOS" "$1" > "$TMP/passos"
  cat "$TMP/passos" >> "$EV"
  [ -s "$TMP/passos" ]
}
ultima() { stat -c %Y "$1"; }
registrado() { [ ! -s "$DIARIO" ] || cut -f8 "$DIARIO" | grep -qxF -- "$1"; }
while IFS= read -r -d '' f; do
  nome="${f##*/}" exec="${f%/*}" exec="${exec##*/}"
  [[ "$nome" =~ ^phase-0*([0-9]+)\.(cycle|verify|test)-([0-9]+)(\.[a-zA-Z0-9.-]+)?$ ]] || continue
  fase="${BASH_REMATCH[1]}" tipo="${BASH_REMATCH[2]}" ciclo="${BASH_REMATCH[3]}" resto="${BASH_REMATCH[4]}"
  case "$tipo$resto" in
    cycle*.log)
      passos "$f" "$exec" "$fase" "$ciclo" ||
        novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" lacuna "sessão sem passos com horário (provider sem stream JSON): leia o log" "$f"
      case "$resto" in .log) registrado "$f" ||
        novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" lacuna "log de sessão sem registro no diário" "$f" ;; esac ;;
    verify.stream.jsonl | verify.tentativa-1.stream.jsonl) passos "$f" "$exec" "$fase" "$ciclo" || true ;;
    verify.log)
      registrado "$f" || novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" lacuna "log do verificador sem registro no diário" "$f"
      [ -s "${f%.log}.stream.jsonl" ] ||
        novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" lacuna "sem o que o verificador leu: só o veredito ficou" "$f"
      if [ ! -s "$DIARIO" ]; then
        falta="$(grep -E '^[[:space:]]*TASK [0-9]+:[[:space:]]*INCOMPLETE' "$f" | head -n 3 | tr '\n' ' ' || true)"
        feitas="$(grep -cE '^[[:space:]]*TASK [0-9]+:[[:space:]]*DONE' "$f" || true)"
        novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" gate "G3: $feitas DONE${falta:+, com pendência} (lido do arquivo)" "$f"
        [ -z "$falta" ] || novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" causa "gate 3 (lido do arquivo): ${falta:0:300}" "$f"
      fi ;;
    test.log)
      registrado "$f" || novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" lacuna "log do gate 2 sem registro no diário" "$f"
      if [ ! -s "$DIARIO" ]; then
        rc="$(sed -n 's/^LOOP-ENGINNER-GATE2 exit=//p' "$f" | tail -n 1)"
        novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" gate "G2: saída ${rc:-?} (lido do arquivo)" "$f"
        [ "${rc:-0}" = 0 ] || novo "$(ultima "$f")" "$exec" "$fase" "$ciclo" causa "gate 2 (lido do arquivo): saída $rc" "$f"
      fi ;;
  esac
done < <(find "$RAIZ" -mindepth 2 -maxdepth 2 -type f \( -name '*.log' -o -name '*.jsonl' \) -print0 | sort -z)

# 3. Commits: todo commit entre o inicio do run e a ultima fase commitada.
INICIO=""
[ "$RUN" != "$ULTIMO" ] || INICIO="$(meta start_head)"
[ -n "$INICIO" ] || INICIO="$(awk -F'\t' '$6 == "execucao_inicio" { if (match($7, /HEAD [0-9a-f]+/)) { print substr($7, RSTART + 5, RLENGTH - 5); exit } }' "$DIARIO" 2> /dev/null || true)"
awk -F'\t' '$5 == "historico:phase_commit" { split($6, p, "|"); print p[1] }' "$EV" > "$TMP/commits"
FIM="$(tail -n 1 "$TMP/commits")"
[[ "$FIM" =~ ^[0-9a-f]{7,64}$ && "$INICIO" =~ ^[0-9a-f]{7,64}$ ]] || INICIO=""
AGORA="$(awk -F'\t' '$1 > m { m = $1 } END { printf "%d", m }' "$EV")"
if [ -n "$FIM" ] && ! $GIT_OK; then
  novo "$AGORA" "—" "—" "—" lacuna "lista de commits não conferida: run isolado, alerta de isolamento ou pasta dentro de outro alvo do loop, e o git não roda fora do sandbox" "—"
elif [ -n "$FIM" ] && [ -n "$INICIO" ] && git_seguro rev-parse -q --verify "$FIM^{commit}" > /dev/null 2>&1 &&
   git_seguro rev-parse -q --verify "$INICIO^{commit}" > /dev/null 2>&1; then
  while read -r sha quando assunto; do
    while read -r c; do case "$sha" in "$c"*) continue 2 ;; esac; done < "$TMP/commits"
    novo "$quando" "—" "—" "—" lacuna "commit ${sha:0:8} entre as fases, sem registro do loop: $assunto" "—"
  done < <(git_seguro log --no-show-signature --format='%H %ct %s' "$INICIO..$FIM")
elif [ -n "$FIM" ]; then
  novo "$AGORA" "—" "—" "—" lacuna "commits do run não encontrados neste repositório: a lista não foi conferida" "—"
fi
[ -s "$DIARIO" ] || novo "$(awk -F'\t' 'NR == 1 || $1 < m { m = $1 } END { printf "%d", m }' "$EV")" "—" "—" "—" lacuna \
  "run sem diário (anterior à caixa-preta): gates e causas foram lidos dos arquivos; horários de início, narração e retomadas não existem" "—"

# 4. Rota.
SAIDA="$RAIZ/CAIXA-PRETA.md"
LC_ALL=C sort -s -t "$(printf '\t')" -k1,1n "$EV" > "$TMP/ordem"
awk -F'\t' -v run="$RUN" -v raiz="$RAIZ/" -v silencio="$SILENCIO" -v projeto="${PWD##*/}" '
  # Texto de sessao nao e confiavel: sem HTML, link, imagem nem escape de terminal.
  function md(s) {
    gsub(/[[:cntrl:]]/, " ", s); gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s)
    gsub(/\\/, "\\&#92;", s); gsub(/[|]/, "\\|", s); gsub(/\[/, "\\&#91;", s); gsub(/\]/, "\\&#93;", s)
    gsub(/`/, "\\&#96;", s); gsub(/[*]/, "\\&#42;", s); gsub(/:\/\//, "\\&#58;//", s); gsub(/www[.]/, "www\\&#46;", s)
    return s
  }
  function quando(t) { return strftime("%d/%m %H:%M:%S", int(t)) }
  function dur(s) { s = int(s); return s >= 3600 ? int(s/3600) "h " int(s%3600/60) "min" : s >= 60 ? int(s/60) "min " s%60 "s" : s "s" }
  function elo(a) { if (a == "—" || a == "") return "—"; sub(raiz, "", a); b = a; sub(/.*\//, "", b); return "[" b "](" a ")" }
  function falta(t, onde, texto) { nl++; lac[nl] = "| " quando(t) " | " onde " | " md(texto) " |" }
  function onde(i) { return (F[i] == "—" || F[i] == "" ? "run" : "fase " F[i] (C[i] == "—" || C[i] == "" ? "" : ", ciclo " C[i])) }
  function nome(t) {
    if (t == "execucao_inicio") return "▶ execução começou"; if (t == "execucao_fim") return "■ execução terminou"
    if (t == "sessao_inicio") return "sessão começou"; if (t == "sessao_fim") return "sessão terminou"
    if (t == "gate2_fim") return "suíte do gate 2 terminou"; if (t == "gate2_repeticao") return "↻ gate 2 repetido"
    if (t == "gate3_repeticao") return "↻ verificador repetido"
    if (t == "gate2_instavel") return "⚠ gate 2 instável"; if (t == "causa") return "✗ causa"
    if (t == "cycle_start") return "↻ ciclo de correção"; if (t == "debug_start") return "⚒ rodada de debug"
    if (t == "provider_fallback") return "⇄ troca de provider"; if (t == "limit_wait") return "⏸ espera por cota"
    if (t == "supervisor_retry") return "↻ retomada automática"; if (t == "parada_humana") return "✋ parada para humano"
    if (t == "historico:phase_commit") return "✓ commit"; if (t == "historico:limit_wait") return "espera por cota (segundos)"
    if (t == "historico:phase_stopped") return "tentativa parada (segundos)"
    if (t == "log") return "loop"; if (t == "comando_de_teste") return "comando de teste"
    return t
  }
  # O que veio depois do erro i, na mesma fase.
  function tratou(i,    j, t) {
    for (j = i + 1; j <= NR; j++) {
      t = T[j]
      if (t == "parada_humana") return "parou para humano: " D[j]
      if (t == "supervisor_retry") return D[j]
      if (t == "execucao_inicio") return "nova execução (retomada)"
      if (F[j] != F[i]) continue
      if (t == "debug_start") return "debug sistemático: " D[j]
      if (t == "cycle_start") return "sessão nova de correção: " D[j]
      if (t == "provider_fallback") return "troca de provider: " D[j]
      if (t == "sessao_inicio" || ((t == "ferramenta" || t == "agente") && C[j] + 0 > C[i] + 0)) return "sessão nova (ciclo " C[j] ")"
      if (t == "phase_failed") falhou = D[j]
    }
    return falhou != "" ? falhou : "sem tratamento registrado"
  }
  function desfecho(i,    j, p) {
    for (j = i + 1; j <= NR; j++) if (F[j] == F[i] && T[j] == "historico:phase_commit") { split(D[j], p, "|"); return "resolvido, commit " p[1] }
    for (j = i + 1; j <= NR; j++) if (F[j] == F[i] && T[j] == "phase_done") return "resolvido"
    return "não resolvido neste run"
  }
  # Vazio, um nome so vira lista se nascer lista.
  BEGIN { split("", com); split("", tem); split("", lac); split("", aberta); split("", sabe); split("", maxc); split("", temcausa) }
  {
    if ($3 !~ /^[0-9]+$/) $3 = "—"
    if ($4 !~ /^[0-9]+$/) $4 = "—"
    if ($5 !~ /^[a-z0-9_:]+$/) $5 = "evento_invalido"
    if ($7 !~ /^[a-zA-Z0-9._\/-]+$/ || $7 ~ /[.][.]/) $7 = "—"
    if ($5 == "historico:phase_commit" && $6 !~ /^[0-9a-f]+[|]/) $6 = "?|" $6
    H[NR] = $1 + 0; X[NR] = md($2); F[NR] = $3; C[NR] = $4; T[NR] = $5; D[NR] = $6; A[NR] = $7; cont[$5]++
  }
  END {
    ini = H[1]; fim = H[NR]
    for (i = 1; i <= NR; i++) {
      t = T[i]
      if (t == "lacuna") falta(H[i], onde(i), D[i] (A[i] == "—" ? "" : " (" A[i] ")"))
      if (i > 1 && H[i] - H[i-1] > silencio) falta(H[i-1], onde(i), "silêncio de " dur(H[i] - H[i-1]) ", até " quando(H[i]) ": nada registrado nesse intervalo")
      if (t == "execucao_inicio") { ex++; aberta[X[i]] = H[i] }
      if (t == "execucao_fim") delete aberta[X[i]]
      if (t == "sessao_inicio") { ses++; sabe[A[i]] = i }
      if (t == "sessao_fim") delete sabe[A[i]]
      if (t == "custo") { split(D[i], q, " "); gasto += q[2] }
      if (t == "causa") temcausa[X[i], F[i], C[i]] = 1
      if (t == "gate" && D[i] ~ / pass$/) verde++
      if (t == "gate" && D[i] ~ / fail$/) vermelho++
      if (C[i] ~ /^[0-9]+$/ && !((X[i], F[i], C[i]) in visto)) { visto[X[i], F[i], C[i]] = H[i]; if (C[i] > maxc[X[i], F[i]]) maxc[X[i], F[i]] = C[i] }
      if (F[i] ~ /^[0-9]+$/ && !(F[i] in tem)) { tem[F[i]] = 1; ordem[++nf] = F[i]; de[F[i]] = H[i] }
      if (F[i] in tem) ate[F[i]] = H[i]
      if (t == "phase_start") { titulo[F[i]] = D[i]; sub(/^\[[^]]*\] /, "", titulo[F[i]]) }
      if (t == "historico:phase_commit") { split(D[i], p, "|"); com[F[i]] = p[1]; if (titulo[F[i]] == "") { titulo[F[i]] = p[2]; sub(/^feat[(][^)]*[)]: /, "", titulo[F[i]]) } }
    }
    for (e in aberta) falta(aberta[e], "run", "execução " e " não registrou o fim: morta por KILL ou ainda em curso")
    for (a in sabe) falta(H[sabe[a]], onde(sabe[a]), "sessão sem fim registrado (" a ")")
    for (k in maxc) { split(k, p, SUBSEP); for (c = 1; c < maxc[k]; c++) if (!((p[1], p[2], c) in temcausa)) falta(visto[p[1], p[2], c], "fase " p[2] ", ciclo " c, "ciclo seguido de outro sem causa registrada") }

    print "# Caixa-preta — " md(projeto) "\n"
    print "Run `" run "`, de " quando(ini) " a " quando(fim) " (" dur(fim - ini) ").\n"
    print "| Medida | Valor |\n|---|---|"
    print "| Fases com commit / vistas | " length(com) " / " nf " |"
    print "| Execuções do loop / sessões registradas | " ex + 0 " / " ses + 0 " |"
    print "| Chamadas de ferramenta / com erro | " cont["ferramenta"] + 0 " / " cont["ferramenta_erro"] + 0 " |"
    print "| Gates verdes / vermelhos | " verde + 0 " / " vermelho + 0 " |"
    print "| Erros de gate com causa | " cont["causa"] + 0 " |"
    print "| Rodadas de debug / trocas de provider / retomadas | " cont["debug_start"] + 0 " / " cont["provider_fallback"] + 0 " / " cont["supervisor_retry"] + 0 " |"
    print "| Paradas para humano | " cont["parada_humana"] + 0 " |"
    printf "| Custo visto nos streams | US$ %.4f |\n", gasto
    print "| Lacunas | " nl + 0 " |"

    print "\n## Erros e como foram tratados\n"
    for (i = 1; i <= NR; i++) if (T[i] ~ /^(causa|provider_fallback|limit_wait|supervisor_retry|parada_humana|isolate_alert|gate2_instavel)$/) {
      if (!cab++) print "| Hora | Onde | O que aconteceu | Tratamento | Desfecho | Evidência |\n|---|---|---|---|---|---|"
      falhou = ""
      trato = T[i] == "causa" ? tratou(i) : T[i] == "parada_humana" ? "decisão do humano" : nome(T[i])
      print "| " quando(H[i]) " | " onde(i) " | " md(D[i]) " | " md(trato) " | " (T[i] == "parada_humana" || F[i] !~ /^[0-9]+$/ ? "—" : desfecho(i)) " | " elo(A[i]) " |"
    }
    if (!cab) print "Nenhum erro de gate, troca de provider, espera, retomada ou parada."

    print "\n## Lacunas\n"
    if (nl) { print "| Hora | Onde | O que falta |\n|---|---|---|"; for (i = 1; i <= nl; i++) print lac[i] }
    else print "Nenhuma: todo log, sessão e commit do run tem registro."

    print "\n## Rota\n\n### Antes da primeira fase e entre fases\n"
    print "| Hora | Passo | Detalhe | Evidência |\n|---|---|---|---|"
    for (i = 1; i <= NR; i++) if (!(F[i] in tem) && T[i] != "lacuna") print "| " quando(H[i]) " | " nome(T[i]) " | " md(D[i]) " | " elo(A[i]) " |"
    for (n = 1; n <= nf; n++) {
      f = ordem[n]
      print "\n### Fase " f (titulo[f] == "" ? "" : ": " md(titulo[f])) "\n"
      print (com[f] == "" ? "Sem commit." : "Commit " com[f] ".") " De " quando(de[f]) " a " quando(ate[f]) " (" dur(ate[f] - de[f]) ").\n"
      print "| Hora | Ciclo | Passo | Detalhe | Evidência |\n|---|---|---|---|---|"
      for (i = 1; i <= NR; i++) if (F[i] == f && T[i] != "lacuna")
        print "| " quando(H[i]) " | " C[i] " | " nome(T[i]) " | " md(D[i]) " | " (T[i] ~ /^(ferramenta|ferramenta_erro|agente|custo)$/ ? "" : elo(A[i])) " |"
    }
  }
' "$TMP/ordem" > "$TMP/md"

{
  cat "$TMP/md"
  printf '\n## Capturas de tela\n\n'
  achou=0
  while IFS= read -r -d '' f; do
    achou=1
    [[ "$f" =~ ^[a-zA-Z0-9._/-]+$ ]] || { printf -- '- captura com nome fora do padrão, não listada\n'; continue; }
    printf -- '- [%s](%s)\n' "${f#"$RAIZ"/}" "${f#"$RAIZ"/}"; done \
    < <(find "$RAIZ" -path '*.evidencias/*' -name '*.png' -print0 | sort -z)
  [ "$achou" = 1 ] || printf 'Nenhuma.\n'
  printf '\nConferir a integridade: `cd %s && sha256sum -c SHA256SUMS`\n' "$RAIZ"
} > "$SAIDA"

# 5. Copia do estado (o proximo run o reescreve) e hashes da pasta inteira.
if [ "$RUN" = "$ULTIMO" ]; then
  mkdir -p "$RAIZ/estado"
  for f in run.tsv history.tsv recovery.tsv session.tsv lessons.tsv report.md; do
    [ ! -f "$ESTADO/$f" ] || cp "$ESTADO/$f" "$RAIZ/estado/$f"
  done
  [ ! -f .loop-enginner/lessons.tsv ] || cp .loop-enginner/lessons.tsv "$RAIZ/estado/lessons.tsv"
fi
(cd "$RAIZ" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > "$TMP/soma" && cp "$TMP/soma" SHA256SUMS)

if $IMPRIME; then cat "$SAIDA"
elif $SO_SALVA; then printf 'Caixa-preta: %s\n' "$SAIDA"
else sed -n '1,/^## Rota/p' "$SAIDA" | sed '$d'; printf 'Rota completa: %s\n' "$SAIDA"; fi
