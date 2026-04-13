# PageIndex MLX

A 100% native macOS RAG (Retrieval-Augmented Generation) application that runs entirely on Apple Silicon. Built with Swift and MLX, it enables document indexing and conversational AI without any Python dependencies.

![macOS](https://img.shields.io/badge/macOS-14%2B-purple)
![Swift](https://img.shields.io/badge/Swift-5.10-blue)
![MLX](https://img.shields.io/badge/MLX-Apple%20Silicon-orange)

## 🌟 Features

- **100% Native Swift** — No Python backend required, runs entirely on Apple Silicon
- **Document Indexing** — Upload and index PDF documents for contextual Q&A
- **Local LLM Inference** — Run LLMs directly on your Mac using MLX
- **Dual Model Support** — Primary model + secondary "2nd Opinion" reviewer model
- **External API Support** — Optional integration with OpenAI-compatible APIs and Anthropic
- **Knowledge Graph** — Visualize document relationships in an interactive node graph
- **Chat Interface** — Clean, modern chat UI with streaming responses
- **Privacy-First** — All processing happens locally on your device

## 🏗️ Project Structure

```
PageIndexMLX/
├── Sources/
│   ├── Engine/                  # Core MLX engine (shared library)
│   │   └── NativeMLXEngine.swift
│   ├── PageIndexMLX/            # macOS GUI application
│   │   ├── App.swift            # App entry point & window management
│   │   ├── ContentView.swift    # Main chat interface
│   │   └── DocumentGraphWindow.swift  # Knowledge graph visualization
│   └── PageIndexCLI/            # Command-line interface
│       └── PageIndexCLI.swift
├── Package.swift                # Swift Package Manager configuration
└── .gitignore
```

## 🛠️ Technologies Used

| Technology | Purpose |
|------------|---------|
| **Swift 5.10** | Primary programming language |
| **SwiftUI** | macOS GUI framework |
| **MLX** | Apple's ML framework for Apple Silicon |
| **swift-transformers** | Hugging Face Transformers for Swift |
| **swift-huggingface** | Hugging Face API integration |
| **Swift Package Manager** | Dependency management |

### Minimum Requirements

- macOS 14.0 (Sonoma) or later
- Apple Silicon Mac (M1, M2, M3, M4)

## 🚀 Getting Started

### Build

```bash
swift build
```

### Run the macOS App

```bash
swift run PageIndexMLX
```

### Run the CLI

```bash
swift run PageIndexCLI
```

## 📖 Usage

### 1. Download a Model

The app downloads models directly from HuggingFace. Recommended models for Apple Silicon:
- `mlx-community/Llama-3.2-3B-Instruct-4bit`
- `mlx-community/Qwen2.5-3B-Instruct-4bit`
- `mlx-community/Mistral-7B-Instruct-v0.3-4bit`

### 2. Upload Documents

Click **"Upload & Index"** in the sidebar to select PDF documents. The app will index the content for contextual retrieval.

### 3. Ask Questions

Type your question in the chat input. The AI will search your documents and provide answers with citations.

### 4. Enable 2nd Opinion

Toggle the **"2nd Opinion"** button to run a secondary model that reviews the primary response for accuracy.

### 5. Knowledge Graph

Click **"View Node Graph"** to visualize relationships between indexed documents.

## ⚙️ Configuration

### Model Settings

Access model settings via the "Models" button in the header:
- **Local Mode** — Run models on-device using MLX
- **API Mode** — Use external LLM APIs (OpenAI-compatible or Anthropic)

### API Configuration

When using API mode, configure:
- Base URL (e.g., `https://api.openai.com/v1`)
- Model name (e.g., `gpt-4o`)
- API Key

## 📦 Dependencies

- [mlx-swift-lm](https://github.com/ml-explore/mlx-swift-lm) — MLX Language Models
- [swift-transformers](https://github.com/huggingface/swift-transformers) — Hugging Face Transformers
- [swift-huggingface](https://github.com/huggingface/swift-huggingface) — Hugging Face API Client

## 📄 License

MIT License

## 🤝 Contributing

Contributions are welcome! Please open an issue or submit a pull request.