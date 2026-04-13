import Foundation
import Engine

// MARK: - ANSI Color Codes for Terminal Output

enum ANSIColor {
    static let reset   = "\u{001B}[0m"
    static let bold    = "\u{001B}[1m"
    static let dim     = "\u{001B}[2m"
    static let italic  = "\u{001B}[3m"
    
    static let red     = "\u{001B}[31m"
    static let green   = "\u{001B}[32m"
    static let yellow  = "\u{001B}[33m"
    static let blue    = "\u{001B}[34m"
    static let magenta = "\u{001B}[35m"
    static let cyan    = "\u{001B}[36m"
    static let white   = "\u{001B}[37m"
    static let gray    = "\u{001B}[90m"
    
    static let bgBlue  = "\u{001B}[44m"
    static let bgGreen = "\u{001B}[42m"
    static let bgAmber = "\u{001B}[43m"
}

// MARK: - CLI Runner

@MainActor
final class CLIRunner {
    let engine = NativeMLXEngine()
    var secondOpinionEnabled = false
    
    func run() async {
        printBanner()
        printHelp()
        
        while true {
            printPrompt()
            guard let input = readLine()?.trimmingCharacters(in: .whitespaces) else {
                continue
            }
            guard !input.isEmpty else { continue }
            
            if input.hasPrefix("/") {
                await handleCommand(input)
            } else {
                await handleQuery(input)
            }
        }
    }
    
    // MARK: - Banner & Help
    
    func printBanner() {
        let line = String(repeating: "═", count: 60)
        print()
        print("\(ANSIColor.blue)\(ANSIColor.bold)╔\(line)╗\(ANSIColor.reset)")
        print("\(ANSIColor.blue)\(ANSIColor.bold)║\(ANSIColor.reset)\(ANSIColor.cyan)\(ANSIColor.bold)  ⚡ PageIndex MLX — CLI Edition                           \(ANSIColor.reset)\(ANSIColor.blue)\(ANSIColor.bold)║\(ANSIColor.reset)")
        print("\(ANSIColor.blue)\(ANSIColor.bold)║\(ANSIColor.reset)\(ANSIColor.gray)  100% Native Swift · Apple Silicon RAG · On-Device LLM     \(ANSIColor.reset)\(ANSIColor.blue)\(ANSIColor.bold)║\(ANSIColor.reset)")
        print("\(ANSIColor.blue)\(ANSIColor.bold)╚\(line)╝\(ANSIColor.reset)")
        print()
    }
    
    func printHelp() {
        print("\(ANSIColor.bold)Commands:\(ANSIColor.reset)")
        print("  \(ANSIColor.cyan)/help\(ANSIColor.reset)                     — Show this help")
        print("  \(ANSIColor.cyan)/load <repo>\(ANSIColor.reset)              — Load model into primary slot (e.g. /load mlx-community/Qwen2.5-3B-Instruct-4bit)")
        print("  \(ANSIColor.cyan)/load2 <repo>\(ANSIColor.reset)             — Load model into secondary (2nd Opinion) slot")
        print("  \(ANSIColor.cyan)/api <slot> <url> <model> [key]\(ANSIColor.reset) — Configure API slot (slot: 1 or 2)")
        print("  \(ANSIColor.cyan)/unload [1|2]\(ANSIColor.reset)             — Unload model from slot (default: primary)")
        print("  \(ANSIColor.cyan)/models\(ANSIColor.reset)                   — List cached local models")
        print("  \(ANSIColor.cyan)/status\(ANSIColor.reset)                   — Show engine and slot status")
        print("  \(ANSIColor.cyan)/index <path.pdf>\(ANSIColor.reset)         — Index a PDF document")
        print("  \(ANSIColor.cyan)/docs\(ANSIColor.reset)                     — List indexed documents")
        print("  \(ANSIColor.cyan)/select <id|all>\(ANSIColor.reset)          — Select documents for querying")
        print("  \(ANSIColor.cyan)/deselect <id|all>\(ANSIColor.reset)        — Deselect documents")
        print("  \(ANSIColor.cyan)/delete <doc_id>\(ANSIColor.reset)          — Delete indexed document")
        print("  \(ANSIColor.cyan)/2nd [on|off]\(ANSIColor.reset)             — Toggle 2nd Opinion mode")
        print("  \(ANSIColor.cyan)/generate <prompt>\(ANSIColor.reset)        — Direct generation (no RAG)")
        print("  \(ANSIColor.cyan)/quit\(ANSIColor.reset)                     — Exit")
        print()
        print("  \(ANSIColor.dim)Type any text without / prefix to query your indexed documents.\(ANSIColor.reset)")
        print()
    }
    
