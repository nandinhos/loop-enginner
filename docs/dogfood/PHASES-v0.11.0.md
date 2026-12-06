# v0.11.0 — Fronteira de IPC, opção 1 enxuta

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.11.0.md`. Este texto antes da primeira fase
não chega ao engine: cada fase repete as regras.

## Phase 1: Sockets vivos sob a HOME ficam mascarados no isolamento

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real. Não altere gates, formato de fases, prompts do motor nem
mensagens de commit do motor. O juiz (gate 2) bloqueia mudança em arquivo
de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.11.0.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`. **Não edite
`docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: o inventário medido no sandbox
(`docs/arquivo/IPC-INVENTARIO-2026-12.md`) contou 194 sockets de arquivo
alcançáveis sob `~`. Em `lib/isolate.sh`, `_isolate_mask_socket_files`
recebe a HOME e pula todo socket vivo dentro dela
(`_isolate_covers "$home" "$c" && continue`): a `$HOME` é montada somente
leitura, mas `connect()` não é escrita, e um daemon do usuário que escute
ali atenderia a sessão. Os diretórios de estado do provider já não expõem
sockets (montagem própria). A decisão do humano foi mascarar esses sockets
e manter a rede compartilhada (loopback e sockets abstratos ficam como risco
residual documentado).

- [ ] Em `_isolate_mask_socket_files`, deixar de pular os sockets vivos sob a HOME: eles recebem a mesma máscara (`--ro-bind /dev/null`) que os de fora, pelo mesmo cálculo de caminhos visíveis. A recusa de HOME igual a `/` continua. Se um socket sob a HOME não puder ser mascarado, recusar o isolamento com o motivo, como já acontece fora dela
- [ ] Criar `tests/test-isolate-home-sockets.sh` (com `require_isolation`): um daemon escuta num socket dentro de um diretório temporário exclusivo sob a HOME real; de dentro do sandbox (`isolate_args impl`), a conexão a ele falha; o mesmo daemon responde fora do sandbox (prova de que ele estava vivo). Limpeza com `pkill -f --` sobre o diretório exclusivo, como em `tests/test-isolate-alias.sh`. No código de base a conexão de dentro responde (é isso que o torna válido para o juiz)
- [ ] Incluir a suíte nova na lista de `tests/test-ci-isolation.sh`, sem mudar mais nada nele
- [ ] Atualizar o comentário de `isolate_args` sobre a exceção da HOME e o caso 9 de `tests/test-isolate-sockets.sh` só no texto que cita a exceção, se ele deixar de ser verdadeiro, sem remover verificação

## Phase 2: Modelo de ameaça registra a fronteira escolhida

Regras (sessão nova, releia): siga o `AGENTS.md` (documentação junto com o
código, nada de nome de projeto, de usuário ou de máquina nos documentos).
Não altere gates, formato de fases, prompts do motor nem mensagens de commit
do motor. O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já
consolidado. **Não edite `docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: com a Phase 1, o `--isolate` mascara os sockets de arquivo vivos
em qualquer lugar visível, inclusive sob `~`. A sessão continua no namespace
de rede do host: alcança serviços em loopback e sockets UNIX abstratos, e o
keyring de sessão do kernel resolve (sem registros visíveis na medição).

- [ ] Na seção de modelo de ameaça do `README.md` sobre `--isolate`, registrar em poucas linhas o que a fronteira cobre (sockets de arquivo, inclusive sob `~`) e o que fica de fora (loopback do host, sockets abstratos, rede), com o gatilho para revisitar: um serviço sensível escutando em loopback ou socket abstrato na máquina
- [ ] Em `docs/STATUS.md`, na lista do que não está provado ou fica de fora, a mesma fronteira em uma linha, apontando para o inventário
- [ ] Registrar no `CHANGELOG.md`
