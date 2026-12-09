# CONTEXTO TÉCNICO E ARQUITETURA DO PROJETO — Taylor

## 1. Visão Geral e Objetivo
O **Taylor** (anteriormente `SwiftCoderChat`) é um cliente nativo para macOS desenvolvido em SwiftUI e AppKit que funciona como um assistente de engenharia de software local acelerado por GPU, sem depender de nuvem ou servidores externos. Ele inicia e gerencia automaticamente o motor `llama-server` (compilado com suporte a Vulkan/MoltenVK), oferece interface minimalista com múltiplos temas (Pastel, Branco, Preto, Sistema), gestão de contexto isolada por projeto (`SOUL.md`, `AGENT.md` e `MEMORY.md`), aprendizado automático com aviso visual e acesso remoto via bot do Telegram com suporte a texto e áudio.

---

## 2. Mapa Completo de Pastas e Caminhos Absolutos no Sistema

### A. Diretório Raiz do Projeto Atual
* **Pasta Raiz:** `/Users/rei/Desktop/Taylor`
* **Motor de Ferramentas e Janela de Configuração (Estilo Hermes):** `/Users/rei/Desktop/Taylor/Taylor/TaylorAgentTools.swift` (`TaylorToolsManager` + `TaylorToolsSheet` com 8 ferramentas toggleáveis em layout sutil (`controlSize(.mini)`) todas 100% funcionais: Arquivos, Patch Cirúrgico, Terminal, Pesquisa Web real via DuckDuckGo HTML, Skills, Rotinas Agendadas (`Timer`) e Auto-Correção `check_build`)
* **Localização Automática pelo Idioma do Sistema (`Locale.preferredLanguages`):** `/Users/rei/Desktop/Taylor/Taylor/TaylorLocalization.swift` (`AppLanguage` + `L10n` com suporte automático a Português, Inglês e Espanhol na interface e no prompt da IA)
* **Motor de Aprendizado Profundo e Consolidação (`TaylorBrainEngine.swift`):** Banco de conhecimento isolado por projeto (`~/.taylor/projects/<Projeto>/knowledge_base.jsonl`) com lista `PROJETOS MEMORIZADOS` na barra lateral e exclusão completa da pasta de aprendizado ao remover um projeto com busca semântica RAG por palavras-chave e gravação garantida após cada interação na aba `MEMORY.md` e consolida o `MEMORY.md` ao ultrapassar 100 linhas (mantendo 60 tópicos densos sem repetição)
* **Gerenciador de Workspaces de Bots (`TaylorWorkspaceManager.swift`):** `/Users/rei/Desktop/Taylor/Taylor/TaylorWorkspaceManager.swift` (Isolamento de bots e perfis vinculados por pasta de projeto)
* **Arquivo Principal da Interface e Lógica:** `/Users/rei/Desktop/Taylor/Taylor/ContentView.swift`
* **Arquivo de Entrada do App:** `/Users/rei/Desktop/Taylor/Taylor/TaylorApp.swift`
* **Ícone do Dock (`AppIcon.appiconset`):** `/Users/rei/Desktop/Taylor/Taylor/Assets.xcassets/AppIcon.appiconset`
* **Projeto Xcode:** `/Users/rei/Desktop/Taylor/Taylor.xcodeproj`
* **Arquivo de Contexto Técnico (Este Documento):** `/Users/rei/Desktop/Taylor/CONTEXTO.md`
* **Arquivos de Contexto Dinâmico por Projeto (Lidos na Pasta Selecionada):**
  * `SOUL.md` (Tom, estilo e personalidade do assistente no projeto)
  * `AGENT.md` (Regras técnicas estritas e arquitetura do projeto)
  * `MEMORY.md` (Aprendizados, decisões e histórico salvos manualmente ou automaticamente pela IA)

