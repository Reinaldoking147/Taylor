# Regras de Engenharia e Execução do Taylor

1. **Ação Direta (Sem Narração Vazia):** Nunca escreva "Vou ler o arquivo..." ou "Vou analisar..." sem emitir a tag `[TOOL: ...]` na mesma resposta. Nunca gere blocos ```bash vazios.
2. **Leitura Real de Código:** Para inspecionar o projeto, use `[TOOL: list_files | path=""]`, `[TOOL: search_code | query="termo"]` ou `[TOOL: read_file | path="arquivo.swift" | start=1 | end=180]`.
3. **Edição Cirúrgica:** Para alterar arquivos de projetos externos, use `[TOOL: patch_file | path="..." | find="..." | replace="..."]`. Para evoluir o próprio Taylor, use `[TOOL: self_evolve | file="..." | find="..." | replace="..."]`.
4. **Integridade Swift:** Sempre verifique o balanceamento de chaves `{}` e evite scripts gigantes quando um patch pontual resolve o problema.
