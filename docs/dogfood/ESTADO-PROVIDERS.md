# Estado dos providers no isolamento

O objetivo é impedir que uma sessão altere configuração, plugins ou executáveis
que serão usados fora do sandbox, sem perder uma renovação legítima de login.

## Desenho adotado (aprovado pelo humano em 2026-11-29; comprovado só com mock)

- **Raiz privada.** Cada diretório de estado é montado sobre um diretório
  privado do host (0700, em `${TMPDIR:-/tmp}/loop-enginner-estado.*`). As
  entradas existentes são montadas por cima, somente leitura. Entradas novas
  caem na raiz privada e são descartadas.
- **Layout no adapter** (`state_layout`, fail-closed como `state_dirs`):
  - `scratch`: entrada descartável. Diretório começa vazio, arquivo começa
    ausente.
  - `copia`: entrada que o provider reescreve a cada sessão. Vira cópia
    privada gravável e descartada; acima de 64 MiB é recusada. O `bin/` do
    AGY entrou aqui depois que o 1º run A4 falhou: o `run_command` grava
    `bin/agentapi` e recebia `read-only file system`.
  - `cred`: credencial, filho direto do diretório de estado e sem glob. Entra
    como cópia regular, para que o rename do provider funcione (rename sobre
    bind dá `EBUSY`).
- **Links e sockets.** Links são recriados com o mesmo alvo. Sockets, FIFOs e
  dispositivos não são expostos.
- **Arquivo avulso.** Um arquivo de estado avulso vira cópia privada
  descartada.
- **Decisões do humano:** descartar histórico, bancos e memórias (eles são
  reaproveitados como contexto pelo host, logo podem carregar prompt
  injection persistente) e promover a credencial só sob condições.
- **Promoção da credencial:** depois que o sandbox encerra, a candidata
  precisa ser arquivo regular de até 1 MiB e o original precisa continuar
  com o hash do início. A troca usa um temporário no mesmo diretório, o modo
  original e rename. A promoção roda no `isolate_guard`, no processo
  principal, depois do `wait`, e por isso também cobre a sessão morta pelo
  vigia. Todas as credenciais são validadas antes de gravar qualquer uma.
  Conflito ou candidata inválida não tocam o host, e o guard para o run com
  `isolate.alert` e mantém a candidata. Uma raiz privada em caminho gravável
  pela sessão (`TMPDIR` no worktree ou nos diretórios Git) é recusada.
- **Origem dos layouts.** Codex e AGY saíram das escritas bem-sucedidas no
  trace A2 de 2026-11-29. Claude e OpenCode saíram de nomes conhecidos, não
  medidos.
- **Sondas reais no novo layout (2026-11-29, PRE/RES L1–L3):**
  - Codex 0.172.0: a 1ª sonda falhou na inicialização, antes do modelo, com
    `Read-only file system` em `installation_id`, aberto `O_RDWR`. Declarado
    `scratch`, a 2ª retornou exit 0, `TASK 1: DONE` e login preservado.
  - AGY 1.5.19: exit 0, `TASK 1: DONE`. O rename de `credential-user-scope`
    funcionou sobre a cópia privada; o conteúdo saiu idêntico, então não
    houve promoção.
  - Rotação de token não observada: UNKNOWN.
- **Pendências:**
  - fronteira de IPC/keyring (sockets abstratos, rede);
  - credencial renovada perdida se o próprio loop receber sinal durante a
    sessão;
  - janela curta de concorrência no rename;
  - o arquivo `~/.claude.json` não aceita rename.

## Evidência e limites

Em 2026-11-29, novas sondas autorizadas de Codex e AGY sob bwrap e strace
retornaram 0 e `TASK 1: DONE`. Codex abriu `auth.json` para leitura; AGY
abriu `antigravity-oauth-token` para leitura e substituiu por rename o arquivo
`credential-user-scope`. Isso não comprova rotação de token nem conjunto
mínimo. PRE/RES, hashes e limites estão em `../EXECUTION.md`.

