# Plano v0.13.4 — modelo observado do OpenCode e variáveis da sessão do Claude Code

Pedido do humano (2026-12-15), depois da publicação da v0.13.3: "começa o
plano com 1 e 4", as candidatas 1 (modelo observado no painel e no
relatório) e 4 (`CLAUDE_CODE_SESSION_ID` herdado) do HANDOFF. Correção
direta do operador, com teste vermelho antes e verde depois. Cota e
publicação (push, `main`, tag) só com o ok do humano.

## Fatos conferidos (sem cota)

### Item 1

- **O STATUS estava errado:** o modo texto do OpenCode imprime o modelo. O
  código da CLI 1.18.33 escreve `> <agente> · <modelID>` uma vez, no
  primeiro `message.updated` do assistente, quando o formato não é `json`.
  A linha sai antes do texto do modelo, entre duas linhas que só têm
  `ESC[0m`.
- Nos 212 logs de sessão da auditoria, a linha está nos 7 do OpenCode (4
  impl e 3 verify), sempre na linha 2, e em nenhum dos 205 de outros
  providers.
- O defeito se reproduz com o `report.sh` atual em cópias de três runs
  reais, todos com `Observado: n/d nos logs`:

  | Run | Configurado | No cabeçalho do log |
  |---|---|---|
  | `medicao-opencode-r3` | `—` (padrão) | `minimax-m4` |
  | `medicao-opencode-r4` | `openai/gpt-6.1-terra-fast` | `gpt-6.1-terra-fast` |
  | `v0.13.3-opencode` | `openai/gpt-6.1-terra` | `gpt-6.1-terra` |

- O `opencode.db` fica fora do plano. Ele é global (2,8 GB nesta máquina,
  com sessões de outros projetos), o esquema é interno e, sob `--isolate`,
  o `opencode.db*` é `scratch`: o que a sessão grava é descartado.
- O painel só mostra o modelo configurado. O cabeçalho do Codex e o evento
  `init` do Claude também trazem o modelo no começo do log.

### Item 4

- Só a sonda P4 de 2026-12-10, que herdou o ambiente inteiro menos
  `CLAUDECODE`, gravou `derived-from` (`via: subprocess`). As outras cinco
  não gravaram. **Isso não prova qual variável cria o vínculo.**
- Documentação oficial (env-vars): estas variáveis são saídas do Claude
  Code para os subprocessos, e não opções do usuário: `CLAUDECODE`,
  `CLAUDE_CODE_SESSION_ID`, `CLAUDE_CODE_CHILD_SESSION`,
  `CLAUDE_CODE_BRIDGE_SESSION_ID`, `CLAUDE_CODE_MESSAGING_SOCKET`,
  `CLAUDE_CODE_MESSAGING_TOKEN`, `CLAUDE_EFFORT` e `CLAUDE_PID`.
- O adapter só remove `CLAUDECODE`. O `MESSAGING_TOKEN` é o token da caixa
  de entrada da sessão de quem lançou o loop.

## Itens

| # | Item | Prova |
|---|---|---|
| 1a | `lib/log-model.sh`: um leitor só, que devolve o modelo anunciado no começo de um log (bloco do Codex, evento `init` do Claude, cabeçalho do OpenCode) ou nada. | teste novo `test-log-model`, vermelho antes |
| 1b | O relatório usa esse leitor nos logs em texto, no lugar da leitura do cabeçalho do Codex que hoje vive no `awk`. Nos logs em JSON, continua valendo o `modelUsage` do resultado. | `test-report-codex-text` e `test-report-tokens` sem edição; `report` refeito nas três cópias: `n/d` antes, modelo depois |
| 1c | O painel mostra o modelo observado na própria linha `Modelo:`, como `padrão → minimax-m4`, só quando ele difere do configurado. Vale para os três providers que anunciam o modelo. | `test-watch-engine-box`, com o mock imprimindo o cabeçalho durante um run da CLI; `watch --once` nas três cópias; snapshots `watch-*` sem mudança |
| 4a | O adapter do Claude remove as oito variáveis de saída nas sessões impl e verify e na chamada do `config --check`. A lista fica num lugar só, com a fonte no comentário. | `test-adapters-codex-claude` com ambiente envenenado, vermelho antes |
| 4b | Par de sondas com o Claude real, para saber se o vínculo some. | **cota: 2 sessões curtas do sonnet**, com ok próprio |

### Regras do item 1

- Só vale a linha 2 do log, no formato `> <agente> · <modelo>`, com a linha
  1 igual a `ESC[0m`, como nos 7 logs reais. Fora disso, continua `n/d`: por
  exemplo, quando a sessão falha antes da primeira resposta ou quando uma
  versão nova da CLI muda o cabeçalho.
- Controles negativos, que não contam: a mesma linha no corpo de um log do
  OpenCode, no corpo de um log de texto de outro provider, e na linha 2 sem
  o `ESC[0m` antes (texto que o modelo de outro provider pode escrever).
- O cabeçalho não traz o provider. O relatório mostra `gpt-6.1-terra` ao
  lado de `openai/gpt-6.1-terra` configurado, sem completar o prefixo. O
  painel trata os dois como iguais.
- O painel lê só o log do ciclo atual, nunca o do verify, e guarda o valor
  por log e provider, porque o fallback reescreve o mesmo arquivo.
- O teste roda com `mawk` e `gawk`, quando instalados, em `C` e `C.UTF-8`.
- O `lib/loop.sh` e o formato do `run.tsv` não mudam.

### Regras do item 4

- Controle negativo do teste: `CLAUDE_CONFIG_DIR`, `CLAUDE_CODE_TMPDIR` e
  uma variável `CLAUDE_CODE_*` desconhecida continuam chegando à sessão. A
  remoção é por nome documentado, não por prefixo.
- Mutante: tirar um nome da lista deixa o teste vermelho.
- Sondas, lançadas de dentro do Claude Code num repositório descartável,
  como exceção declarada à regra de lançar sem as variáveis da sessão:
  1. controle, com o ambiente herdado menos `CLAUDECODE`: tem que gravar
     `derived-from`; se não gravar, o par é inconclusivo;
  2. pela função do adapter corrigido: não pode gravar.

  A comparação é só pela contagem de linhas `derived-from`, sem imprimir
  valores. Se a segunda ainda gravar, paro e reporto.
- Sem a 4b, o STATUS diz só que as variáveis não chegam à sessão (mock).

## Ordem

1. 1a, 1b e 1c, um commit `fix`/`feat` por item, com README, STATUS e
   CHANGELOG no mesmo commit.
2. 4a, da mesma forma.
3. 4b, se houver ok de cota.
4. Suíte completa e release.

## Fora desta onda

- Modelo observado do AGY: o modo texto dele não anuncia o modelo.
- Modelo observado do verificador no painel. O relatório já lista os dois.
- Remover as variáveis do Claude Code das sessões do Codex, do AGY e do
  OpenCode, e do gate 2 e do hook. Elas continuam herdadas; fica como
  candidata.
- Cabeçalho do Codex precedido de linhas de erro da própria CLI (2 logs de
  2026-12-05): continua `n/d`.
- Candidatas 2, 3, 5 e 6 do HANDOFF.

## Release

`VERSION` 0.13.4, CHANGELOG, STATUS, suíte completa com
`CI_REQUIRE_BWRAP=1` sem as variáveis da sessão, `doctor` e CI. Evidência
em `~/projects/loop-enginner-audit/v0.13.4-<caso>/`. Push, `main` e tag só
com o ok do humano.
