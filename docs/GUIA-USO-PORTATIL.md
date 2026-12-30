# Guia portátil para humanos e agentes

O Loop Enginner é uma opção de execução para um plano do projeto. O plano,
suas regras e sua validação pertencem ao projeto e continuam utilizáveis por
um humano ou outro agente sem o wrapper. Não altere o formato do plano existente
sem verificar as instruções e a autorização do projeto.

O ambiente exercitado pela suíte e pelo CI é Linux, com `/proc`, `flock`,
`realpath`, `sha256sum` e utilitários GNU. Python 3 é necessário para a suíte;
ShellCheck é usado quando disponível. Outros sistemas e versões mínimas ainda
não têm matriz de compatibilidade comprovada. O plugin `ctx-hook` mencionado no
histórico de depuração é externo e não faz parte da distribuição do wrapper.

## Checklist antes de escolher o loop

- [ ] Ler as instruções do repositório, como `AGENTS.md`, e respeitar suas
      prioridades, restrições e regras de segurança.
- [ ] Identificar o repositório, branch, alterações existentes e destino do
      trabalho. Usar branch descartável e árvore limpa para uma execução real;
      não descartar alterações de outra pessoa.
- [ ] Confirmar se o trabalho está autorizado, tem escopo e critérios verificáveis
      e pode ser realizado autonomamente. Decisões humanas, deploy e operações
      destrutivas continuam sujeitos às regras do projeto e do ambiente.
- [ ] Localizar o plano de fases existente e conferir o contrato abaixo. Se for
      incompatível, propor uma adaptação revisável; não sobrescrever o original.
- [ ] Identificar o comando de testes real do projeto e seus pré-requisitos.
      Planejar testes isolados, sem dados reais ou efeitos externos não autorizados.
- [ ] Conferir a CLI do provider, autenticação, modelo, permissões, rede e limites
      de uso. `doctor`, presença no PATH e uma lista de modelos não comprovam
      que o modelo responderá; uma chamada real curta é evidência apenas daquele
      momento e pode consumir quota. A disponibilidade pode mudar durante o run.
- [ ] Rever fallback, número de ciclos e supervisor antes de iniciar. Um fallback
      é uma contingência para falhas posteriores, não prova prévia de disponibilidade.
- [ ] Se houver ambiguidade de negócio, dependência externa não autorizada ou
      incompatibilidade que não possa ser resolvida com segurança, registrar o
      bloqueio e seguir manualmente ou pedir a decisão necessária.

## Contrato do plano de fases

- Use `## Phase N: Título`, com `N` inteiro positivo, único, sem zeros à
  esquerda e com até nove dígitos. O título não pode conter `|` ou tabulação.
- `### Phase N.M:` é conteúdo da fase principal, não uma sessão separada.
  Qualquer outro heading `## ` encerra o conteúdo da fase anterior.
- Use tarefas verificáveis `- [ ]` em cada fase que deva ser executada. O
  verificador considera também `- [x]`; tarefas previamente concluídas podem
  fazer o loop pular uma fase, portanto não marque tarefas sem evidência.
- Escreva cada tarefa pelo estado que se confere no repositório (arquivo,
  conteúdo, teste ou saída de comando) e deixe o comando como instrução para a
  implementação: "`ola.txt` existe e contém `ola`; crie-o com `printf`", e não
  só "execute `printf`". O verificador do gate 3 tem a instrução de só ler e
  confere o resultado; ele não executa a tarefa.
- Task que vale para um conjunto ("todas as telas têm título") diz quais são os
  casos: dois ou mais nomes entre crases, dois ou mais subitens recuados logo
  abaixo, ou uma tabela na fase. Sem a lista, o verificador pode achar um caso
  novo a cada ciclo. Exemplo: "todas as telas têm título: `login`, `painel` e
  `perfil`". O run avisa antes da primeira sessão ("Task sem lista de casos")
  quando `todas as`, `todos os`, `toda`, `todo`, `cada`, `all` ou `every` vem,
  com até duas palavras no meio, antes de tela, página, rota, formulário,
  componente, endpoint, módulo, botão, modal, tabela, listagem, menu, arquivo,
  `screen`, `page`, `route`, `form`, `component`, `button` ou `file`. O aviso
  não bloqueia o run nem muda o prompt ou o plano.
