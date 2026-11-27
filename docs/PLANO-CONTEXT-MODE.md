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

### Alteração candidata para revisão do operador (versão 1.x)

Para esta máquina, a substituição candidata da lista `command` da entrada MCP
`context-mode` é a seguinte. É somente uma proposta: ainda não foi aplicada à
configuração compartilhada nem validada dentro do OpenCode.

```json
[
  "/home/nandodev/.nvm/versions/node/v22.22.1/bin/node",
  "/home/nandodev/.cache/opencode/packages/context-mode/node_modules/context-mode/server.bundle.mjs"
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

## Tentativa de atualização isolada — 22/11/2026

O responsável escolheu atualizar somente o Context Mode, mantendo a CLI
OpenCode na linha atual. `npm view context-mode version` retornou `2.2.1`,
que já é a versão do executável global; a CLI continua em `1.18.33`. Os caches
1.0.168 e 1.0.89 permanecem sem alteração. A documentação oficial distingue os
comandos de instalação/atualização das CLIs 1.x e 2.x.

- O módulo 2.2.1 importado por Node 24.22.3 expôs `server`, hooks antes/depois,
  `ctx_index` e `ctx_search`; um `printf` inofensivo não foi alterado. Exit 0.
- Em `/tmp/contexto-prova-SqWmwq`, um wrapper de teste carregou o módulo 2.2.1
  na CLI OpenCode 1.18.33, sem desativar plugins globais. A sessão real com
  OpenCode Go retornou exit 0 e o marcador de inicialização do candidato.
- A API local de ferramentas retornou HTTP 200 para o mesmo projeto e modelo;
  os nomes exibiram duplicatas de `ctx_index`, `ctx_stats` e `ctx_doctor`
  entre as ferramentas legadas e as do candidato. Uma solicitação real ao
  modelo para indexar e buscar conteúdo sintético retornou exit 0, mas o
  modelo informou ferramentas indisponíveis e o termo não apareceu no retorno.
  Portanto, esse teste não comprova uso efetivo das ferramentas pelo modelo.
- Consulta posterior à mesma API confirmou duas definições `ctx_index`: uma
  com parâmetros `path`/`source` e outra com `path`/`content`/`url`/`source`,
  compatíveis respectivamente com as interfaces do hook legado e do candidato.
  Isso demonstra duplicação de schemas, não qual definição venceria no uso.
- Uma segunda consulta à API local excedeu o tempo limite (exit 1). Uma prova
  do shell terminou exit 0 com marcador textual, mas esse marcador isolado
  não comprova que uma ferramenta shell foi invocada; não atribuir PASS a ela.

**Próxima ação:** identificar a origem da duplicação e demonstrar indexação e
busca pela sessão OpenCode com instrumentos que não leiam o caminho global
cujo acesso foi rejeitado. Somente após prova, preparar a atualização do cache
ou outro mecanismo oficial, sem remover hooks ou editar configuração protegida.
Atualizar um pacote isoladamente não corrige o comando MCP nem o Node 22.

### Diagnóstico de compatibilidade da CLI existente

- O usuário confirmou que a atualização solicitada é somente do Context Mode;
  não autorizou atualização da CLI OpenCode. `npm view context-mode version`
  confirmou 2.2.1 como versão mais recente; `npm view context-mode@2.2.1 engines`
  informou Node >= 24.15.0.
- No candidato temporário, testes com aliases exclusivos para as ferramentas
  evitaram a colisão de nomes sem alterar os plugins globais. O modelo chamou
  `prova_ctx_index` e `prova_ctx_search`, mas ambas retornaram conteúdo com
  indicação de Node incompatível e a busca não comprovou o termo sintético.
- Uma variação com Node 24.22.3 no PATH somente do processo temporário não
  corrigiu o resultado. A própria sessão informou runtime integrado Bun 1.3.14
  com `process.versions.node=24.3.0`, abaixo do mínimo da versão 2.2.1. Isso
  explica a falha do plugin carregado dentro da CLI, diferente do servidor
  externo isolado executado diretamente por Node 24.22.3.
- `npm view context-mode@1.0.169 engines` informou Node >= 22.5.0; é a versão
  estável mais recente consultada da linha 1.x. O usuário escolheu manter a
  CLI e usar a versão compatível. A versão 1.0.169 foi instalada no cache
  `/home/nandodev/.cache/opencode/packages/context-mode`, substituindo 1.0.168
  sem executar scripts de instalação; o cache separado 1.0.89 não foi alterado.
- Backup da pasta anterior em `/tmp/backup-contexto-opencode-QsHueA/context-mode`;
  o `package-lock.json` foi comparado ao original antes da atualização. O backup
  é temporário e pode ser removido pelo sistema; nenhum rollback foi executado.
- Uma sessão real OpenCode Go carregou explicitamente o plugin 1.0.169 do cache
  em projeto descartável e executou a ferramenta bash com saída esperada; exit 0.
  O servidor 1.0.169 configurado somente no projeto temporário recebeu chamadas
  reais `ctx_index` e `ctx_search`, e a segunda retornou o conteúdo sintético.
  O servidor instalado no cache também passou no mesmo ciclo MCP direto.
- No mesmo projeto temporário, uma fase real do Loop Enginner com OpenCode Go,
  candidato 1.0.169 carregado e Gate 3 ativo retornou exit 0: fase concluída,
  gates 0–3 aprovados, `LOOP-ENGINNER-GATE2 exit=0`, commit `ca8adf6` e árvore
  limpa. Foi usado MCP configurado na fixture, não o MCP global.
- A configuração MCP global não foi alterada após a rejeição de acesso. O fato
  de carregar explicitamente o pacote em fixture não prova que o OpenCode global
  resolve automaticamente esse cache nem que o MCP global esteja operacional.

### Validação após alteração privada pelo operador

- O operador informou que salvou o comando MCP sugerido. Sem ler ou exibir a
  configuração, `opencode mcp list` retornou exit 0 e indicou `context-mode`
  conectado. A API local `GET /mcp` também retornou HTTP 200 e status
  `connected` para esse servidor. Isso comprova a conexão, não o uso das tools.
- Em `/tmp/contexto-global-dJXoDf`, sem configuração de projeto adicional, a
  API de ferramentas apresentou os nomes `ctx`, `ctx_index`, `ctx_stats`,
  `ctx_doctor` e `ctx_init` do hook legado, mas não nomes MCP de indexação e
  busca do servidor `context-mode`. Duas sessões reais com OpenCode Go pediram
  uso das ferramentas globais de indexação e busca; ambas saíram com exit 0,
  mas relataram indisponibilidade e não comprovaram recuperação do texto.
  A segunda chamou ferramentas legadas, não as ferramentas MCP solicitadas.
- O usuário não pôde confirmar se há regra de `tools`/`permission` aplicável.
  Hipóteses de filtragem por regra e falha de registro das ferramentas seguem
  UNKNOWN; não há prova para alterar permissões nem autorização para contornar
  a rejeição anterior de acesso à configuração global. Não usar aliases para
  contornar eventual regra de segurança.
- Em `/tmp/contexto-prefixo-hVkDdz`, uma configuração MCP de projeto com o
  **mesmo nome** `context-mode` e o comando candidato 1.0.169 produziu chamadas
  reais `context-mode_ctx_index` e `context-mode_ctx_search`; a busca encontrou
  o texto sintético, exit 0 e sem rejeição de permissão. Renomeada somente essa
  configuração de teste, no mesmo diretório, o modelo usou ferramentas legadas
  e reportou as ferramentas MCP indisponíveis. Isso enfraquece a hipótese de
  bloqueio geral pelo nome e mostra diferença associada à configuração de teste;
  não identifica qual campo ou outra diferença na configuração global causa
  o resultado. Não houve leitura do arquivo global nem alteração de permissões.
- O servidor 1.0.169 executado diretamente e o MCP de projeto temporário foram
  aprovados em provas anteriores de indexação e busca. Essas provas não validam
  a exposição das ferramentas globais ao agente. A suíte local repetida após
  o início desta investigação retornou exit 0: 20 passaram, 0 falharam.