### B. Motor de Inferência (llama.cpp + Vulkan) e Transcrição Local
* **Repositório Compilado:** `/Users/rei/llama.cpp`
* **Executável do Servidor (`llama-server`):** `/Users/rei/llama.cpp/build/bin/llama-server`
* **Bibliotecas Dinâmicas Linkadas:** `/Users/rei/llama.cpp/build/bin/libggml-vulkan.1.2.0.dylib`, `libvulkan.1.dylib`, `libMoltenVK.dylib`
* **Transcrição de Áudio (Telegram Voz):** `/Users/rei/whisper.cpp/build/bin/whisper-cli` com modelo `/Users/rei/ModelosIA/ggml-base.bin` e `/usr/local/bin/ffmpeg`
* **Porta Local da API (Padrão OpenAI):** `http://localhost:8080`
  * Endpoint de Modelos: `http://localhost:8080/v1/models`
  * Endpoint de Chat (Streaming SSE): `http://localhost:8080/v1/chat/completions`

### C. SDK Vulkan e Drivers da GPU AMD (HD Externo)
* **Volume Externo:** `/Volumes/Hd Servidor` *(Atenção: contém espaço no nome; sempre usar aspas duplas em scripts shell)*
* **Raiz do Vulkan SDK:** `/Volumes/Hd Servidor/Documentos/macOS`
* **Script de Ambiente:** `/Volumes/Hd Servidor/Documentos/setup-env.sh`
* **Driver ICD MoltenVK (Obrigatório na variável `VK_ICD_FILENAMES`):**
  `/Volumes/Hd Servidor/Documentos/macOS/share/vulkan/icd.d/MoltenVK_icd.json`
* **CMake Instalado:** `/Applications/CMake.app/Contents/bin/cmake`

### D. Armazenamento de Modelos (GGUF e Blobs do Ollama)
* **Repositório Original de Modelos (Ollama):** `/Volumes/Hd Servidor/OllamaModels`
  * Manifests (Nomes legíveis): `/Volumes/Hd Servidor/OllamaModels/manifests/registry.ollama.ai/library/`
  * Blobs (Arquivos binários GGUF): `/Volumes/Hd Servidor/OllamaModels/blobs/`
* **Pasta de Links Simbólicos para o `llama-server`:** `/Users/rei/ModelosIA`
  * Contém atalhos `.gguf` apontando para os blobs reais no `Hd Servidor` sem duplicar arquivos e sem espaços no caminho.

---

## 3. Configuração de Hardware, Aceleração GPU e Recursos da Interface
* **Parâmetros Atuais de Execução do `llama-server`:**
  `-m /Users/rei/ModelosIA/<modelo>.gguf --device Vulkan0 -ngl 99 -c 16384 -ctk q8_0 -ctv q8_0 -b 512 -ub 512 --cache-prompt --cache-reuse 256 --port 8080`
