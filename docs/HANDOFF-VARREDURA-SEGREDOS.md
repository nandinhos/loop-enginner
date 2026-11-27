# Handoff para varredura e correção de segredos

## Objetivo e resultado esperado

Para cada servidor e projeto autorizado, identificar credenciais em texto
claro, preparar uma migração para o mecanismo de segredos apropriado, validar
o consumo pela aplicação e deixar uma alteração revisável para versionamento.
Registrar evidência sem os valores. A varredura deve incluir configurações de
agentes e MCPs, aplicações, scripts, automações, CI, contêineres e arquivos
de exemplo. A cobertura efetiva de cada alvo precisa ser informada.

**Contexto conhecido:** duas credenciais em uma configuração local do OpenCode
apareceram na saída de uma ferramenta desta conversa. A extensão de acesso ou
retenção dessa saída é desconhecida. Não copie seus valores para relatórios.
As credenciais não foram comprovadamente rotacionadas. A exposição em outros
servidores ou repositórios ainda não foi verificada.

## Entrada para cada agente

Preencher antes da execução:

| Campo | Informação |
|---|---|
| Servidor e caminhos autorizados | Identificador, diretórios e projetos |
| Ambiente | DEV, TEST, homologação, produção ou UNKNOWN, com evidência |
| Responsável e contato | Dono do sistema e operador da credencial |
| Janela e disponibilidade | Restrições de horário e impacto tolerado |
| Runtime e entrega | Shell, systemd, Docker, Kubernetes, CI ou outro |
| Armazenamento aprovado | Gerenciador de segredos ou mecanismo existente |
| Versionamento | Repositório, branch, estado inicial e política de publicação |
| Fontes fora do escopo | Backups, logs, volumes ou histórico não autorizados |

O pedido de criar este handoff não informa quais servidores estão autorizados
nem autoriza, por si, conexão, reinício, rotação, exclusão de logs, alteração
de produção ou publicação. Os agentes devem usar o escopo e a autorização
efetivamente recebidos para cada alvo. Em caso de divergência entre branch e
destino real, a classificação mais restritiva prevalece.

## Regras de manuseio

1. Não imprimir nem copiar segredos em chat, saída de ferramentas, arquivos de
   evidência, commits, issues, traces ou memória. Não usar `cat`, `env`,
   `printenv`, `set -x`, dumps de configuração ou `curl -v` sobre dados reais.
2. Ferramentas de busca devem emitir somente caminho, linha, tipo e regra
   acionada, sem trecho, valor, prefixo, sufixo ou hash da credencial. Uma
   correspondência é candidata até ser classificada localmente.
3. Não colar segredos em prompts, argumentos de comando, URLs, histórico do
   shell, logs de CI ou arquivos versionados. Entrada humana de credenciais
   ocorre no terminal privado ou no mecanismo seguro do provedor.
4. Não copiar valores reais em fixtures, backups de teste ou relatórios.
   Backups operacionais necessários devem ficar em armazenamento protegido,
   com acesso mínimo e prazo de retenção definido pelo responsável.
5. Não executar comandos destrutivos ou alterar ambientes UNKNOWN. Respeitar
   os gates do ambiente, sem contorná-los por outro agente, interpreter ou MCP.
6. Qualquer correspondência ativa em repositório, log ou saída deve ser tratada
   como potencialmente exposta. Mascarar a exibição reduz propagação, enquanto
   revogação ou rotação invalida a credencial antiga.

## Fase 1 — Descoberta e inventário

1. Identificar alvo, permissões, usuários de serviço, ambientes, processos,
   repositórios e consumidores de cada configuração. Não coletar valores.
2. Registrar `git status --short --branch`, HEAD e alterações existentes em
   cada repo. Preservar trabalho alheio e usar caminhos delimitados.
3. Escolher ferramenta de detecção autorizada e verificar seu modo de saída
   com credenciais sintéticas. Ela deve produzir somente metadados. Se a
   ferramenta não conseguir suprimir o trecho encontrado, não a use sobre
   dados reais até existir um modo seguro.
