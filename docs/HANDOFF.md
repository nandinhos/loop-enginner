# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-03)

- v0.10.3 em 2026-12-03, sobre a v0.10.2 (remontagem do sandbox a cada
  guarda) e a v0.10.1 (runtime por symlink e sockets avulsos): a máscara de
  sockets cobre aliases por bind mount, recusa socket com hard link e lê
  variáveis com vários endereços (ver [CHANGELOG](../CHANGELOG.md)).
  Suíte local 44 de 44, nove mutantes novos pegos (oito sem bwrap
  aninhado, como no CI) e os 10 da v0.10.1 seguem pegos. CI verde da
  v0.10.3: `dev` `47257645720`, `main` `47258535973`. O primeiro push
  (`47254812339`) falhou porque o runner não permite bwrap aninhado,
  corrigido em `f00c0e0`. CI da v0.10.2: `dev` `47208915804`, `main`
  `47210256325`.
  Nenhuma das três teve run real com provider (o humano escolheu publicar
  só com o CI); a última verificação real sob `--isolate` é a da v0.9.1.
- Esteira `dev` → `main` em vigor (ver `AGENTS.md`).
- Decisões do humano em 2026-12-01: a nova ordem das chaves no
  `config.env` (codex, claude, agy, opencode; modelo antes de esforço)
  fica; o `format_duration` do `loop.sh` (sem zeros à esquerda, vai para
  logs e hooks) fica separado de `fmt_duration`.
- `test-isolate-run` falha sob carga alta (ver [STATUS](STATUS.md)); em
  2026-12-01, `test-watch-pty.py` ("tecla p nao criou pedido de pausa")
  falhou uma vez. Rodar a suíte com a máquina livre.

## Próxima ação

- Itens restantes do [ROADMAP](ROADMAP.md): strace de Claude e OpenCode e
  validação ao vivo consomem cota; fronteira de IPC/keyring depende da
  decisão do humano.
- Opcional, para decidir: tirar as esperas fixas do caso 7b e da prova de
  interrupção de `test-isolate-run`, como foi feito no 7c.

## Decisões pendentes do humano

- Medir Claude e OpenCode com strace (consome cota) para liberá-los no
  `--isolate`.
- Abordagem para IPC/keyring, sockets abstratos e rede.
- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Apagar as branches já integradas (`feat/isolamento`, `integra/v0.8.0`,
  `dev-fase-*`, `fix/isolamento-sockets`).
- Tags históricas `v0.1.0`–`v0.6.0` (candidatos no
  [handoff arquivado](arquivo/HANDOFF-ate-v0.9.0.md)).
- **Segurança, fora deste repo: resolvido em 2026-12-01.** O humano
  revogou e rotacionou os tokens antigos (Context7 e Nexusyn). A troca
  para `${CONTEXT7_API_KEY}` foi commitada e está na `origin/main` dos
  quatro repos públicos (`aidev-superpowers-v3-1`, `design-system-pro`,
  `personal_fin`, `spadaer`), sem `ctx7sk-` no HEAD remoto. No
  `design-system-pro` foi enviada só a correção (`078ec2b`); a `main` local
  dele segue com 22 commits antigos não publicados mais a correção
  (`013ccde`), que um rebase sobre a `origin/main` descarta como
  duplicada.

## Regras que não mudam

- Run real consome cota: só com o ok explícito do humano.
- `git push`, tags e `./install-global.sh` também só com o ok do humano.
- Commits em pt-BR, sem `Co-Authored-By` (ver `AGENTS.md`).
- Evidência antes de afirmar. Um critério tem que provar que a ação
  aconteceu: ausência de efeito não prova nada.
- Não contornar o hook do CEH nem os bloqueios de segurança.
- Segredo nunca aparece no chat, em log, em commit ou em argumento de
  comando. Conferência só por metadado (caminho, tamanho, modo, igual ou
  diferente). Entrada de segredo só no terminal do humano, sem eco, para um
  arquivo privado referenciado pela configuração.
- Comandos `sudo` vão para o terminal do humano, sem `!` na frente.
- O `strace` temporário fica em `/tmp/loop-strace.HwAVkk` e some num reboot.
