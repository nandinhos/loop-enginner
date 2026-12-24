# Plano de fases — exemplo do Loop Enginner

Contrato validado no preflight:

- pelo menos um heading `## Phase N: <titulo>`;
- N positivo, unico, sem zeros a esquerda e com ate nove digitos; titulo sem `|` ou tab;
- `### Phase N.M:` e sub-fase da fase N (nao vira sessao propria);
- qualquer outro `## ` encerra a fase anterior;
- com o gate 3 ligado (default), toda fase precisa de ao menos uma task
  `- [ ]` — sem checkbox a verificacao independente nao tem o que checar;
- cada fase roda numa sessao NOVA da engine: o texto da fase precisa ser
  auto-contido (contexto, caminhos, limites, criterio de aceite e como testar);
- cada task diz o estado que se confere no repositorio (arquivo, conteudo,
  teste); o comando, se houver, vem como instrucao para a implementacao. O
  verificador do gate 3 tem a instrucao de so ler: confere o resultado, nao
  executa;
- comportamento de tela (clique, selecao, camera) precisa de um teste de
  navegador no comando de teste (gate 2); ler o HTML nao prova o clique;
- o plano pertence ao projeto e tambem pode ser usado sem o wrapper; nao inclua
  dependencias do loop no trabalho de dominio;
- o nucleo faz o commit: a sessao nao deve criar commits nem trocar de branch.

Troque o conteudo abaixo pelo seu plano e rode:

## Phase 1: Fundacao do exemplo

Objetivo: criar a estrutura minima do modulo de exemplo.

- [ ] O arquivo principal do modulo existe e define a funcao `soma(a, b)`
- [ ] Um teste cobre `soma(2, 3) == 5`
- [ ] A suite do projeto passa com os testes novos

## Phase 2: Estender o exemplo

Objetivo: evoluir o modulo sem quebrar a fase 1.

- [ ] `subtrai(a, b)` existe e tem teste
- [ ] O README do modulo mostra os dois exemplos de uso