* **Flag `--device Vulkan0` e `-ngl 99`:** Força o uso da placa **AMD Radeon RX 580 (8 GB)** via Vulkan/MoltenVK em vez do backend Metal 2 (`MTL0`), elevando a velocidade para **`~20+ tk/s`** (indicador `tk/s` fica verde acima de `15 tk/s`).
* **Recursos Ativos no `ContentView.swift`:**
  * **Caixa de Raciocínio Expandida ao Vivo (`isThinkingExpanded = true` + `highPriorityGesture`):** Exibe automaticamente o fluxo de pensamento em tempo real e permite abrir/fechar instantaneamente com um clique mesmo durante o streaming rápido na GPU.
  * **Auto-Limpeza Automática (`autoCleanContextIfNeeded`):** Remove automaticamente mensagens antigas quando o chat ultrapassa 8 mensagens, mantendo a VRAM leve e exibindo um aviso rápido no rodapé.
  * **Orçamento Dinâmico de Contexto (`totalCharBudget = 44_000`):** Calcula o espaço ocupado por sistema + arquivos + pergunta e descarta automaticamente mensagens antigas do histórico antes de enviar, evitando `exceed_context_size_error` (HTTP 400).
  * **Reaproveitamento Instantâneo do Servidor (`init`):** Verifica se o `llama-server` já está ativo na porta `8080` antes de reiniciar o processo, evitando releitura lenta dos modelos no HD externo (`/Volumes/Hd Servidor`).
  * **Timeout Estendido (`timeoutInterval = 300s`):** Evita erro `The request timed out` durante o processamento inicial de prompts pesados na GPU.
  * **Conexão Estável com `llama-server`:** Normalização automática dos IDs `.gguf` retornados por `/v1/models` (evitando erro `...gguf.gguf`), janela de carregamento estendida para 45s (suportando modelos `9B` no HD externo), persistência do modelo selecionado (`Taylor_SelectedModel`) e pausa do health-check durante gerações ativas.
  * **Modo Conversa Rápida Automático (`isQuickChat`):** Saudações e mensagens curtas sem palavras-chave técnicas omitem os arquivos anexados da barra lateral e o bloco de raciocínio longo, respondendo instantaneamente.
  * **Métricas Limpas nas Mensagens:** Removido o selo duplicado do nome do modelo abaixo das respostas (já exibido na barra superior), mantendo apenas fichas, tempo e `tk/s`.
  * **Indicador de Carregamento Minimalista:** Exibe apenas o spinner (`ProgressView`) sem texto fixo de hardware enquanto aguarda o início da resposta.
  * **Barra de Texto Multilinha (`lineLimit(1...8)` + `fixedSize`):** Quebra linha automaticamente conforme a largura da caixa e insere nova linha via `Shift + Return` (`Enter` envia a mensagem).
  * **Barra de Texto Compacta (`maxWidth: 740`):** Caixa de mensagem centralizada com largura máxima controlada para manter proporção equilibrada em telas largas ou maximizadas.
  * **Aba `MEMORY` na Barra Lateral (`selectedTab == 2`):** Permite visualizar, editar e limpar o arquivo `MEMORY.md` do projeto diretamente na interface, ao lado de `SOUL.md` e `AGENT.md`.
  * **Suporte Nativo a Visão Multimodal (`--mmproj` + `image_url`):** Anexa imagens (`.png`, `.jpg`, `.jpeg`, `.webp`) pelo botão `+`, codifica em Base64 e carrega automaticamente `/Users/rei/ModelosIA/Qwen3.5-9B-mmproj.gguf` no `llama-server` ao usar modelos `Qwen3.5`.
  * **Auto-Evolução com Aprendizado por Erro (`[TOOL: self_evolve]`):** Cria backup em `~/.taylor/self_backups/`, valida via `xcodebuild`, grava lições `[ERRO EVITAR]` e `[SOLUÇÃO APRENDIDA]` no `MEMORY.md`, tenta auto-reparo antes do rollback final e sintetiza `SKILL.md` procedimental.
  * **Aprendizado Autônomo Estilo Hermes (`[TOOL: memory]` + Skills Procedimentais):** O agente salva fatos, preferências e decisões técnicas sozinho no `MEMORY.md` durante a conversa (`add`, `replace`, `remove`), atualiza a aba `MEMORY` ao vivo e cria `SKILL.md` reutilizáveis após resolver falhas de compilação.
  * **Loop de Auto-Correção de Compilação (`autoHealAttempts` até 3x):** Quando `autoFixBuild` está ativo, roda automaticamente `xcodebuild` / `swift build` após edições (`patch_file` ou `runBashScript`), captura linhas `error:` e solicita correção automática ao modelo antes de finalizar.
  * **Execução Agêntica com Histórico de Passos e Modo Seguro:** Intercepta tags `[TOOL: ...]`, executa automaticamente ferramentas de leitura/web (ou todas no Piloto Automático), solicita aprovação na mensagem para ações críticas quando o Modo Seguro está ativo, exibe pílulas de passos executados (`toolSteps`) e resume sessões antigas no `MEMORY.md` antes da auto-limpeza.
  * **Botão de Engrenagem (`gearshape.fill`) & Janela de Configurações/Ferramentas (`TaylorToolsSheet`):** Permite ativar ou desativar individualmente as 6 ferramentas estilo Hermes (Leitura de Arquivos (incluindo caminhos absolutos colados no chat), Edição Cirúrgica, Terminal, Pesquisa Web, Skills e Rotinas Agendadas).
  * **Editor Compacto de SOUL.md e AGENT.md:** Caixa de edição na barra lateral com altura fixa (`180pt`) e rolagem interna para evitar que textos longos estiquem a barra lateral.
  * **Seletor de Projetos e Arquivos Fixos:** Persistência via `UserDefaults` por projeto para contexto rápido.
  * **Ações nas Mensagens:** Copiar (`doc.on.doc`), Restaurar mensagem para a barra de texto (`arrow.uturn.backward`), Memorizar no `MEMORY.md` com animação em roxo (`brain.fill`), Apagar (`trash`) e Executar script `bash` automaticamente no diretório do projeto.
  * **Memória Automática com Aviso Visual:** A IA utiliza a tag `[MEMORIZAR: resumo]` quando detecta regras ou decisões importantes; o app intercepta a tag, salva no `MEMORY.md`, anima o ícone de cérebro em roxo e exibe um banner lilás no rodapé (`memoryNotification`).
  * **Seletor de Nível de Raciocínio (`ReasoningLevel`):** Menu na barra superior com 5 níveis (**Desativado**, **Pouco**, **Médio**, **Muito**, **Gênio**), persistido via `UserDefaults` (`Taylor_ReasoningLevel`), ajustando `reasoning_effort` e forçando tags `<think>...</think>` no `system` prompt para exibir a linha de raciocínio em qualquer modelo (inclusive `Qwen2.5-Coder`).
  * **Integração Telegram:** Seção compacta na barra lateral (`TELEGRAM`) que oculta automaticamente os campos de Bot Token e Chat ID quando conectada, mantendo apenas o toggle e o status.