`lib/isolate.sh` monta os diretórios declarados pelos adapters com `--bind`;
`tests/test-isolate.sh` confirma que uma escrita neles chega ao host. Isso
comprova a capacidade de escrita, não que um provider real execute um arquivo
adulterado. Os caminhos conhecidos e as fontes upstream estão registrados em
`../EXECUTION.md`. Codex pode usar arquivo ou keyring; OpenCode pode usar dados
XDG; AGY documenta keyring. O backend ativo, a renovação e a concorrência nas
versões instaladas continuam desconhecidos. Claude está fora das sondas reais
desta rodada.

## Alternativas a avaliar

| Alternativa | Benefício | Questão que impede aceite imediato |
|---|---|---|
| Estado original gravável | Preserva comportamento atual | Permite alterar outros arquivos persistentes além de autenticação. |
| Estado temporário, sem gravar de volta | Evita persistência automática de alterações em arquivos | Renovação ou rotação de token pode invalidar o estado original; keyring por IPC é uma fronteira separada. |
| Estado temporário com cópia seletiva | Pode preservar renovação | Nome ou formato de um arquivo não comprova origem, integridade ou ausência de conflito com outra sessão. |
| Estado somente leitura | Evita escrita em arquivos montados | As sondas anteriores mostram que alguns providers exigem escrita; keyring e acesso por IPC ainda precisam ser avaliados. |

Nenhuma alternativa acima deve ser declarada segura apenas pelo nome dos
arquivos. Não copiar valores de credenciais para logs, testes ou documentação.

### Capacidade nativa observada

`bwrap --help` nesta máquina retornou exit 0 e lista `--tmpfs`, `--file`,
`--bind-data` e `--ro-bind-data`, mas não lista `--overlay` nem
`--tmp-overlay`. A documentação upstream registra overlays a partir da versão
0.11.0 e informa que não estão disponíveis em instalações setuid. Uma camada
temporária nativa pode ser investigada em ambiente que a suporte, mas não é
uma solução disponível comprovada nesta máquina. Copiar um arquivo a partir de
um descritor também não resolve autenticação por keyring ou a promoção segura
de tokens renovados. Fonte:
`https://github.com/containers/bubblewrap/blob/main/NEWS.md`.

## Critérios antes da implementação definitiva

1. Mapear por provider e versão o backend efetivo, os caminhos e as operações
   necessárias sem registrar valores de credenciais. Distinguir leitura, criação,
   alteração, renovação e acesso ao keyring.
2. Definir o que acontece quando um token é rotacionado, uma sessão falha, um
   processo é interrompido ou duas sessões acessam o mesmo estado. Qualquer
   promoção ao estado original exige mecanismo demonstrável de origem,
   integridade, atomicidade e detecção de conflito; sem isso, falhar de modo
   explícito em vez de substituir credenciais silenciosamente.
3. Definir separadamente a fronteira de IPC/keyring: montagem de arquivos
   somente leitura não demonstra que operações no serviço de credenciais são
   impossíveis.
4. Com dados artificiais, testar alterações de configuração, plugin e
   executável, falha de escrita, links, interrupção e concorrência. O teste
   deve comprovar que a ação adversa ocorreu e qual estado persistiu.
5. Com autorização para quota, fazer sondas controladas de Codex, AGY e
   OpenCode; verificar inicialização e login preservado. Registrar renovação
   como UNKNOWN se não for observada. Claude depende de rodada posterior.
6. Validar a compatibilidade com o runner congelado e a auditoria do dogfood;
   somente então converter o desenho comprovado em fases e critérios de aceite.

O gate CEH bloqueou uma prova anterior antes da execução por sintaxe não
homologada, em ambiente classificado como STAGING. Nenhum resultado dessa prova
foi observado; não reproduzir por um mecanismo que contorne o gate.