4. Varredura em camadas, com limites explícitos:
   - arquivos rastreados, inclusive exemplos e configurações de CI;
   - arquivos locais ignorados e configuração de usuário, conforme escopo;
   - referências no histórico Git por ferramenta que não imprima conteúdo;
   - logs, imagens, volumes e backups apenas quando incluídos no escopo.
5. Registrar diretórios inacessíveis, formatos não cobertos, resultados
   interrompidos e falsos positivos confirmados. Ausência de achados não
   comprova que não existam outros segredos.

### Inventário mínimo por achado

| Campo | Exemplo sem segredo |
|---|---|
| ID, alvo e ambiente | S-001, servidor A, DEV |
| Caminho, linha e origem | config de usuário, linha 12, arquivo atual |
| Tipo e serviço | API key, Context7 |
| Uso e dono | MCP remoto, equipe responsável |
| Exposição | arquivo local, saída de ferramenta, commit, log ou UNKNOWN |
| Credencial ativa e privilégios | sim/não/UNKNOWN; escopo sem valor |
| Mecanismo atual e destino | literal em JSON → gerenciador aprovado |
| Rotação, validação e estado | pendente, validado, revogado ou bloqueado |
| Evidência | comando seguro, exit code, data e limite de cobertura |

Não registrar hash do segredo como identificador. Use um ID aleatório por
achado e associe-o ao serviço por metadados.

## Fase 2 — Desenho por runtime

Para cada achado, descobrir como o processo é iniciado e qual identidade lê o
segredo. Preferir o mecanismo de segredos já aprovado para o ambiente.

| Runtime | Ponto de injeção a verificar | Teste necessário |
|---|---|---|
| Shell interativo | Carregador privado ou gerenciador com escopo de usuário | Nova sessão recebe variável sem exibir valor |
| App desktop | Ambiente herdado pelo processo que inicia o aplicativo | Reinício controlado e conexão MCP real |
| systemd | Credenciais ou secret manager compatível com a unidade | Usuário, permissão, expansão e reinício |
| Docker/Compose | Secret ou integração do orquestrador; build sem segredo | Segredo não entra em imagem ou argumentos |
| Kubernetes | Secret manager/Secret e service account do namespace | Namespace, acesso, rollout e readiness |
| CI/CD | Secret store da plataforma e escopo por job | Logs mascarados e teste sem vazamento |

Variáveis de ambiente são uma interface de entrega, não um cofre. Avaliar
leitura por processos, dumps, diagnósticos, arquivos temporários e privilégios
do runtime. Aplicar menor privilégio, permissões de arquivo adequadas e política
de auditoria do ambiente. Não gravar substitutos reais em exemplos `.env`.

Para MCP remoto no OpenCode, a configuração pode manter somente referências:

```json
{
  "headers": {
    "CONTEXT7_API_KEY": "{env:CONTEXT7_API_KEY}",
    "Authorization": "Bearer {env:NEXUSYN_TOKEN}"
  }
}
```

O exemplo mostra dois formatos de header independentes. Aplique cada header ao
seu próprio MCP, conforme o contrato real do servidor e da versão instalada.
Confirme que o processo do OpenCode recebe as variáveis antes da interpolação.

## Fase 3 — Implementação e rotação

1. Criar uma alteração por projeto ou fronteira de runtime. Substituir literais
   por referências, mantendo nomes, defaults não sensíveis e comportamento
   existentes. Nunca gravar uma chave real no diff.
2. Criar scripts de injeção adequados ao runtime **somente quando necessários**.
   Eles devem receber o segredo pelo mecanismo seguro escolhido, validar
   presença sem exibir valor, falhar claramente quando ausente e iniciar o
   processo com o menor escopo possível. Nunca usar credencial como argumento.
3. Planejar duas credenciais durante a transição quando o provedor permitir:
   criar nova, injetar, validar, migrar todos os consumidores e revogar a
   antiga. Se houver suspeita de abuso, priorizar revogação imediata e aceitar
   a indisponibilidade coordenada.
