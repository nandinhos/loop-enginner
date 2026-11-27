# CLI, configuração e instalação

A CLI separa comandos e centraliza resolução do alvo; install/uninstall convencional tem teste verde. O wizard e persistência foram adicionados recentemente e concentram falhas de preservação de valores.

## Implementado

Install por manifest, cópia sem sobrescrever exemplos e preservação de arquivos do usuário: `bin/loop-enginner:150`, `:200`. Comandos run/resume/pause/report e configuração prévia: `:543`, `:587`. Validação automatizada: `tests/test-install.sh`, `tests/test-config.sh`.

## Achados

### F05 — medium / P1 — Manifest aceita caminho fora do diretório

✅ Confirmado por revisão independente e probe com sentinela descartável. A guarda `.loop-enginner/*` em `bin/loop-enginner:224` aceita `.loop-enginner/../sentinel.discardable`; `:229` remove o caminho resolvido fora da pasta. O campo tool válido não impede isso. Pré-condição: manifest corrompido/adulterado; o install normal não gera essa entrada. Não foi demonstrada ameaça remota. Aceite: normalizar/limitar caminhos e rejeitar traversal e links que escapem do destino antes de qualquer remoção.

### F06 — high / P1 — Valores não sobrevivem à serialização shell

✅ Confirmado por probe de configuração e leitura independente. Heredocs em `bin/loop-enginner:493` e `:526` envolvem valores em aspas sem escapar seu conteúdo. Um test command legítimo com aspas pode gerar atribuição diferente ou execução acidental de tokens ao source em `:346` e `lib/loop.sh:175`. Dólar literal e substituições também são reavaliados ao carregar. O problema é round-trip incorreto de configuração local; não foi provado exploit externo. Aceite: persistência literal e testes para aspas, dólar, backticks e nova linha; gravação atômica.

### F07 — medium / P1 — Atualização parcial apaga opções e usa defaults de outro provider

✅ Confirmado por probes e revisão independente. Após ler config existente (`bin/loop-enginner:343`), o ramo não interativo mantém cfg_chain/cfg_test_cmd vazios e trunca o arquivo em `:493`. `config --effort high` pode remover cadeia e comando de teste anteriores. Os defaults `:488`–`:490` usam modelo/esforço AGY mesmo se engine for Codex/Claude/OpenCode; `config --engine codex` sem modelo gravou modelo Gemini. Isso comprova a configuração gerada errada; sua rejeição por provider real não foi testada. Aceite: merge preservador por chave, defaults por engine e manutenção de customizações não editadas.

### F09 — high / P1 — Exclude incorreto em worktrees

✅ Confirmado por probe de install em worktree e revisão independente. `bin/loop-enginner:155`, `:275` e `lib/loop.sh:403` constroem path por git-dir + info/exclude. Em worktree vinculado isso aponta ao diretório privado, enquanto o exclude efetivo é compartilhado. Install retornou 0 e Git mostrou `?? .loop-enginner/`; run pode então abortar no preflight por árvore suja. Aceite: usar resolução Git do path, testar install/run/uninstall em worktree e definir propriedade da linha compartilhada entre instalações.

A consulta Context7 confirma a orientação de resolver caminhos com `git rev-parse --git-path`, evitando suposições sobre GIT_DIR/COMMON_DIR. [Documentação oficial de worktrees](https://github.com/git/htmldocs/blob/gh-pages/git-worktree.html).

## Gaps e oportunidades

| Item | Alcance e evidência | Recomendação |
|---|---|---|
| Config do supervisor carregada tarde | `bin/loop-enginner:548`, `:569`; `lib/supervisor.sh:16`; source só no filho `lib/loop.sh:175` | Definir se config.env inclui SUPERVISE/MAX_RECOVERIES/INTERVAL/STALL. Hoje export no shell funciona; pôr essas vars só no arquivo não configura o pai. Tratar como gap de contrato, cenário runtime não executado |
| Validação e UX de argumentos | Parser de config em `bin/loop-enginner:317` e parser core `lib/loop.sh:202` | Testar opção desconhecida, valor ausente e engine inválida; evitar mensagens de shell pouco úteis |
| Fronteira de confiança | config.env é executado por source, não simples arquivo de dados | Explicitar que o arquivo precisa ser confiável; não recomendar carregar configuração de terceiros automaticamente |
