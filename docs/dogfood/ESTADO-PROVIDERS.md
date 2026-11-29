# Estado dos providers no isolamento — investigação em aberto

O objetivo é impedir que uma sessão altere configuração, plugins ou executáveis
que serão usados fora do sandbox, sem perder uma renovação legítima de login.
O desenho final ainda não está aprovado nem comprovado.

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
