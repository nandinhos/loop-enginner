# Handoff do Loop Enginner

## Ponto de retomada atual

### Encerramento e próxima sessão — 22/11/2026

O responsável decidiu encerrar esta sessão e analisar o adapter OpenCode e a
integração Context Mode mais tarde. **Não retomar essa investigação por padrão.**
O trabalho de varredura de credenciais segue em uma frente separada conduzida
pelo responsável; não presumir conclusão, rotação ou autorização de acesso.

Estado observado antes deste registro: branch `dev`, base `8770ea6`, árvore
limpa e 12 commits locais à frente de `origin/dev`. Este handoff é registrado
em commit posterior: sempre confira `git status --short --branch` e
`git log -1 --oneline` na retomada. Não houve push nem promoção de branch.
Baseline de encerramento: `bash tests/run-tests.sh` → exit 0, 20 passaram,
0 falharam. Testes automatizados usam mocks; os detalhes e limites das provas
reais estão em [EXECUTION.md](EXECUTION.md).

**Primeira tarefa ao retomar:** revisar detalhadamente o guia e o contrato de
portabilidade, preparando uma adoção acompanhada em outro projeto autorizado
que já tenha fases compatíveis. Antes de executar qualquer engine real, definir
o repo e a branch descartáveis, os critérios e os efeitos permitidos; respeitar
as instruções do projeto-alvo. Não escolher ou alterar um projeto real sem
escopo e autorização suficientes. Consultar [GUIA-USO-PORTATIL.md](GUIA-USO-PORTATIL.md)
e a reconciliação F01–F18 em [EXECUTION.md](EXECUTION.md).

**Demais pendências fora do OpenCode:**

1. Revisar e provar a matriz de providers reais e seus modos de verificação;
   mocks não comprovam isolamento nem compatibilidade das CLIs reais.
2. Definir e validar sistemas e versões mínimas suportados, incluindo CI;
   Linux é o ambiente exercitado, sem promessa de suporte a outros sistemas.
3. Revisar o conjunto de correções, os limites dos testes e o estado documental;
   os achados F01–F18 têm evidências para cenários específicos, não prova
   universal de ausência de falhas. Atualizar tabelas históricas se necessário.
4. Avaliar prova manual de install/uninstall, além das automatizadas. Uma
   tentativa anterior foi rejeitada pelo gate; não repetir por outro mecanismo
   para contornar a decisão.
5. Quando o responsável decidir, revisar os commits locais antes de push,
   promoção para `main` ou instalação global. Nenhuma dessas ações foi feita.

### OpenCode / Context Mode — adiado pelo responsável

Plano preservado para investigar e corrigir a integração com Context Mode:
[PLANO-CONTEXT-MODE.md](PLANO-CONTEXT-MODE.md). O inventário identificou
versões divergentes e incompatibilidade de Node: servidor 2.2.1 com Node 22
anunciou só doctor, enquanto Node 24.22.3 provou indexação e busca sintéticas.
A prova com OpenCode foi interrompida por rejeição de acesso à configuração;
não contorne a decisão. Prossiga preservando configuração e hooks existentes.
O responsável escolheu atualizar somente o Context Mode. A versão 2.2.1 foi
carregada em projeto temporário no OpenCode 1.18.33, mas o runtime não atende
seu requisito e há nomes duplicados com o hook legado; detalhes no plano.
O usuário escolheu manter OpenCode 1.18.33 e instalar Context Mode 1.0.169 no
cache específico. A sessão temporária provou shell, indexação, busca e uma fase
do Loop com quatro gates. Após o operador salvar o comando sugerido, o MCP
global aparece conectado, mas suas ferramentas ainda não foram demonstradas na
sessão. Causa desconhecida; não modificar permissões nem contornar a rejeição de
acesso à configuração. Um teste com o mesmo nome `context-mode` e configuração
de projeto funcionou; sem essa configuração no mesmo diretório, não funcionou.
Evidências e hipóteses estão no plano.

Para o trabalho transversal em outros servidores, entregue aos agentes o
[handoff de varredura e correção de segredos](HANDOFF-VARREDURA-SEGREDOS.md).
O escopo e a autorização de cada servidor devem acompanhar o handoff.

### Retomada após prova real — 22/11/2026

