# Plano v0.13.2 — debug com engine real e layout remedido

Roteiro do operador para a próxima sessão. O [HANDOFF](HANDOFF.md) aponta
para cá; terminado o plano, este arquivo vai para `docs/arquivo/`.

## Autorização do humano (palavras dele, 2026-12-09)

"pegar um projeto real, testar o debugging sistematico (pode ser o projeto
'spadaer') e depois de remedir os que faltam, autorizado usar cotas, vamos
finalizar com louvor" e "terminar o projeto para aplicar em projetos reais".

- Cota: autorizada para as etapas A e B, dentro dos orçamentos abaixo.
- Publicação (push, `main`, tag): confirmar com o humano numa linha na
  etapa C, antes do push.

## Fatos conferidos em 2026-12-09 (sem cota)

- A rodada abre só quando todos os ciclos da fase ficam vermelhos
  (`lib/loop.sh`, laço de ciclos e rodadas), e `--max-cycles` tem que ser
  pelo menos 1. Com `--max-cycles 1 --debug-rounds 1`, um ciclo vermelho
  abre a rodada 1/1.
- O prompt de implementação mostra o comando do gate 2 ("Rode a suite
  SEMPRE com"). Um teste "escondido" no gate 2 não fica escondido: o engine
  roda o comando no ciclo 1 e corrige ali. O único gate que a sessão de
  implementação não roda sozinha é o 3 (verificador).
- Um gate cuja falha não depende do código (por exemplo, um que olha
  `LOOP_ENGINNER_PHASE_ATTEMPT`) está proibido: a rodada caçaria um defeito
  que não existe e registraria uma lição sem sentido.
- `lessons_extract` (`lib/lessons.sh`) fica com a última ocorrência de cada
  campo. Num transcript do Codex com o prompt ecoado, um rascunho no
  raciocínio, uma saída de comando e as cinco linhas no bloco do agente
  (com e sem a repetição depois do rodapé), ele devolveu a lição certa.
  Risco residual: se o agente só escrever as linhas no raciocínio, o
  rascunho vira a lição.
- O vigia de inatividade do provider só liga com cadeia de fallback de 2 ou
  mais providers, ou com `LOOP_ENGINNER_*_INACTIVITY_TIMEOUT` definido.
  Rodar com `LOOP_ENGINNER_FALLBACK_CHAIN=''` e sem essas variáveis, para
  que uma suíte lenta não simule o gatilho.
- `spadaer`: Laravel 12, Livewire 4, PHPUnit 11, Sail com MySQL 8 no
  Docker (`DB_HOST=mysql`, banco `testing`). Os testes de
  `tests/Unit/Services` usam banco, então o gate 2 roda pelo Sail
  (`detect_sail`). Como o `--isolate` recusa Sail, o run é sem isolamento.
  As portas padrão são `APP_PORT` 8902, `VITE_PORT` 5902 e
  `FORWARD_DB_PORT` 3902, e o volume é `sail-mysql`.
- **Defeito real escolhido, sem plantar nada.** A coluna `boxes.number` é
  `unique` (migration `create_boxes_table`), mas `StoreBoxRequest` valida
  só o número base. `BoxService::createBatch` gera `CX-002`, `CX-003`…
  sem conferir se eles já existem. Se um deles existir, `Box::create`
  estoura a unicidade dentro da transação. `BoxController::store` captura
  `Throwable`, registra no log e devolve um erro genérico, e o lote inteiro
  falha sem dizer qual número colidiu.
  - A leitura fica aberta: pular os números ocupados ou recusar o lote? A
    leitura conservadora, que o protocolo da rodada manda adotar, é recusar
    o lote inteiro com um erro de validação que cite os números em
    conflito, sem criar nenhuma caixa.

## A. Rodada de Debug Sistemático com engine real

**A1. Clone descartável (nunca o repositório do usuário).**
- `git clone ~/projects/spadaer ~/projects/le-debug-spadaer`, depois
  `git -C ~/projects/le-debug-spadaer remote remove origin`.
- Copiar `vendor/` com `cp -a` e o `.env` com `cp` (nunca imprimir o
  `.env`).
- No `.env` do clone, trocar só as chaves `APP_PORT=8912`,
  `VITE_PORT=5912`, `FORWARD_DB_PORT=3912` e `COMPOSE_PROJECT_NAME=le-debug-spadaer`.
  Fazer com `sed` sobre essas chaves, sem exibir o arquivo.
- Antes, guardar a linha de base do original: `git status --porcelain`,
  branch, `docker volume ls` e `docker ps`.
- No clone: `vendor/bin/sail up -d`, esperar o MySQL ficar saudável, depois
  `time vendor/bin/sail test`. A linha de base tem que ficar verde; anotar
  o tempo.

**A2. Fase do plano no clone** (`PHASES.md`, uma fase, tasks pelo estado
conferível; ver o [guia](GUIA-USO-PORTATIL.md)):

```
## Phase 1: Lote de caixas sem colisão de número
- [ ] Pedir um lote cujos números gerados incluam um número de caixa já existente não termina em erro genérico: o usuário vê qual número está em conflito.
- [ ] Depois de um pedido de lote com conflito, a quantidade de caixas no banco é a mesma de antes do pedido.
- [ ] Um teste automatizado cobre o lote com conflito e o lote sem conflito, e a suíte do projeto passa.
```

Se o engine escolher pular os números ocupados, a segunda task fica
vermelha no gate 3. Nada garante que o ciclo 1 falhe; por isso o orçamento
e a escada de modelos abaixo vêm registrados antes.

**A3. Run (orçamento: até 3 runs, cada um num clone novo ou resetado para
o commit de base).**
- Comum aos três:

  ```
  loop-enginner install
  LOOP_ENGINNER_FALLBACK_CHAIN='' loop-enginner run --engine <p> \
    --max-cycles 1 --debug-rounds 1 PHASES.md
  ```

  Sem `--test-cmd`, o Sail é detectado. Entregar ao humano o comando do
  painel:
  `until [ -d ~/projects/le-debug-spadaer/.loop-enginner/state ]; do sleep 2; done; loop-enginner watch ~/projects/le-debug-spadaer`
- Run 1: `--engine codex`, com o modelo e o esforço padrão (é a
  configuração que o usuário usa), registrados do `run.tsv`.
- Se o ciclo 1 passar, isso é um achado: o loop resolveu sem a rodada.
  - Run 2: o mesmo cenário com um modelo mais barato e mais fraco, que é
    uma escolha legítima de usuário: `--engine claude --model haiku`.
  - Run 3, se ainda passar: `--engine opencode` com um modelo gratuito
    listado em `opencode models opencode`.
- Se nenhum dos 3 abrir a rodada, parar e reportar isso como resultado.
  Não forçar.

**A4. Critério (só conta vermelho de código ou de especificação).**
- O ciclo 1 ficou vermelho no gate 2 ou no gate 3, com causa no código ou
  na especificação. Não contam o gate 0 (engine saiu com erro, limite de
  cota) nem trava.
- Checklist da evidência:
  - `META debug_round 1/1` no `run.tsv`;
  - o prompt `phase-01.cycle-2.txt` tem `## Protocolo da rodada` e a trilha
    real de causas;
  - `state/lessons.tsv` tem uma linha nova, com os cinco campos e
    `validada` coerente com o veredito;
  - a lição aparece no `report.md`;
  - `loop-enginner lessons list` mostra a lição, e `lessons keep <id>` a
    grava em `.loop-enginner/lessons.md`;
  - a lição mantida entra no próximo prompt. Provar sem cota com
    `LOOP_ENGINNER_LIB_ONLY=1`, gerando o prompt de debug.
- Fim verde ou `gates_exhausted`: os dois valem como prova, com o resultado
  registrado. Ler a qualidade do debug (hipóteses, causa, classe tratada)
  no log da rodada.

**A5. Evidência e limpeza.**
- Copiar para `~/projects/loop-enginner-audit/debug-real-spadaer/`, sem
  o `.env` e sem `vendor/`:
  - `.loop-enginner/` do clone;
  - o diff da fase;
  - `git log`;
  - os tempos;
  - o resultado do checklist;
  - `SHA256SUMS`.
- Segredos: contar por hash quantos valores do `.env` aparecem na evidência,
  no estilo do `confere-cred.sh`, imprimindo só as contagens. Tem que dar 0
  antes de citar qualquer log.
- `vendor/bin/sail down -v` no clone, o que remove só o volume dele. O
  diretório do clone fica para o humano apagar.
- Conferir que a linha de base do original ficou igual: `git status`,
  branch, volumes e containers.
- Se a rodada mostrar defeito do loop: debug sistemático no loop-enginner,
  com detector vermelho e depois verde, entrando na v0.13.2.

## B. Remedir Claude e AGY

- Rodar `~/projects/loop-enginner-audit/operador/mede.sh r5 claude agy`.
  Ele grava em `v0.13.0-medicao-3a8e436/medicao-<p>-r5`.
- Critério: os dois saem 0, sem `dentro`, com credencial `ok`, e
  `confere-cred.sh` dá 0 em cada um.
- O novo `layout_version` é a versão da linha `versao` do `stdout.txt` de
  cada medição. Ela pode não ser 2.1.340 ou 1.5.27, se houver nova
  atualização.
- Atualizar `adapters/claude.sh`, `adapters/agy.sh` e
  `tests/test-provider-version.sh`, cuja linha `for entry` e cujo `sed` da
  árvore copiada precisam casar com o valor novo do AGY.
- Acrescentar a seção `r5` em `medicao-NOTAS.md`.

## Onda seguinte (2026-12-09): esforço do verificador, painel e run 4

O humano pediu Claude sonnet/medium com o verificador sonnet/high, e o
modelo e o esforço visíveis no painel, implementados pelo próprio loop
(dogfood). Roteiro em
[dogfood/PLANO-v0.13.2-verify.md](dogfood/PLANO-v0.13.2-verify.md). Ele
entra antes da etapa C e acrescenta o run 4 no clone do `spadaer` e a
remedição `r6` do Claude 2.1.341.

## C. Release v0.13.2 (patch)

- STATUS:
  - tirar de "Não provado" o item da rodada de debug, citando a prova de A
    (ou registrar o resultado negativo);
  - registrar o layout remedido;
  - tirar o item da deriva.
- CHANGELOG com `## v0.13.2 — <data>` e `VERSION`.
- Rodar `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` e o `doctor`, que
  deve mostrar `ok` nos quatro.
- Confirmar a publicação com o humano. Depois: push da `dev`, CI verde no
  SHA, `main` por fast-forward, tag anotada, e HANDOFF e STATUS com os runs
  num commit de pós-publicação.
- Mover este plano para `docs/arquivo/`.
