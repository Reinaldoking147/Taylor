# Taylor — Native macOS Local AI Coding Agent

**Taylor** é um agente autônomo e cliente nativo SwiftUI para macOS alimentado pelo `llama.cpp` (`llama-server`), com suporte a GPU Apple Silicon Metal, visão multimodal, transcrição local via voz e ferramentas estilo Hermes.

---

## Downloads & Links Rápidos

Os links diretos para os componentes e modelos recomendados (que podem ser salvos em `~/ModelosIA/`) estão listados a seguir:

### 1. Aplicação e Motores de Inferência
* **Taylor (Repositório & Releases):** [https://github.com](https://github.com)
* **llama.cpp (Servidor LLM Obrigatório):** [https://github.com](https://github.com)
* **whisper.cpp (Transcrição de Voz Opcional):** [https://github.com](https://github.com) ([Modelo base](https://huggingface.co))

### 2. Modelos GGUF Recomendados
* **Codificação Swift/Python (7B):** [Qwen2.5-Coder-7B-Instruct-Q4_K_M.gguf](https://huggingface.co)
* **Raciocínio Profundo & Visão (9B):** [Qwen3.5-9B-Q4_K_M.gguf](https://huggingface.co)
* **Modelo Rápido e Leve (4B):** [Qwen3.5-4B-Q4_K_M.gguf](https://huggingface.co)
* **Projetor Multimodal de Visão:** [mmproj-BF16.gguf](https://huggingface.co)

---

## Principais Recursos e Instalação

- **Inferência 100% Local:** Conexão direta com o `llama-server` em `http://localhost:8080`.
- **Ferramentas do Agente:** Leitura/edição de arquivos, execução de terminal/Python, buscas na web, habilidades reutilizáveis (`SKILL.md`) e loop automático de correção de build.
- **Requisitos:** macOS 14.0+, Xcode 15+ e os modelos configurados na pasta `~/ModelosIA/`.