A prova posterior concluiu uma fase com OpenCode Go no repositório descartável
`/tmp/loop-go-repro.5QLQoHFJ`: relatório `finished`, gates 0–3 aprovados,
2/2 tarefas e commit `36297cd`. A suíte local retornou exit 0, 17/17.
O plugin global `~/.opencode/plugins/ctx-hook/index.mjs` foi corrigido para
ler `output.args` e aceitar argumentos ausentes; cópia anterior em
`index.mjs.pre-shell-fix`. O teste isolado reproduziu o erro antes da correção
e passou depois; shell real e fase completa também passaram. A correção do
plugin é externa ao repositório e precisa ser preservada em sua origem.

**Ação futura, quando solicitada:** identificar com o responsável a origem versionada do plugin
externo `ctx-hook` e integrar nela a correção registrada em
[EXECUTION.md](EXECUTION.md). A reconciliação registra testes e provas reais;
a matriz F08 usa mocks e não prova compatibilidade de todas as CLIs reais.
Confira o estado Git antes de continuar. O gate CEH bloqueou a tentativa de
prova manual adicional de install/uninstall; as provas automatizadas passaram.

O clone do Context Mode está em `/home/nandodev/projects/context-mode`: o plugin
oficial já usa `output.args`. A cópia global `ctx-hook` que falhou é uma
implementação distinta da integração; sua origem versionada exata ainda não
foi localizada. Evidências e referência histórica em [EXECUTION.md](EXECUTION.md).

Uma prova posterior de duas fases identificou perda do modelo explícito no
`resume`. A correção passou com mocks e em uma sessão real nova; veja a seção
"Perda de modelo na retomada" em [EXECUTION.md](EXECUTION.md). Sessões antigas
exigem informar novamente o modelo na retomada quando ele não estiver salvo.

### Prova anterior — falhou no Gate 3 (histórico)

O Gate 2 agora registra o exit code no log, com regressão vermelha e verde
em `tests/test-gate2-evidence.sh`. O erro de shell foi investigado e corrigido
posteriormente, conforme registrado acima.

Em 2026-11-21 a fase descartável foi executada em
`/tmp/loop-go-validacao.QRbsVUHd` com OpenCode Go e
`opencode-go/deepseek-v4.1-flash`. O run terminou com exit 1. Gate 0 e
Gate 2 passaram; Gate 3 reprovou a segunda tarefa. O engine criou
`saudacao.txt`, ainda não rastreado, e não houve commit da fase. O commit-base
da fixture é `53d5a77`.

O shell interno do OpenCode apresentou `undefined is not an object (evaluating
'args.command')`. O teste externo `bash verificar.sh` passou, mas não emitiu
saída, e o verificador interpretou o log vazio como teste não executado.
Essa falha motivou a investigação e a repetição descritas acima.
Preserve a fixture; `/tmp` pode ser apagado em reinicializações futuras.

A base de implementação é o commit `49da058` na branch `dev`. A árvore
estava limpa antes desta atualização documental. A suíte
`bash tests/run-tests.sh` terminou com exit `0` e 16 suítes aprovadas.

**Plano histórico:** executar uma fase completa com OpenCode Go em um
repositório Git descartável. O modelo `opencode-go/deepseek-v4.1-flash`
já passou no `config --check` com esforço padrão.

1. Confira branch, HEAD e árvore com `git status --short --branch` e
   `git log -1 --oneline`. Leia [STATUS.md](STATUS.md) e [EXECUTION.md](EXECUTION.md).
2. Prepare um repo descartável com commit inicial, uma fase no
   [formato do template](../templates/PHASES.example.md) e um teste da entrega.
3. Rode `run` com `--target`, o caminho explícito do plano e `--test-cmd`.
   Use `--engine opencode --model opencode-go/deepseek-v4.1-flash --effort= --max-cycles 1 --no-supervise --fallback-chain=`.
   Mantenha o Gate 3 ativo.
4. Registre comando, exit code, gates, commit da fase e relatório no
   [registro de execução](EXECUTION.md). Atualize o ponto de retomada.

A prova foi repetida com sucesso conforme o ponto de retomada. Use `resume` se houver uma sessão
recuperável no mesmo repo-alvo. O status do plano e as pendências ficam em
[EXECUTION.md](EXECUTION.md).

## Histórico da fase de adapters

O conteúdo abaixo é um registro histórico da versão 0.6.0. Para continuar o
trabalho, siga o ponto de retomada no início deste arquivo.

Gerado em 2026-11-18, atualizado na Fase C (`v0.6.0`, 2026-11-19).
Destinatário: próximo agente e o humano que o conduz.

## Como retomar em 2 minutos

