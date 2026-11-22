# Plano de execução — Context Mode e integração OpenCode

## Objetivo

Manter shell, indexação e busca verificáveis no OpenCode, com integração
versionada e reproduzível. Preservar dados, credenciais e proteções existentes;
não desativar hooks, substituir configurações globais ou instalar versões por
conveniência. O plugin oficial e a implementação global `ctx-hook` têm código
e contratos diferentes e devem ser avaliados separadamente.

## Etapas e critérios

1. **Inventário e origem — em andamento.** Identificar versões, caminhos,
   configuração efetiva e origem de cada componente, sem imprimir credenciais.
   Aceite: distinguir registrado de carregado e deixar lacunas explícitas.
2. **Comparação e diagnóstico — em andamento.** Comparar interceptação,
   indexação, busca, continuidade, ferramentas e efeitos de uso conjunto.
   Reproduzir falhas com entradas sintéticas e testar protocolo real. Aceite:
   matriz observada, evidências e riscos sem tratar mensagens de log como prova.
3. **Correção e manutenção — pendente.** Definir a integração mínima que
   preserva as capacidades necessárias; preparar mudança revisável na origem
   apropriada, teste de regressão, compatibilidade e rollback. Aceite: testes
   vermelhos e verdes, sem segredos ou alteração destrutiva de configuração.
4. **Prova e entrega — pendente.** Validar shell, indexação e busca com termo
   sintético, isolamento por projeto e uma fase do loop em repo descartável;
   rodar regressões, atualizar handoff/status e versionar por assunto. Aceite:
   comandos, exit codes, resultados e limitações registrados.

## Evidência inicial — 22/11/2026

- `opencode --version` → 1.18.33; `context-mode --version` → 2.2.1.
  Clone oficial local: 1.0.130, HEAD `a9796d8`; caches observados: 1.0.168 e
  1.0.89. Presença em cache não prova qual pacote foi carregado em uma sessão.
- Configuração global examinada em memória sem exibir valores sensíveis: o
  plugin `context-mode` e o MCP `context-mode` estão registrados. O comando
  MCP contém somente `context-mode`, sem argumento `server`. Registro não prova
  carregamento ou operação. A implementação global `ctx-hook` foi observada
  em logs reais anteriores; a ordem e interação exatas seguem a confirmar.
- O código do `ctx-hook` consulta o índice antes de algumas ferramentas, tenta
  indexar saídas grandes depois delas e expõe ferramentas próprias. O plugin
  oficial do clone faz roteamento, captura eventos e oferece continuidade;
  o pacote 2.2.1 instalado tem implementação diferente do clone. Paridade e
  uso conjunto precisam de prova na versão realmente carregada.
- O `ctx-hook` inicia `context-mode` sem argumentos e envia JSON-RPC. Na prova
  isolada, com solicitação sintética, o executável 2.2.1 retornou exit 0 e
  1.023 caracteres de texto, sem mensagem JSON-RPC. Portanto logs do `ctx-hook`
  anunciando busca/indexação não comprovam sucesso. `context-mode --help`
  identifica `context-mode server --agent <id>` como servidor stdio.
- Um handshake sintético com `context-mode server --agent opencode` completou,
  mas `tools/list` retornou somente `ctx_doctor` no ambiente da prova. Isso não
  comprova disponibilidade de indexação/busca. No código instalado,
  `isDegraded()` exige Node >= 24.15.0 e `node:sqlite`; o processo dessa prova
  usou Node 22.22.1. Com o Node local 24.22.3, o mesmo servidor anunciou nove
  ferramentas, incluindo `ctx_index` e `ctx_search`. Em diretório temporário,
  uma chamada real indexou texto sintético e a busca encontrou o termo: exit 0.
  Isso prova o servidor isolado, não a configuração carregada pelo OpenCode.
- Context7, OpenCode v1.18.35: fontes de plugins são carregadas em sequência;
  plugin local e pacote npm diferentes não são deduplicados apenas por nome
  parecido. O hook `tool.execute.before` recebe os argumentos em `output.args`.