4. Antes de aplicar em homologação ou produção, informar alvo exato, impacto,
   rollback e procedimento de recuperação, seguindo as autorizações e gates
   efetivos do ambiente. Quando um gate bloquear, não tentar outro canal.
5. A alteração de configuração deve ser atômica quando possível. Não substituir
   configurações ou arquivos de outros projetos sem compreender seus consumidores.
   Rollback não pode reintroduzir uma credencial revogada ou exposta.

## Fase 4 — Testes e aceite

Usar somente valores sintéticos em testes automatizados. Para cada integração:

- [ ] Variável presente e ausente produzem os comportamentos previstos.
- [ ] Aspas, espaços e caracteres especiais são preservados quando suportados.
- [ ] Logs, mensagens de erro, argumentos e artefatos não exibem o valor de teste.
- [ ] Configuração e scripts não contêm credenciais reais.
- [ ] O processo efetivamente iniciado recebe a referência correta, inclusive
      app desktop, unidade systemd, container ou job CI pertinente.
- [ ] Uma operação mínima autorizada no serviço confirma autenticação funcional,
      sem retornar ou imprimir a credencial.
- [ ] Credencial antiga é revogada após todos os consumidores migrarem, com
      evidência de estado sem valor. Validar falha da antiga quando seguro.
- [ ] Testes do projeto, lint e diff passam. Documentar comando, exit code,
      resultado e verificações não executadas.
- [ ] Testar falha de secret ausente sem substituir produção por credencial falsa.

Para o OpenCode, avaliar separadamente o status do servidor MCP e uma ferramenta
de leitura de baixo impacto. Um processo que inicia ou uma lista de modelos não
comprova autenticação de outro serviço.

## Fase 5 — Limpeza e versionamento

1. Remover literais dos arquivos ativos e redigir registros acessíveis conforme
   política de retenção e cadeia de custódia. Não apagar logs em massa.
2. Decidir com os responsáveis se há necessidade de tratar histórico Git,
   artefatos CI, imagens, caches, clones e backups. Reescrita de histórico e
   force push exigem procedimento e autorização específicos.
3. Fazer varredura segura do diff, staged e arquivos novos. Conferir que
   exemplos usam placeholders e que o estado anterior foi preservado.
4. Produzir commits coesos em português com as convenções do projeto. Não
   incluir arquivo privado ou credencial. Publicação e deploy seguem a
   autorização e política do destino.
5. Atualizar documentação de operação com nomes de variáveis, origem,
   processo de provisionamento, verificação, rotação e rollback. Não incluir
   valores ou caminhos que revelem credenciais.

## Entrega por alvo

O agente entrega um relatório com:

- ambiente e escopo efetivamente cobertos, incluindo exclusões e limitações;
- tabela de achados identificados por ID, serviço, caminho e estado, sem valor;
- decisões de armazenamento e consumidores ajustados;
- arquivos e scripts alterados, com links e orientação de provisionamento seguro;
- testes reais, comandos sem segredos, exit codes e resultados;
- credenciais com rotação confirmada ou pendente e responsáveis;
- status de limpeza de arquivo atual, histórico, logs e backups como PASS,
  FAIL ou NOT RUN, com evidência e motivo;
- commit local, estado de publicação/deploy e rollback seguro;
- pendências, bloqueios e próxima ação responsável.

Classificar como OBSERVED, INFERRED ou UNKNOWN. Um resultado é SUPPORTED apenas
quando a evidência sustenta seu alcance. Não declarar infraestrutura limpa
com base em varredura parcial ou em verificação somente do diretório atual.

## Referências

- [OpenCode — configuração de MCP](https://github.com/anomalyco/opencode/blob/dev/services/site/src/docs/v1/content/mcp-servers.mdx)
- [OWASP — gerenciamento de segredos](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html)
- [GitHub — remoção de dados sensíveis e rotação](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)