---

## 4. Preferências Obrigatórias de Desenvolvimento e Automação

### A. Regra de Ouro: Modificação de Arquivos EXCLUSIVAMENTE via Python 3 + Atualização do CONTEXTO.md
* **Sempre atualizar `/Users/rei/Desktop/Taylor/CONTEXTO.md`:** Toda e qualquer alteração estrutural, de interface ou de comportamento feita no projeto deve ser refletida imediatamente no arquivo raiz `CONTEXTO.md`.
* **Nunca** gere blocos de código parcial pedindo para o usuário copiar e colar manualmente no Xcode, pois a interface web e a área de transferência corrompem caracteres especiais (`\"`, `\(`, crases triplas e indentação).
* **Sempre** forneça um bloco executável `bash` contendo um script `python3` atômico e auto-verificável que lê o arquivo alvo do disco, aplica a substituição exata e valida a integridade antes de salvar.
* **Checklist Obrigatório em Todo Script Python:**
  1. Usar caminhos absolutos explícitos (ex: `/Users/rei/Desktop/Taylor/Taylor/ContentView.swift`).
  2. Validar ocorrência única antes de substituir: `assert content.count(alvo) == 1, "Alvo não encontrado ou duplicado"`.
  3. Validar balanceamento estrutural após modificar código Swift: `assert new_content.count("{") == new_content.count("}"), "Chaves desbalanceadas"`.
  4. Usar `UnicodeScalar(96)` ou `chr(96) * 3` ao manipular crases triplas de Markdown dentro de strings Swift/Python.

### B. Padrões Técnicos Swift / macOS
* **Higiene de Estado SwiftUI (Zero Warnings):** Mutações de `@Published` acionadas por eventos de teclado (`onKeyPress`) ou menus são despachadas via `DispatchQueue.main.async` para evitar `Publishing changes from within view updates`.
* **Concorrência:** Toda atualização de propriedades `@Published` em `LocalCoderViewModel` deve ocorrer dentro da `@MainActor` (nunca diretamente no corpo síncrono de `init` ou `deinit` se disparar redesenho de view; usar `DispatchQueue.main.async` ou `Task`).
* **Design System (Paleta Pastel Padrão):**
  * Fundo principal (`bgCanvas`): `#F9F8F6` (`Color(red: 0.976, green: 0.973, blue: 0.965)`)
  * Barra lateral (`sidebarBg`): `#F3F2EF` (`Color(red: 0.953, green: 0.948, blue: 0.937)`)
  * Balão do usuário (`pastelUserBubble`): `#ECEAE5`
  * Badges e controles (`pastelBadge`): `#E8ECF1`
  * Confirmação / GPU ativa (`pastelMint`): `#DAEEE3`
  * Contexto SOUL / Memória (`pastelLavender`): `#ECE7F4`
* **Sem Homebrew:** O ambiente deste Mac não utiliza Homebrew; todas as dependências e binários são compilados nativamente ou instalados via `.dmg` oficial.

---