- Baseline do Loop Enginner: `bash tests/run-tests.sh`, exit 0, 20 passaram.
- `npm test -- tests/opencode-plugin.test.ts` no clone oficial 1.0.130:
  exit 0, 43 testes passaram. Esse resultado não valida o pacote 2.2.1 nem
  demonstra qual versão o OpenCode carregou.
- Uma prova real com OpenCode Go terminou com exit 0, mas não comprovou
  indexação/busca: o agente tentou ler a configuração global e o pedido foi
  rejeitado pelo controle de acesso. Não repetir ou contornar essa decisão.

## Comparação observada

| Capacidade | `ctx-hook` global | Context Mode oficial |
|---|---|---|
| Antes da ferramenta | Consulta o índice em alguns comandos; leitura de `output.args` corrigida localmente. O retorno observado não comprova consulta válida. | Pacotes 1.0.168 e 2.2.1 contêm hook de roteamento e usam `output.args`; o efetivamente carregado é desconhecido. |
| Após a ferramenta | Tenta indexar saídas acima de 100 caracteres usando arquivo temporário. Os logs não confirmam indexação porque o executável iniciado sem `server` retornou ajuda. | O clone 1.0.130 captura eventos; a documentação do pacote 2.2.1 descreve tratamento de saídas grandes. Paridade real entre versões não foi demonstrada. |
| Busca e indexação | Expõe comandos próprios e envia JSON-RPC sem iniciar o servidor nem executar handshake. | Servidor 2.2.1 com Node 24.22.3 indexou e recuperou conteúdo sintético via MCP em prova isolada. |
| Continuidade | Mantém lógica própria de sessão e comandos `/ctx`. | O clone oficial inclui captura de mensagens e eventos e retomada por compactação; o comportamento real carregado precisa ser verificado. |
| Manutenção | Cópia global sem origem versionada identificada, corrigida localmente. | Repositório `https://github.com/mksglu/context-mode.git`; clone local e pacotes instalados possuem versões distintas. |

O teste com Node 24 demonstra uma alternativa técnica concreta sem trocar o
Node padrão: invocar explicitamente o Node compatível com o arquivo CLI do
Context Mode e os argumentos `server --agent opencode`. Antes de alterar o
MCP compartilhado, conferir a forma suportada para o ambiente e testar a
preservação dos demais campos em fixture sintética. O agente não deve acessar
novamente o caminho cuja leitura foi rejeitada pelo controle de acesso.

### Alteração candidata para revisão do operador

Para esta máquina, a substituição candidata da lista `command` da entrada MCP
`context-mode` é a seguinte. É somente uma proposta: ainda não foi aplicada à
configuração compartilhada nem validada dentro do OpenCode.

```json
[
  "/home/nandodev/.nvm/versions/node/v24.22.3/bin/node",
  "/home/nandodev/.nvm/versions/node/v22.22.1/lib/node_modules/context-mode/cli.mjs",
  "server",
  "--agent",
  "opencode"
]
```

O rollback deve restaurar exclusivamente a lista anterior, observada como o
único comando `context-mode`, preservando todos os outros campos. Antes de uma
alteração real, o operador deve verificar o destino efetivo e criar backup
protegido sem expor o conteúdo. A proteção rejeitou o acesso do agente à
configuração global; a ação sobre esse alvo fica com o operador, sem desativar
ou contornar o controle. Uma alteração não resolve, por si só, o `ctx-hook`
legado: ele também invoca o executável sem `server` e sem handshake.

## Riscos e decisões abertas

- A cópia global corrigida não tem origem versionada localizada; reconstituir a
  correção conforme [EXECUTION.md](EXECUTION.md) até identificar seu mantenedor.
- `ctx-hook` captura saídas e pode gravá-las em arquivos temporários e índices;
  usar exclusivamente texto sintético durante a investigação.
- Mudança de configuração compartilhada precisa preservar todos os demais
  campos e credenciais, ter backup/rollback e validação sintética antes de ser
  proposta. Nunca mostrar o arquivo de configuração ou valores de segredos.
- Não concluir que a remoção de qualquer hook é segura até provar capacidades,
  segurança e plano de retorno. A versão oficial efetivamente carregada e as
  ferramentas realmente disponíveis precisam ser identificadas.
