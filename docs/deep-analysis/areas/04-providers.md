# Providers e fallback

A seam check/meta/run/gate0 está isolada nos adapters. Cadeia explícita, auto, sticky e vigia têm testes com mocks. Há diferenças entre o contrato exposto pela CLI e os argumentos construídos.

## F08 — medium / P1 — Modelo/esforço selecionados não chegam uniformemente ao provider

✅ Confirmado para argumentos Codex por probe; demais ramos confirmados por leitura e revisão independente. `lib/loop.sh:228` exporta modelo para AGY/OpenCode/Codex; `:235` exporta esforço só para AGY/Codex. `_invoke_provider_cmd:1597` não passa esses valores na implementação Codex. O mock com --model requested-model --effort low recebeu apenas `exec --sandbox danger-full-access -`. O metadata pode exibir escolha não aplicada pela construção do comando.

Claude não recebe o override CLI model nesse ramo; OpenCode lê VARIANT em `adapters/opencode.sh:108`, enquanto --effort não o preenche. Não afirmamos que variáveis próprias do projeto são consumidas externamente por CLIs reais: isso não foi demonstrado.

Aceite: matriz de mocks para os quatro providers; seleção, argumentos e metadata concordantes; definir escopo do override no fallback.

## F12 — medium / P1 — Provider único pode interpretar texto de sucesso como quota

✅ Confirmado por leitura e revisão independente; execução NOT RUN. A cadeia em `lib/loop.sh:1694` usa guarda pós-falha; adapter único exige rc não zero em `:1724`. O ramo Codex/Claude único em `:1728` busca texto sem guarda equivalente. `detect_usage_limit:1496` lê últimas 20 linhas; saída bem-sucedida mencionando quota pode gerar espera e reexecução desnecessárias. O teste negativo de `tests/test-fallback.sh:217` usa cadeia e não cobre esse ramo.

Aceite: sucesso nunca dispara espera; Claude precisa considerar seu resultado estruturado. Testar provider único com texto de quota e resultado bem-sucedido.

## Gaps e oportunidades

| Item | Recomendação |
|---|---|
| Compatibilidade real das CLIs | Fixar versões suportadas e registrar smoke manual autorizado. Mocks validam nosso contrato, não aceitação real das flags |
| Read-only real | Provar em fixture manual autorizada que verify não escreve; não confundir argumento plan/read-only com enforcement observado |
| Matriz de falhas | Ampliar Claude primário, encerramento sem result, JSON de erro e falha posterior a resultados |
| Reúso pequeno | Avaliar parser de duração repetido entre adapters e fallback, depois dos bugs funcionais; evitar ampliar acoplamento |
| Modelos por provider | Um identificador aplicado indiscriminadamente à cadeia pode não existir nos outros catálogos; definir contrato, sem inferir modelos atuais válidos |