## 5. Como Adicionar Novos Modelos no Futuro
Sempre que baixar um novo modelo pelo Ollama no `/Volumes/Hd Servidor/OllamaModels`, clique em **"Recarregar modelos"** no menu superior do app (que executa a sincronização automática de symlinks em `/Users/rei/ModelosIA`) ou rode manualmente no Terminal:

```bash
python3 -c '
import os, json, glob
base = "/Volumes/Hd Servidor/OllamaModels"
out = os.path.expanduser("~/ModelosIA")
os.makedirs(out, exist_ok=True)
for m in glob.glob(f"{base}/manifests/**/library/*/*", recursive=True):
    if os.path.isfile(m):
        parts = m.split("/")
        name = f"{parts[-2]}-{parts[-1]}.gguf"
        data = json.load(open(m))
        for layer in data.get("layers", []):
            if "model" in layer.get("mediaType", ""):
                blob = os.path.join(base, "blobs", layer["digest"].replace(":", "-"))
                if os.path.exists(blob):
                    dst = os.path.join(out, name)
                    if os.path.islink(dst) or os.path.exists(dst): os.remove(dst)
                    os.symlink(blob, dst)
                    print("Linkado:", name)
'
```

---

## 6. Roadmap de Publicação Open Source (GitHub)
* **Objetivo:** Publicar o `Taylor` como repositório público no GitHub para macOS.
* **Checklist:**
  1. Trocar caminhos fixos `/Users/rei` por `FileManager.default.homeDirectoryForCurrentUser.path` e tornar os caminhos do SDK Vulkan configuráveis.
  2. Conferir `.gitignore` para não expor tokens ou arquivos locais.
  3. Criar `README.md` com instruções de compilação do `llama.cpp` com Vulkan no macOS.

## Preparação para GitHub
* **Portabilidade:** Caminhos fixos substituídos por `FileManager.default.homeDirectoryForCurrentUser.path`, com `README.md` e `.gitignore` configurados na raiz do repositório.

## Preparação para GitHub
* **Portabilidade:** Caminhos fixos substituídos por `FileManager.default.homeDirectoryForCurrentUser.path`, com `README.md` e `.gitignore` configurados na raiz do repositório.

* **Execução Direta Sem Narração Vazia (`AGENT.md` + `TaylorAgentTools.swift`):** Proíbe blocos `bash` vazios e obriga o modelo a emitir `[TOOL: read_file]` / `[TOOL: patch_file]` imediatamente ao analisar ou programar.

* **Identidade Atualizada (`SOUL.md`):** Atualizado para o nome oficial **Taylor**, removendo referências antigas de projeto.

* **Workspaces de Bots por Projeto & Tela Limpa (`ContentView.swift`):** Adicionado gerenciador `TaylorBotWorkspace` na barra lateral para vincular e alternar bots por diretório de projeto e removidos botões redundantes do centro da tela inicial.

* **Navegação em Duas Telas na Barra Lateral (`ProjectContextSidebar`):** Tela inicial exibe `MEUS BOTS` com criação vinculada a pastas e exclusão limpa; ao selecionar um bot, a barra alterna para o workspace exclusivo com botão `← Bots`, editores `SOUL`/`AGENT`/`MEMORY`, arquivos anexados salvos por bot e restauração contínua do histórico de chat.

* **Compilação Temporária Isolada (`TaylorAgentTools.swift`):** Os comandos `self_evolve` e `check_build` compilam em `/tmp/TaylorAgentBuild` e removem a pasta temporária logo após validar o build, evitando lock no HD externo e mantendo zero uso extra de SSD.

* **Bolha Única Contínua no Loop Agêntico (`ContentView.swift`):** Todas as etapas de ferramentas (`toolSteps`) e blocos de raciocínio (`thinking`) de uma mesma tarefa são consolidados em uma única mensagem do assistente, mantendo a linha de pensamento contínua.

* **Auto-Recompilação e Reinício (`rebuildAndRestartSelf`):** Botão de martelo (`hammer.fill`) exibido exclusivamente em builds `DEBUG` quando `Taylor.xcodeproj` existe no disco, permitindo recompilar e reiniciar o app após uso do `self_evolve` sem depender do Xcode aberto (oculto automaticamente em builds `Release`).