    func printPrompt() {
        let slotInfo1 = slotStatusStr(engine.primarySlot, label: "1°")
        let slotInfo2 = slotStatusStr(engine.secondarySlot, label: "2°")
        let secondOpinion = secondOpinionEnabled && engine.canSecondOpinion ? " \(ANSIColor.yellow)⚡2nd\(ANSIColor.reset)" : ""
        print("\(ANSIColor.dim)[\(slotInfo1) | \(slotInfo2)\(secondOpinion)\(ANSIColor.dim)]\(ANSIColor.reset)")
        print("\(ANSIColor.green)\(ANSIColor.bold)❯\(ANSIColor.reset) ", terminator: "")
        fflush(stdout)
    }
    
    func slotStatusStr(_ slot: ModelSlot, label: String) -> String {
        let isReady = slot.isReady
        let icon = isReady ? "●" : "○"
        let color = isReady ? ANSIColor.green : ANSIColor.gray
        let name: String
        if slot.engineMode == .externalAPI {
            name = slot.externalModelName.isEmpty ? "no API" : slot.externalModelName
        } else {
            name = slot.isModelLoaded ? slot.activeModelName : "empty"
        }
        return "\(color)\(icon) \(label) \(name)\(ANSIColor.reset)"
    }
    
    // MARK: - Command Handler
    
    func handleCommand(_ input: String) async {
        let parts = input.components(separatedBy: " ")
        let command = parts[0].lowercased()
        
        switch command {
        case "/help":
            printHelp()
            
        case "/quit", "/exit", "/q":
            print("\(ANSIColor.dim)Goodbye!\(ANSIColor.reset)")
            exit(0)
            
        case "/models":
            let models = engine.getLocalModels()
            if models.isEmpty {
                print("\(ANSIColor.yellow)No cached models found.\(ANSIColor.reset)")
            } else {
                print("\(ANSIColor.bold)Cached Models (\(models.count)):\(ANSIColor.reset)")
                for model in models {
                    let isPrimary = engine.primarySlot.activeModelName.contains(model.split(separator: "/").last.map(String.init) ?? "") && engine.primarySlot.isModelLoaded
                    let isSecondary = engine.secondarySlot.activeModelName.contains(model.split(separator: "/").last.map(String.init) ?? "") && engine.secondarySlot.isModelLoaded
                    var badges = ""
                    if isPrimary { badges += " \(ANSIColor.blue)[1°]\(ANSIColor.reset)" }
                    if isSecondary { badges += " \(ANSIColor.yellow)[2°]\(ANSIColor.reset)" }
                    print("  \(ANSIColor.cyan)•\(ANSIColor.reset) \(model)\(badges)")
                }
            }
            
        case "/status":
            printStatus()
            
        case "/load":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /load <huggingface-repo>\(ANSIColor.reset)")
                return
            }
            let repo = parts[1...].joined(separator: " ")
            print("\(ANSIColor.dim)Loading primary model: \(repo)...\(ANSIColor.reset)")
            await engine.loadModel(repo, into: engine.primarySlot)
            if engine.primarySlot.isModelLoaded {
                print("\(ANSIColor.green)✅ Primary model loaded: \(engine.primarySlot.activeModelName)\(ANSIColor.reset)")
            } else {
                print("\(ANSIColor.red)❌ Failed: \(engine.primarySlot.loadingProgress)\(ANSIColor.reset)")
            }
            
        case "/load2":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /load2 <huggingface-repo>\(ANSIColor.reset)")
                return
            }
            let repo = parts[1...].joined(separator: " ")
            print("\(ANSIColor.dim)Loading secondary model: \(repo)...\(ANSIColor.reset)")
            await engine.loadModel(repo, into: engine.secondarySlot)
            if engine.secondarySlot.isModelLoaded {
                print("\(ANSIColor.green)✅ 2nd Opinion model loaded: \(engine.secondarySlot.activeModelName)\(ANSIColor.reset)")
            } else {
                print("\(ANSIColor.red)❌ Failed: \(engine.secondarySlot.loadingProgress)\(ANSIColor.reset)")
            }
            
