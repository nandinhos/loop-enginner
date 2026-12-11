# Plano v0.13.3 — verify do Claude só leitura, ambiente do Claude, relatório do Codex, A4 e OpenCode

Pedido do humano (2026-12-10), depois da publicação da v0.13.2: executar as
candidatas do HANDOFF, "não tem problema o uso de cotas, importante o
resultado". Correção direta do operador (patch), com teste vermelho antes e
verde depois, como nas `fix (...)` da v0.13.1 e da v0.13.2. Publicação
(push, `main`, tag) só com o ok do humano numa linha.

## Fatos conferidos (sem cota)

- `claude --help` (2.1.341) e a documentação oficial (code.claude.com,
  cli-reference): `--allowedTools` só dispensa a confirmação; "to restrict
  which tools are available, use `--tools` instead". No Linux e no WSL, o
  conjunto padrão não traz `Glob` nem `Grep`.
- O prompt do gate 3 (`build_verify_prompt`) não traz o diff da fase e
  manda rodar só comandos rápidos e síncronos. No run 4, o verify do Claude
  usou `Bash` para `git status`/`diff`, `cat` e `grep`. O gate 3 já
  reprova quando o verificador altera a árvore (`tree_signature`).
- Documentação (env-vars): `CLAUDE_EFFORT` é definida pelo Claude Code nos
  subprocessos do Bash e nos hooks, como saída. `CLAUDE_CODE_EFFORT_LEVEL`
  é a entrada e "takes precedence over `--effort`".
- O log real do verify do Codex no run 1 do `spadaer` tem o rodapé
  intercalado (`[codex] tokens used`, `TASK 3: DONE`, `[codex] 31,395`) e
  o cabeçalho `model: gpt-6.2-sol` entre as duas linhas `--------`, que o
  relatório não lê no modo texto.

## Itens

| # | Item | Prova |
|---|---|---|
| M | Medição do ambiente do Claude: sem variável, `CLAUDE_EFFORT`, `CLAUDE_CODE_EFFORT_LEVEL` contra `--effort`, e o ambiente herdado inteiro da sessão do operador. Lê `output_config.effort` e o `session_id` nos registros de sessão do Claude Code (só igualdade, nunca valores). Também o init de `--tools "Read,Glob,Grep"`. | cota pequena |
| 1 | Verify do Claude com `--tools "Read,Glob,Grep"` no lugar de `--allowedTools`. O prompt do gate 3 passa a dar o caminho de um arquivo com o estado e o diff da fase, para todos os providers, porque o verificador do Claude perde o `Bash`. | mock (argv; os mocks que detectam o verify por `--allowedTools` passam a detectar por `--tools`); medição real com controle negativo (argv antigo usa `Bash`, o novo não, pelos `tool_use` do registro de sessão); run real verde com uma task que exige o diff |
| 2 | Ambiente do Claude: correção decidida pela medição M. Candidata: sem `CLAUDE_CODE_EFFORT_LEVEL` quando o loop passa `--effort`; variáveis da sessão pai fora só quando o loop roda dentro de uma sessão do Claude Code (`CLAUDECODE`). | detector com ambiente envenenado, vermelho na base; run real lançado com as variáveis da sessão |
| 3 | Relatório do Codex: rodapé pelo mesmo prefixo, mesmo intercalado; modelo só do bloco de cabeçalho (linha 1 `OpenAI Codex v`, entre as duas primeiras `--------`). | fixture tirada do log real do run 1, com controle negativo (`model:` no corpo não conta); `report` numa cópia da evidência do run 1, sem tocar na auditoria |
| 4 | A4 com engine real, cenário **plantado**: a fase contradiz um teste protegido por sha256 no comando de teste, o que dá vermelho mecânico no gate 2. | checklist A4 do plano da v0.13.2 (`docs/arquivo/PLANO-v0.13.2.md`), com fim verde ou `gates_exhausted` |
| 5 | OpenCode com `openai/gpt-6.1-terra`: run real pequeno. | gates verdes e o modelo lido do registro de sessão do próprio OpenCode |

Os runs reais usam um runner congelado do SHA com as correções
(`/tmp/le-runner-<sha>`), em repositórios descartáveis de caminho fixo
(`/tmp/le-verifica/<caso>`), sem as variáveis da sessão do operador, salvo
no run do item 2. A evidência vai para `~/projects/loop-enginner-audit/v0.13.3-<caso>/`,
com `SHA256SUMS` e contagem por hash dos valores das variáveis da sessão.

## Fora desta onda

- Modelo observado ao vivo no painel.
- Esforço do Codex, do AGY e do OpenCode provado com engine real.

## Release

`VERSION` 0.13.3, CHANGELOG, STATUS, suíte completa com
`CI_REQUIRE_BWRAP=1` sem as variáveis da sessão, `doctor` e CI. Push,
`main` e tag só com o ok do humano.
