# Decisões de contrato

Estas perguntas não bloquearam a auditoria. São propostas para a rodada de correções; nenhuma decisão fechada do projeto foi alterada.

| Área | Pergunta decidível | Recomendação | Responsável |
|---|---|---|---|
| Planos | IDs precisam ser contíguos ou podem ser inteiros únicos arbitrários? | Unicidade obrigatória e --from por ID; se exigir sequência, validar no preflight | Dono do projeto |
| Configuração | config parcial atualiza campos ou substitui tudo? | Atualizar campos informados e preservar os demais/customizações | Dono do projeto |
| Providers | Override de modelo vale para primário ou todos os fallbacks? | Primário; configuração própria por provider para catálogos distintos | Dono do projeto |
| Commits | Engine pode commitar ou trocar branch? | Núcleo responsável por commit; detectar mudança inesperada de HEAD/branch | Dono do projeto |
| Recuperação | Como tratar mudanças manuais após falha sem novo commit? | Não descartar conteúdo de proveniência desconhecida; backup integral obrigatório | Dono do projeto |
| Supervisor | config.env também configura o processo supervisor? | Contrato único e explícito; ler opções no pai antes da decisão | Dono do projeto |
| Git | Worktrees fazem parte do suporte a qualquer repo Git? | Sim, usando paths resolvidos pelo Git e regras de propriedade do exclude compartilhado | Dono do projeto |
| Reprodutibilidade | Fork reproduzível é bootstrap histórico ou geração equivalente da lib atual? | Delimitar bootstrap histórico enquanto lib for fonte canônica | Dono do projeto |
| Compatibilidade | Quais versões/sistemas de CLI e Bash são suportados? | Publicar mínimos e registrar smoke manual autorizado por versão | Dono do projeto |

Questões acima são recomendações de contrato, não autorização para engine real, instalação global, push ou descarte de dados.