```bash
cd loop-enginner
bash tests/run-tests.sh        # baseline: 10 passaram, 0 falharam
```

Após revisar os commits em `dev` (`origin/dev..dev`), promover para `main`,
publicar (`git push`) e rodar `./install-global.sh` quando aprovado.

## Onde paramos

Toda a **Fase A** (`v0.2.0`–`v0.4.0`), toda a **Fase B** (`v0.5.0`) e toda a
**Fase C** (`v0.6.0`) estão implementadas, commitadas e verdes em `dev`:

- **Fase A1 (`v0.2.0`):** seam `adapters/` + adapter Antigravity (`adapters/agy.sh`).
- **Fase A2 (`v0.3.0`):** adapter OpenCode (`adapters/opencode.sh`).
- **Fase A3 (`v0.4.0`):** cadeia de fallback configurável + vigia por provider (`lib/fallback.sh`).
- **Fase B1 (`v0.5.0`):** rodapé dividido `LOGS RECENTES` \| `GATES (FASE N)` em `lib/loop-watch.sh` e `G0 run` em `lib/loop.sh`.
- **Fase B2 (`v0.5.0`):** `lib/recovery.sh` com `run.lock`, `resume` seguro, Debug Sistemático (Context7 + memória opcional não bloqueante), pausa graciosa (`pause` e tecla `p`) e cleanup em `on_exit`.
- **Fase B3 (`v0.5.0`):** `lib/supervisor.sh` (ativo por padrão no `run`, `--no-supervise` opcional, 3 retomadas, trava silenciosa) e `lib/report.sh` (relatório `.md` e terminal estilizado com parsing factual de tokens).
- **Fase C (`v0.6.0`):**
  - `lib/loop-watch.sh`: enquadramento vertical dinâmico (banner compacto em $H<34$, conciso em $34 \le H < 48$ e full em $H \ge 48$), largura da tabela alinhada em $W-1$ (zero quebra espúria), orçamento dinâmico entre tabela e rodapé sem paginação desnecessária quando tarefas cabem na tela, e trava no mouse wheel/`scroll_by` quando $MAX\_OFF = 0$.
  - `lib/loop-watch.sh`: barra de progresso visual nos gates (`Progresso: [████████░░░░] 50% (2/4)`).
  - `adapters/agy.sh` e `adapters/opencode.sh`: descoberta dinâmica de modelos (`agy models`, `opencode models`) e níveis de raciocínio.
  - `bin/loop-enginner config`: assistente interativo em 5 passos para salvar `.loop-enginner/config.env`, além de flags `--menu` / `-i` / `--config` no `loop-enginner run`.
  - `lib/loop.sh`: carregamento automático de `config.env` com precedência explícita de flags CLI (`--model`, `--effort`).
  - `tests/test-config.sh`: nova suíte com 10/10 suítes verdes.

Validação ao vivo já realizada pelo dono com `agy` real em `/tmp/loop-enginner-demo`
(branch `demo-agy-opencode`, 2 fases concluídas ponta a ponta em `v0.4.0`).

Repositório remoto em `https://github.com/nandinhos/loop-enginner.git`
(`origin/main` e `origin/dev` ainda na `v0.1.0` aguardando revisão e push manual
do humano para promover A+B).

## Próxima tarefa — Fase A: adapters de provider no fallback

Objetivo (pedido do dono): incluir **Antigravity (`agy`)** e
**OpenCode (`opencode`)** como adapters, trazendo modelos distintos para
a cadeia de fallback do loop. Ordem sugerida, um adapter por vez, cada um
com seus testes antes do próximo:

### A1 — Adapter Antigravity (`agy`) — ✅ Concluída (v0.2.0)

- Seam mínima criada em `adapters/*.sh` com contrato
  `adapter_<nome>_{check,meta,run,gate0}` atrás de `lib/loop.sh` (`is_adapter_engine`,
  `load_adapter`, `run_engine`, `gate0_engine_finished`, `state_init`).
- `adapters/agy.sh` invoca `agy` em modo batch (`--output-format text`,
  `--print-timeout` default `30m`, `--print="<prompt>"`, `--dangerously-skip-permissions`
  em `impl`, `--mode plan --sandbox` em `verify`), com `LOOP_ENGINNER_AGY_INACTIVITY_TIMEOUT`
  por provider (herdando `LOOP_ENGINNER_AGY_PRINT_TIMEOUT`) e guarda de exit code
  para não disparar espera por limite em saída 0.
