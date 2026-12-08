# CONTEXTO TÉCNICO E ARQUITETURA DO PROJETO — SwiftCoderChat

## 1. Visão Geral e Objetivo
O **SwiftCoderChat** é um cliente nativo para macOS desenvolvido em SwiftUI e AppKit que funciona como um assistente de engenharia de software local acelerado por GPU, sem depender de nuvem ou servidores externos. Ele inicia automaticamente o motor `llama-server` (compilado com suporte a Vulkan/MoltenVK) e oferece uma interface minimalista em paleta pastel com gestão de contexto isolada por projeto (`SOUL.md` e `AGENT.md`).

---

## 2. Mapa Completo de Pastas e Caminhos Absolutos no Sistema

### A. Diretório Raiz do Projeto Atual
* **Pasta Raiz:** `/Users/rei/Desktop/SwiftCoderChat`
* **Arquivo Principal da Interface e Lógica:** `/Users/rei/Desktop/SwiftCoderChat/SwiftCoderChat/ContentView.swift`
* **Arquivo de Entrada do App:** `/Users/rei/Desktop/SwiftCoderChat/SwiftCoderChat/SwiftCoderChatApp.swift`
* **Arquivo de Contexto Técnico (Este Documento):** `/Users/rei/Desktop/SwiftCoderChat/CONTEXTO.md`
* **Arquivos de Contexto Dinâmico (Lidos pela Sidebar):**
  * `/Users/rei/Desktop/SwiftCoderChat/SOUL.md` (Tom, estilo e personalidade do assistente neste projeto)
  * `/Users/rei/Desktop/SwiftCoderChat/AGENT.md` (Regras técnicas estritas e arquitetura deste projeto)

### B. Motor de Inferência (llama.cpp + Vulkan)
* **Repositório Compilado:** `/Users/rei/llama.cpp`
* **Executável do Servidor (`llama-server`):** `/Users/rei/llama.cpp/build/bin/llama-server`
* **Bibliotecas Dinâmicas Linkadas:** `/Users/rei/llama.cpp/build/bin/libggml-vulkan.1.2.0.dylib`, `libvulkan.1.dylib`, `libMoltenVK.dylib`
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
  * Contém atalhos `.gguf` (0 KB) apontando para os blobs reais no `Hd Servidor` sem duplicar arquivos e sem espaços no caminho.
  * Exemplos ativos: `/Users/rei/ModelosIA/qwen2.5-coder-7b.gguf` e `/Users/rei/ModelosIA/qwen3.5-9b.gguf`.

---

## 3. Configuração de Hardware e Aceleração GPU
* **Parâmetros de Execução do `llama-server`:**
  `--models-dir /Users/rei/ModelosIA --device Vulkan0 -ngl 99 -c 4096 --flash-attn off --port 8080`
* **Flag `--device Vulkan0` e `-ngl 99`:** Força o uso da placa **AMD Radeon RX 580 (8 GB)** via Vulkan/MoltenVK em vez do backend Metal 2 (`MTL0`), elevando a velocidade de `3.2 tk/s` para **`~20.9 tk/s`**.
* **Modo Router (`--models-dir`):** Permite listar todos os modelos `.gguf` da pasta `/Users/rei/ModelosIA` e alternar entre eles dinamicamente pelo menu da interface sem reiniciar o aplicativo.
* **Verificação de Uso da GPU:**
  * Velocidade esperada na GPU AMD: **> 15 a 40 tk/s** (o indicador `tk/s` na interface fica verde acima de `15 tk/s`).
  * Velocidade em CPU (fallback de erro): **~2 a 4 tk/s**.

---

## 4. Preferências Obrigatórias de Desenvolvimento e Automação

### A. Regra de Ouro: Modificação de Arquivos EXCLUSIVAMENTE via Python 3
* **Nunca** gere blocos de código parcial pedindo para o usuário copiar e colar manualmente no Xcode, pois a interface web e a área de transferência corrompem caracteres especiais (`\"`, `\(`, crases triplas e indentação).
* **Sempre** forneça um bloco executável `bash` contendo um script `python3` atômico e auto-verificável que lê o arquivo alvo do disco, aplica a substituição exata e valida a integridade antes de salvar.
* **Checklist Obrigatório em Todo Script Python:**
  1. Usar caminhos absolutos explícitos (ex: `/Users/rei/Desktop/SwiftCoderChat/SwiftCoderChat/ContentView.swift`).
  2. Validar ocorrência única antes de substituir: `assert content.count(alvo) == 1, "Alvo não encontrado ou duplicado"`.
  3. Validar balanceamento estrutural após modificar código Swift: `assert new_content.count("{") == new_content.count("}"), "Chaves desbalanceadas"`.
  4. Usar `UnicodeScalar(96)` ou `chr(96) * 3` ao manipular crases triplas de Markdown dentro de strings Swift/Python.

### B. Padrões Técnicos Swift / macOS
* **Concorrência:** Toda atualização de propriedades `@Published` em `LocalCoderViewModel` deve ocorrer dentro da `@MainActor` (nunca diretamente no corpo síncrono de `init` ou `deinit` se disparar redesenho de view; usar `DispatchQueue.main.async` ou `Task`).
* **Design System (Paleta Pastel):**
  * Fundo principal (`bgCanvas`): `#F9F8F6` (`Color(red: 0.976, green: 0.973, blue: 0.965)`)
  * Barra lateral (`sidebarBg`): `#F3F2EF` (`Color(red: 0.953, green: 0.948, blue: 0.937)`)
  * Balão do usuário (`pastelUserBubble`): `#ECEAE5`
  * Badges e controles (`pastelBadge`): `#E8ECF1`
  * Confirmação / GPU ativa (`pastelMint`): `#DAEEE3`
  * Contexto SOUL (`pastelLavender`): `#ECE7F4`
* **Gestão de Contexto por Projeto:**
  * Cada projeto selecionado no seletor superior carrega e salva seus próprios arquivos `SOUL.md` e `AGENT.md` diretamente na pasta raiz daquele projeto.
  * O `LocalCoderViewModel` concatena automaticamente `SOUL.md` + `AGENT.md` no prompt de sistema (`role: "system"`) a cada mensagem enviada.
* **Sem Homebrew:** O ambiente deste Mac não utiliza Homebrew; todas as dependências e binários são compilados nativamente ou instalados via `.dmg` oficial.

---

## 5. Como Adicionar Novos Modelos no Futuro
Sempre que baixar um novo modelo pelo Ollama no `/Volumes/Hd Servidor/OllamaModels`, execute o comando abaixo para criar o link simbólico em `/Users/rei/ModelosIA` e clique em **"Recarregar modelos"** no menu do chat:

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