        case "/api":
            handleAPIConfig(parts)
            
        case "/unload":
            let slotNum = parts.count >= 2 ? parts[1] : "1"
            if slotNum == "2" {
                engine.secondarySlot.unload()
                print("\(ANSIColor.yellow)Secondary model unloaded.\(ANSIColor.reset)")
            } else {
                engine.primarySlot.unload()
                print("\(ANSIColor.yellow)Primary model unloaded.\(ANSIColor.reset)")
            }
            
        case "/index":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /index <path/to/file.pdf>\(ANSIColor.reset)")
                return
            }
            let path = parts[1...].joined(separator: " ")
            await indexDocument(path)
            
        case "/docs":
            listDocuments()
            
        case "/select":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /select <doc_id|all>\(ANSIColor.reset)")
                return
            }
            if parts[1] == "all" {
                for doc in engine.documents {
                    engine.selectedDocIDs.insert(doc.id)
                }
                print("\(ANSIColor.green)All \(engine.documents.count) documents selected.\(ANSIColor.reset)")
            } else {
                let id = parts[1]
                if engine.documents.contains(where: { $0.id == id }) {
                    engine.selectedDocIDs.insert(id)
                    print("\(ANSIColor.green)Document selected.\(ANSIColor.reset)")
                } else {
                    // Try matching by index
                    if let idx = Int(id), idx > 0, idx <= engine.documents.count {
                        let doc = engine.documents[idx - 1]
                        engine.selectedDocIDs.insert(doc.id)
                        print("\(ANSIColor.green)Selected: \(doc.name)\(ANSIColor.reset)")
                    } else {
                        print("\(ANSIColor.red)Document not found. Use /docs to see IDs.\(ANSIColor.reset)")
                    }
                }
            }
            
        case "/deselect":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /deselect <doc_id|all>\(ANSIColor.reset)")
                return
            }
            if parts[1] == "all" {
                engine.selectedDocIDs.removeAll()
                print("\(ANSIColor.yellow)All documents deselected.\(ANSIColor.reset)")
            } else {
                engine.selectedDocIDs.remove(parts[1])
                print("\(ANSIColor.yellow)Document deselected.\(ANSIColor.reset)")
            }
            
        case "/delete":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /delete <doc_id>\(ANSIColor.reset)")
                return
            }
            engine.deleteDocument(parts[1])
            print("\(ANSIColor.yellow)Document deleted.\(ANSIColor.reset)")
            
        case "/2nd":
            if parts.count >= 2 {
                secondOpinionEnabled = (parts[1] == "on")
            } else {
                secondOpinionEnabled.toggle()
            }
            if secondOpinionEnabled && !engine.canSecondOpinion {
                print("\(ANSIColor.yellow)⚠ 2nd Opinion enabled but secondary model not loaded. Load one with /load2.\(ANSIColor.reset)")
            } else {
                print("2nd Opinion: \(secondOpinionEnabled ? "\(ANSIColor.green)ON" : "\(ANSIColor.gray)OFF")\(ANSIColor.reset)")
            }
            
        case "/generate":
            guard parts.count >= 2 else {
                print("\(ANSIColor.red)Usage: /generate <prompt>\(ANSIColor.reset)")
                return
            }
            let prompt = parts[1...].joined(separator: " ")
            await directGenerate(prompt)
            
        default:
            print("\(ANSIColor.red)Unknown command: \(command). Type /help for available commands.\(ANSIColor.reset)")
        }
    }
    
    // MARK: - API Configuration
    
    func handleAPIConfig(_ parts: [String]) {
        // /api <slot: 1|2> <url> <model> [key]
        guard parts.count >= 4 else {
            print("\(ANSIColor.red)Usage: /api <1|2> <base_url> <model_name> [api_key]\(ANSIColor.reset)")
            print("\(ANSIColor.dim)Example: /api 1 http://localhost:1234/v1 qwen2.5-3b-instruct\(ANSIColor.reset)")
            return
        }
        
        let slot = parts[1] == "2" ? engine.secondarySlot : engine.primarySlot
        let slotLabel = parts[1] == "2" ? "Secondary" : "Primary"
        slot.engineMode = .externalAPI
        slot.apiBaseURL = parts[2]
        slot.externalModelName = parts[3]
        if parts.count >= 5 {
            slot.apiKey = parts[4]
        }
        
        print("\(ANSIColor.green)✅ \(slotLabel) configured as API: \(slot.apiBaseURL) → \(slot.externalModelName)\(ANSIColor.reset)")
    }
    
    // MARK: - Status
    
    func printStatus() {
        print()
        print("\(ANSIColor.bold)Engine Status:\(ANSIColor.reset)")
        print("  Context Window: \(engine.contextWindowSize) tokens")
        print("  Max Output:     \(engine.maxOutputTokens) tokens")
        print("  Documents:      \(engine.documents.count) indexed, \(engine.selectedDocIDs.count) selected")
        print("  2nd Opinion:    \(secondOpinionEnabled ? "\(ANSIColor.green)ON" : "\(ANSIColor.gray)OFF")\(ANSIColor.reset)")
        print("  Can 2nd Opinion: \(engine.canSecondOpinion ? "\(ANSIColor.green)YES" : "\(ANSIColor.red)NO")\(ANSIColor.reset)")
        print()
        printSlotStatus(engine.primarySlot, label: "Primary (1°)")
        printSlotStatus(engine.secondarySlot, label: "Secondary (2°)")
        print()
    }
    
    func printSlotStatus(_ slot: ModelSlot, label: String) {
        let modeStr = slot.engineMode == .local ? "Local MLX" : "External API"
        print("  \(ANSIColor.bold)\(label):\(ANSIColor.reset)")
        print("    Mode:   \(modeStr)")
        if slot.engineMode == .externalAPI {
            print("    URL:    \(slot.apiBaseURL)")
            print("    Model:  \(slot.externalModelName)")
            print("    Key:    \(slot.apiKey.isEmpty ? "(none)" : "****\(String(slot.apiKey.suffix(4)))")")
        } else {
            print("    Model:  \(slot.isModelLoaded ? slot.activeModelName : "(none)")")
            print("    Ready:  \(slot.isReady ? "\(ANSIColor.green)YES" : "\(ANSIColor.red)NO")\(ANSIColor.reset)")
        }
    }
    
    // MARK: - Document Indexing
    
    func indexDocument(_ path: String) async {
        let expandedPath = (path as NSString).expandingTildeInPath
        let fm = FileManager.default
        
        guard fm.fileExists(atPath: expandedPath) else {
            print("\(ANSIColor.red)File not found: \(expandedPath)\(ANSIColor.reset)")
            return
        }
        
        guard expandedPath.lowercased().hasSuffix(".pdf") else {
            print("\(ANSIColor.red)Only PDF files are supported.\(ANSIColor.reset)")
            return
        }
        
        guard engine.primarySlot.isReady else {
            print("\(ANSIColor.red)Primary model must be loaded to index documents. Use /load first.\(ANSIColor.reset)")
            return
        }
        
        print("\(ANSIColor.dim)Indexing: \(expandedPath)\(ANSIColor.reset)")
        
        let docId = await engine.indexDocument(filePath: expandedPath) { status in
            print("  \(ANSIColor.gray)\(status)\(ANSIColor.reset)")
        }
        
        engine.selectedDocIDs.insert(docId)
        
        if let doc = engine.documents.first(where: { $0.id == docId }) {
            print("\(ANSIColor.green)✅ Indexed \"\(doc.name)\" — \(doc.pageCount) pages. Auto-selected for querying.\(ANSIColor.reset)")
        }
    }
    
    // MARK: - Document Listing
    
    func listDocuments() {
        if engine.documents.isEmpty {
            print("\(ANSIColor.yellow)No documents indexed.\(ANSIColor.reset)")
            return
        }
        
        print("\(ANSIColor.bold)Indexed Documents:\(ANSIColor.reset)")
        for (i, doc) in engine.documents.enumerated() {
            let selected = engine.selectedDocIDs.contains(doc.id)
            let check = selected ? "\(ANSIColor.green)✓" : "\(ANSIColor.gray)○"
            print("  \(check)\(ANSIColor.reset) \(ANSIColor.bold)\(i + 1).\(ANSIColor.reset) \(doc.name) (\(doc.pageCount) pages)")
            print("     \(ANSIColor.dim)ID: \(doc.id)\(ANSIColor.reset)")
        }
    }
    
    // MARK: - Direct Generation (no RAG)
    
    func directGenerate(_ prompt: String) async {
        guard engine.primarySlot.isReady else {
            print("\(ANSIColor.red)No model loaded. Use /load or /api to configure.\(ANSIColor.reset)")
            return
        }
        
        print()
        print("\(ANSIColor.blue)\(ANSIColor.bold)┌─ \(engine.primarySlot.displayName)\(ANSIColor.reset)")
        
        let (response, stats) = await engine.generate(prompt: prompt) { chunk in
            print(chunk, terminator: "")
            fflush(stdout)
        }
        
        // If no onChunk fired (shouldn't happen), print the full response
        if response.isEmpty == false {
            // onChunk already printed token by token
        }
        
        print()
        print("\(ANSIColor.dim)└─ TTFT: \(String(format: "%.2fs", stats.timeToFirstToken)) | Speed: \(String(format: "%.1f", stats.generationSpeed)) t/s\(ANSIColor.reset)")
        print()
    }
    
    // MARK: - RAG Query
    
    func handleQuery(_ text: String) async {
        guard engine.primarySlot.isReady else {
            print("\(ANSIColor.red)No model loaded. Use /load or /api 1 to configure primary model.\(ANSIColor.reset)")
            return
        }
        
        guard !engine.selectedDocIDs.isEmpty else {
            print("\(ANSIColor.yellow)No documents selected. Use /docs to list and /select to select.\(ANSIColor.reset)")
            return
        }
        
        let useSecondOpinion = secondOpinionEnabled && engine.canSecondOpinion
        
        print()
        print("\(ANSIColor.blue)\(ANSIColor.bold)┌─ Primary: \(engine.primarySlot.displayName)\(ANSIColor.reset)")
        
        var primaryDone = false
        
        let result = await engine.query(
            queryText: text,
            selectedDocIDs: engine.selectedDocIDs,
            secondOpinion: useSecondOpinion,
            onChunk: { chunk in
                print(chunk, terminator: "")
                fflush(stdout)
            },
            onReviewChunk: useSecondOpinion ? { chunk in
                if !primaryDone {
                    primaryDone = true
                    print()
                    if let stats = nil as GenerationStats? {
                        print("\(ANSIColor.dim)└─ TTFT: \(String(format: "%.2fs", stats.timeToFirstToken)) | Speed: \(String(format: "%.1f", stats.generationSpeed)) t/s\(ANSIColor.reset)")
                    }
                    print()
                    print("\(ANSIColor.yellow)\(ANSIColor.bold)┌─ 🔍 2nd Opinion: \(self.engine.secondarySlot.displayName)\(ANSIColor.reset)")
                }
                print(chunk, terminator: "")
                fflush(stdout)
            } : nil
        )
        
        print()
        
        // Print primary stats
        if let stats = result.primaryStats {
            if !useSecondOpinion || !primaryDone {
                print("\(ANSIColor.dim)└─ TTFT: \(String(format: "%.2fs", stats.timeToFirstToken)) | Speed: \(String(format: "%.1f", stats.generationSpeed)) t/s\(ANSIColor.reset)")
            }
        }
        
        // Print review stats
        if let reviewStats = result.reviewStats {
            print("\(ANSIColor.dim)└─ Review TTFT: \(String(format: "%.2fs", reviewStats.timeToFirstToken)) | Speed: \(String(format: "%.1f", reviewStats.generationSpeed)) t/s\(ANSIColor.reset)")
        }
        
        print()
    }
}

// MARK: - Entry Point

@main
struct PageIndexCLI {
    static func main() async {
        let runner = await CLIRunner()
        await runner.run()
    }
}