- `bin/loop-enginner` (`doctor`/`status`), `lib/loop-watch.sh` (`Provider:` e
  `provider_process`), `tests/test-syntax.sh` e `tests/test-adapter-agy.sh` verdes (`4/4`).

### A2 — Adapter OpenCode (`opencode`) — ✅ Concluída (v0.3.0)

- Implementado em `adapters/opencode.sh` seguindo o mesmo contrato
  (`check/meta/run/gate0`). Invoca `opencode run --format default` lendo o
  prompt via `stdin`: modo `impl` usa `--auto` (com `--agent`/`--model`
  opcionais), modo `verify` usa `--agent ${LOOP_ENGINNER_OPENCODE_VERIFY_AGENT:-plan}`
  (sem `--auto`, read-only), `--variant` mapeado para `reasoning_effort`,
  timeout batch por provider (`LOOP_ENGINNER_OPENCODE_INACTIVITY_TIMEOUT`,
  default `900s`) e guarda de exit code.
- `bin/loop-enginner` (`doctor`/`status`), `lib/loop.sh`, `lib/loop-watch.sh`
  e `tests/test-adapter-opencode.sh` verdes (`5/5`).

### A3 — Cadeia de fallback configurável — ✅ Concluída (v0.4.0)

- Implementada em `lib/fallback.sh` e integrada a `lib/loop.sh` (`--fallback-chain`
  / `LOOP_ENGINNER_FALLBACK_CHAIN`), `lib/loop-watch.sh` (`Provider:` destacado em
  fallback) e `bin/loop-enginner` (`doctor` e `status` com `engine=`/`provider=`).
- Resolução da cadeia (Opção 1): vazio = apenas `--engine`; `auto` = engines
  detectadas em runtime no `PATH`; explícita = fail-closed no preflight se
  algum degrau estiver ausente ou inválido.
- Guarda absoluta pós-falha (`fallback_should_escalate`): `rc == 0` (ou `claude`
  sem `is_error`) nunca escala mesmo que texto do padrão apareça no log.
- Vigia de inatividade por provider (`streaming` vs `batch`): encerra processo
  travado sem matar providers `batch` legítimos (`agy`/`opencode`).
- Coberta por `tests/test-fallback.sh` (`6/6` suítes verdes).

### Critérios de aceite por fase (A1/A2/A3)

1. `bash tests/run-tests.sh` verde, com **teste novo por adapter** usando
   mock no PATH (padrão de `tests/test-loop-mock.sh`): sessão mock escreve,
   gates passam, 1 commit por fase, estado publicado.
2. Teste de fallback (A3) com mock que falha pelo gatilho alvo e prova a
   troca de provider — e um teste negativo provando que log comum contendo
   a expressão do gatilho **não** dispara troca quando a sessão teve sucesso.
3. `loop-enginner doctor`/`status` enxergam o provider novo; painel mostra
   o provider efetivo (o dashboard exibe a *engine*; não confundir).
4. `README.md`, `docs/STATUS.md`, `CHANGELOG.md` e este HANDOFF atualizados
   no mesmo commit; `VERSION` sobe (minor).
5. Nenhum nome de projeto/máquina do dono entra na lib (o teste de
   desacoplamento em `tests/test-syntax.sh` é o guarda — estenda-o se
   surgirem nomes novos a banir).

### Leitura de referência (fora deste repo, na máquina do dono)

Estes projetos são os laboratórios onde o fallback já foi aprendido na
prática; leia antes de desenhar a A3, não copie código sem desacoplar:

- `~/projects/watcher-features/foundation/docs/adr/0010-cadeia-de-provider-por-shim-no-path.md`
  e `scripts/ralph-dispatch.sh` (cadeia, gatilhos, vigia por provider).
- `~/projects/watcher/docs/handoffs/2026-09-06-abstracao-ralph-events.md`
  (origem da abstração; seção 8 = mínimo viável provado por testes).
- `~/projects/events/scripts/ralph-events.sh` + `ralph-codex-dispatch.sh`
  (wrapper mais completo em produção local; específico do projeto events).

## Fora de escopo desta fase

- Rodar run real de validação com engine de verdade (quota + commits reais;
  só manual, em branch descartável, quando o dono pedir).
- Mudar gates, formato de fases ou mensagens de commit do motor.

## Perguntas abertas para o humano

1. Após revisar `origin/dev..dev` (`v0.2.0`–`v0.5.0`), aprovar promoção para `main`, `git push` e execução de `./install-global.sh`?