- Comportamento de tela (clique, seleção, foco, câmera) precisa de um teste de
  navegador que o comando do gate 2 execute. O verificador só lê, e teste que
  confere o HTML ou chama o componente direto não prova o clique. Sem esse
  teste, trate o critério como pendente de conferência humana: o relatório
  lista o que o implementador declarou não ter conferido.
- Escreva na própria fase as regras de saída que o teste de aceite exige, com
  exemplos. O verificador reprova o que só está num script fora do repositório.
- Uma sessão nova recebe cada fase. Inclua em cada uma objetivo, contexto,
  caminhos relevantes, limites, dependências, critérios de aceite e comando de
  verificação. Referências a documentos do projeto são bem-vindas, mas não
  pressuponha memória de sessão anterior.
- O núcleo é responsável pelo commit. A sessão de implementação não deve criar
  commits, trocar de branch ou alterar o histórico.
- O formato de fase é um documento Markdown comum: não inclua comandos ou
  dependências de runtime do wrapper como requisito para entender o trabalho.

Modelo editável: [PHASES.example.md](../templates/PHASES.example.md).

## Usar um plano existente

Com o clone do Loop Enginner disponível, a CLI pode ser chamada pelo caminho
absoluto, sem instalação global. No diretório raiz do projeto-alvo:

```bash
/caminho/loop-enginner/bin/loop-enginner doctor
/caminho/loop-enginner/bin/loop-enginner install
/caminho/loop-enginner/bin/loop-enginner config
/caminho/loop-enginner/bin/loop-enginner run --engine agy --test-cmd 'bash tests/run-tests.sh' docs/PHASES.md
```

Substitua provider, comando de teste e caminho do plano pelos valores reais do
projeto. O caminho explícito evita que outro plano com precedência automática
seja selecionado. A CLI resolve, sem argumento, primeiro
`.loop-enginner/PHASES.md`, depois `PHASES.md` na raiz e, por fim, os caminhos
legados `.spec/init/project-phases.md` e `.spec/project-phases.md`.

`install` mantém seus arquivos em `.loop-enginner/` e registra a exclusão no
Git; não instala instruções no `AGENTS.md` nem altera o `.gitignore`. O plano
existente pode permanecer rastreado em seu local original. O arquivo
`.loop-enginner/config.env` é código shell confiável: revise-o antes de carregar
configuração recebida de terceiros.

## Durante e depois da execução

- Acompanhe com `loop-enginner watch` e solicite pausa com `loop-enginner pause`.
  A pausa ocorre numa fronteira suportada; não equivale a interromper um processo
  imediatamente.
- O Gate 0 confere o término da engine; Gate 1 é sinal de escrita; Gate 2 roda o
  comando de testes detectado ou informado; Gate 3 usa sessão verificadora.
  Gates podem ser pulados por configuração ou ausência de comando/tarefas: leia o
  estado efetivo, sem supor que todos passaram.
- Se a suíte completa é demorada, defina `LOOP_ENGINNER_FAST_TEST_CMD` com o
  comando curto do projeto, numa linha, sem crase e com até 300 caracteres. Ele
  só é citado nos prompts: a sessão valida com ele e com os testes da mudança, e
  o Gate 2 continua rodando o comando completo. Sem a variável, a sessão roda a
  suíte completa uma única vez, no fim.
- Antes de `resume`, examine o estado da sessão, o backup e a árvore. A retomada
  pode limpar trabalho parcial somente quando as guardas de recuperação permitem;
  sessão sem checkpoint ou com alteração posterior pode exigir intervenção manual.
- Consulte `loop-enginner report`, `loop-enginner trace` (rota completa, erros
  e lacunas), logs e histórico; confira os commits e execute
  as validações exigidas pelo projeto. Um relatório verde não substitui revisão
  humana ou comprova compatibilidade com uma engine real em outra máquina.
- Para retirar a instalação por projeto, use `loop-enginner uninstall` e revise
  o resultado. `--purge` remove toda a pasta `.loop-enginner/`, incluindo arquivos
  do usuário; use apenas quando esse descarte for desejado e autorizado.

## Se o loop não for a escolha adequada

Uma IA pode trabalhar diretamente a partir do mesmo plano, respeitando as regras
do repositório, implementando cada tarefa e registrando testes e evidências. Ela
não deve criar dependência do wrapper, executar uma engine real ou iniciar um run
autônomo apenas porque o template existe. Se preparar uma cópia adaptada do
plano, mantenha claro qual documento é a fonte de verdade do projeto.
