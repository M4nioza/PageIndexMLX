import Foundation
import Combine
import MLX
import MLXLMCommon
import MLXLLM
import MLXVLM
import MLXHuggingFace
@preconcurrency import Tokenizers
import Hub
import HuggingFace
import PDFKit

public struct GenerationStats: Equatable {
    public var timeToFirstToken: TimeInterval
    public var generationSpeed: Double
    public init(timeToFirstToken: TimeInterval, generationSpeed: Double) {
        self.timeToFirstToken = timeToFirstToken
        self.generationSpeed = generationSpeed
    }
}

public enum EngineMode: String, Codable {
    case local
    case externalAPI
}

public enum APIType: String, Codable {
    case openAICompatible
    case anthropic
}

// MARK: - Model Slot

/// Represents a single model slot (primary or secondary) with independent local/API configuration.
@MainActor
public class ModelSlot: ObservableObject {
    public let slotName: String  // "primary" or "secondary" — used for UserDefaults keys
    
    // Model state
    @Published public var isModelLoaded = false
    @Published public var activeModelName = ""
    @Published public var isEngineReady = false
    @Published public var loadingProgress = ""
    
    // Mode & API Configuration
    @Published public var engineMode: EngineMode = .local {
        didSet { UserDefaults.standard.set(engineMode.rawValue, forKey: "\(slotName)_engineMode") }
    }
    @Published public var apiType: APIType = .openAICompatible {
        didSet { UserDefaults.standard.set(apiType.rawValue, forKey: "\(slotName)_apiType") }
    }
    @Published public var apiBaseURL: String = "http://localhost:1234/v1" {
        didSet { UserDefaults.standard.set(apiBaseURL, forKey: "\(slotName)_apiBaseURL") }
    }
    @Published public var apiKey: String = "" {
        didSet { UserDefaults.standard.set(apiKey, forKey: "\(slotName)_apiKey") }
    }
    @Published public var externalModelName: String = "local-model" {
        didSet { UserDefaults.standard.set(externalModelName, forKey: "\(slotName)_externalModelName") }
    }
    
    // Model Discovery
    @Published public var availableExternalModels: [String] = []
    @Published public var fetchingExternalModels: Bool = false
    @Published public var externalModelFetchError: String? = nil
    
    public var modelContainer: ModelContainer?
    
    /// Display label for the slot (used in header, bubbles, etc.)
    public var displayName: String {
        if engineMode == .externalAPI {
            return externalModelName.isEmpty ? "API (\(slotName))" : externalModelName
        }
        return activeModelName.isEmpty ? "No model" : activeModelName
    }
    
    /// Whether this slot is ready to generate
    public var isReady: Bool {
        if engineMode == .externalAPI {
            return !externalModelName.isEmpty
        }
        return isEngineReady && modelContainer != nil
    }
    
    public init(slotName: String) {
        self.slotName = slotName
        restoreSettings()
    }
    
    private func restoreSettings() {
        if let modeStr = UserDefaults.standard.string(forKey: "\(slotName)_engineMode"),
           let mode = EngineMode(rawValue: modeStr) {
            engineMode = mode
        }
        if let typeStr = UserDefaults.standard.string(forKey: "\(slotName)_apiType"),
           let type = APIType(rawValue: typeStr) {
            apiType = type
        }
        if let url = UserDefaults.standard.string(forKey: "\(slotName)_apiBaseURL") {
            apiBaseURL = url
        }
        if let key = UserDefaults.standard.string(forKey: "\(slotName)_apiKey") {
            apiKey = key
        }
        if let model = UserDefaults.standard.string(forKey: "\(slotName)_externalModelName") {
            externalModelName = model
        }
    }
    
    public func unload() {
        modelContainer = nil
        activeModelName = ""
        isModelLoaded = false
        isEngineReady = false
        loadingProgress = "Model unloaded"
    }
}

@MainActor
public class NativeMLXEngine: ObservableObject {
    // Dual model slots
    @Published public var primarySlot: ModelSlot
    @Published public var secondarySlot: ModelSlot
    
    // Engine configurations
    @Published public var contextWindowSize: Int = 16384
    @Published public var maxOutputTokens: Int = 1000
    @Published public var isGenerating: Bool = false
    @Published public var cancelGeneration: Bool = false
    
    // Document state
    @Published public var documents: [DocumentInfo] = []
    @Published public var activeRAGNodes: [String: Set<Int>] = [:]
    @Published public var selectedDocIDs: Set<String> = []
    
    // Backward compatibility computed properties
    public var isModelLoaded: Bool { primarySlot.isModelLoaded }
    public var activeModelName: String { primarySlot.activeModelName }
    public var isEngineReady: Bool { primarySlot.isEngineReady }
    public var loadingProgress: String {
        get { primarySlot.loadingProgress }
        set { primarySlot.loadingProgress = newValue }
    }
    public var engineMode: EngineMode {
        get { primarySlot.engineMode }
        set { primarySlot.engineMode = newValue }
    }
    public var apiType: APIType {
        get { primarySlot.apiType }
        set { primarySlot.apiType = newValue }
    }
    public var apiBaseURL: String {
        get { primarySlot.apiBaseURL }
        set { primarySlot.apiBaseURL = newValue }
    }
    public var apiKey: String {
        get { primarySlot.apiKey }
        set { primarySlot.apiKey = newValue }
    }
    public var externalModelName: String {
        get { primarySlot.externalModelName }
        set { primarySlot.externalModelName = newValue }
    }
    public var availableExternalModels: [String] {
        get { primarySlot.availableExternalModels }
        set { primarySlot.availableExternalModels = newValue }
    }
    public var fetchingExternalModels: Bool {
        get { primarySlot.fetchingExternalModels }
        set { primarySlot.fetchingExternalModels = newValue }
    }
    public var externalModelFetchError: String? {
        get { primarySlot.externalModelFetchError }
        set { primarySlot.externalModelFetchError = newValue }
    }
    
    /// Whether 2nd Opinion mode can be enabled (both slots ready)
    public var canSecondOpinion: Bool {
        primarySlot.isReady && secondarySlot.isReady
    }
    
    public struct DocumentInfo: Identifiable, Codable {
        public let id: String
        public var name: String
        public var path: String
        public var pageCount: Int
        public var structure: String
        public var pageTexts: [String: String]
        public var links: [String: [Int]]? // [SourcePageNumber: [TargetPageNumbers]]
    }
    
    private let appDataDir: URL
    private let workspaceDir: URL
    
    // Combine subscriptions for forwarding slot changes
    private var primaryCancellables = Set<AnyCancellable>()
    private var secondaryCancellables = Set<AnyCancellable>()
    
    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        appDataDir = appSupport.appendingPathComponent("PageIndexApp")
        workspaceDir = appDataDir.appendingPathComponent("workspace")
        try? FileManager.default.createDirectory(at: workspaceDir, withIntermediateDirectories: true)
        
        // Initialize slots
        primarySlot = ModelSlot(slotName: "primary")
        secondarySlot = ModelSlot(slotName: "secondary")
        
        // Forward slot objectWillChange to engine objectWillChange
        primarySlot.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }.store(in: &primaryCancellables)
        
        secondarySlot.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }.store(in: &secondaryCancellables)
        
        loadSavedDocuments()
    }
    
    // MARK: - Model Management
    
    public func unloadModel() {
        primarySlot.unload()
    }
    
    public func getLocalModels() -> [String] {
        let hubDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".cache")
            .appendingPathComponent("huggingface")
            .appendingPathComponent("hub")
        
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: hubDir.path) else {
            return []
        }
        
        return contents.compactMap { folder -> String? in
            guard folder.hasPrefix("models--") else { return nil }
            let parts = folder.replacingOccurrences(of: "models--", with: "").components(separatedBy: "--")
            if parts.count >= 2 {
                return "\(parts[0])/\(parts[1...].joined(separator: "--"))"
            }
            return folder
        }
    }
    
    /// Architecture name fragments that identify Vision-Language Models.
    /// These must be routed through VLMModelFactory instead of LLMModelFactory.
    private static let vlmArchitectureHints: [String] = [
        "qwen2.5-vl", "qwen2-vl", "qwen2_5_vl", "qwen2_vl",
        "llava", "idefics", "paligemma", "moondream",
        "internvl", "phi-3-vision", "phi3vision", "smolvlm"
    ]

    private func isVLMModel(_ modelId: String) -> Bool {
        let lower = modelId.lowercased()
        return Self.vlmArchitectureHints.contains(where: { lower.contains($0) })
    }

    public func validateModelExists(_ modelId: String) async -> Bool {
        // First check if model is already cached locally
        let localModels = getLocalModels()
        
        // Check if model is in cache (either as full ID or just the model name)
        let modelName = modelId.split(separator: "/").last.map(String.init) ?? modelId
        let isCached = localModels.contains { model in
            model == modelId || model == modelName || model.hasSuffix(modelName)
        }
        
        if isCached {
            // Model is cached locally, no need to check network
            return true
        }
        
        // Model not in cache - try to validate on HuggingFace (may fail offline)
        let apiURL = "https://huggingface.co/api/models/\(modelId)"
        
        guard let url = URL(string: apiURL) else {
            return false
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 15
        
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                return httpResponse.statusCode == 200
            }
            return false
        } catch {
            // Network error - model not found in cache and can't reach HuggingFace
            return false
        }
    }
    
    /// Load a model into a specific slot
    public func loadModel(_ modelId: String, into slot: ModelSlot? = nil) async {
        let targetSlot = slot ?? primarySlot
        
        // First validate the model exists on HuggingFace
        targetSlot.loadingProgress = "Validating model on HuggingFace..."
        
        let exists = await validateModelExists(modelId)
        if !exists {
            targetSlot.loadingProgress = "Error: Model '\(modelId)' not found on HuggingFace. Please check the model ID and try again."
            targetSlot.isModelLoaded = false
            return
        }
        
        targetSlot.loadingProgress = "Downloading: 0%"
        targetSlot.isModelLoaded = false
        targetSlot.isEngineReady = false

        let progressHandler: (Progress) -> Void = { progress in
            Task { @MainActor in
                let percent = Int(progress.fractionCompleted * 100)
                targetSlot.loadingProgress = "Downloading: \(percent)%"
            }
        }

        do {
            if isVLMModel(modelId) {
                // --- Vision-Language Model path ---
                targetSlot.loadingProgress = "Detected VLM architecture — using VLMModelFactory..."
                let config = ModelConfiguration(id: modelId)
                targetSlot.modelContainer = try await #huggingFaceLoadModelContainer(
                    configuration: config,
                    progressHandler: progressHandler
                )
            } else {
                // --- Text-only LLM path (original behaviour) ---
                let config: ModelConfiguration
                if LLMModelFactory.shared.contains(id: modelId) {
                    config = LLMModelFactory.shared.configuration(id: modelId)
                } else {
                    config = ModelConfiguration(id: modelId)
                }
                targetSlot.modelContainer = try await #huggingFaceLoadModelContainer(
                    configuration: config,
                    progressHandler: progressHandler
                )
            }

            targetSlot.activeModelName = modelId.split(separator: "/").last.map(String.init) ?? modelId
            targetSlot.isModelLoaded = true
            targetSlot.isEngineReady = true
            targetSlot.loadingProgress = "Model ready"
        } catch {
            targetSlot.loadingProgress = "Failed: \(error.localizedDescription)"
            targetSlot.isModelLoaded = false
        }
    }
    
    public func deleteModelCache(_ repoId: String) -> Bool {
        let sanitizedRepo = repoId.replacingOccurrences(of: "/", with: "--")
        let cacheFolderName = "models--\(sanitizedRepo)"
        
        let actualCachePath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".cache")
            .appendingPathComponent("huggingface")
            .appendingPathComponent("hub")
            .appendingPathComponent(cacheFolderName)
            
        do {
            if FileManager.default.fileExists(atPath: actualCachePath.path) {
                try FileManager.default.removeItem(at: actualCachePath)
                return true
            }
        } catch {
            print("Failed to delete model cache: \(error)")
        }
        return false
    }
    
    public func fetchExternalModels(for slot: ModelSlot? = nil) async {
        let targetSlot = slot ?? primarySlot
        guard let url = URL(string: "\(targetSlot.apiBaseURL)/models") else {
            targetSlot.externalModelFetchError = "Invalid API URL"
            return
        }
        
        targetSlot.fetchingExternalModels = true
        targetSlot.externalModelFetchError = nil
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        if !targetSlot.apiKey.isEmpty {
            request.setValue("Bearer \(targetSlot.apiKey)", forHTTPHeaderField: "Authorization")
        }
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                targetSlot.externalModelFetchError = "HTTP Error: \(http.statusCode)"
                targetSlot.fetchingExternalModels = false
                return
            }
            
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let dataArray = json["data"] as? [[String: Any]] {
                
                let models = dataArray.compactMap { $0["id"] as? String }.sorted()
                
                targetSlot.availableExternalModels = models
                if let first = models.first, !models.contains(targetSlot.externalModelName) {
                    targetSlot.externalModelName = first
                }
                targetSlot.fetchingExternalModels = false
            } else {
                targetSlot.externalModelFetchError = "Failed to parse models. Server may not support /models."
                targetSlot.fetchingExternalModels = false
            }
        } catch {
            targetSlot.externalModelFetchError = "Error: \(error.localizedDescription)"
            targetSlot.fetchingExternalModels = false
        }
    }
    
    // MARK: - Generation
    
    /// Generate using a specific slot. Defaults to primary slot.
    public func generate(prompt: String, systemPrompt: String = "You are a helpful AI assistant.", temperature: Float = 0.7, onChunk: ((String) -> Void)? = nil, slot: ModelSlot? = nil) async -> (String, GenerationStats) {
        let targetSlot = slot ?? primarySlot
        
        guard targetSlot.engineMode == .local else {
            return await generateExternal(prompt: prompt, systemPrompt: systemPrompt, temperature: temperature, onChunk: onChunk, slot: targetSlot)
        }
        
        guard targetSlot.isEngineReady, let container = targetSlot.modelContainer else {
            return ("Error: Model is not loaded or engine is not ready.", GenerationStats(timeToFirstToken: 0, generationSpeed: 0))
        }
        
        // Set processing status for UI
        await MainActor.run {
            targetSlot.loadingProgress = "Processing prompt..."
        }
        
        do {
            targetSlot.loadingProgress = "Processing local prompt..."
            
            // Use ModelContainer's convenience methods with strict System Role
            let userInput = UserInput(messages: [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": prompt]
            ])
            
            let lmInput = try await container.prepare(input: userInput)
            
            // Use the AsyncStream-based generate (the modern, non-deprecated API)
            let stream = try await container.generate(
                input: lmInput,
                parameters: GenerateParameters(
                    maxTokens: maxOutputTokens,
                    maxKVSize: contextWindowSize,
                    temperature: temperature
                )
            )
            
            var output = ""
            var firstToken = true
            let startTime = Date()
            var firstTokenTime: Date?
            var tokensCount = 0
            
            for try await generation in stream {
                if cancelGeneration { break }
                
                if firstToken {
                    firstTokenTime = Date()
                    firstToken = false
                    // Update loading state when first token arrives
                    await MainActor.run {
                        targetSlot.loadingProgress = "Generating response..."
                    }
                }
                
                switch generation {
                case .chunk(let text):
                    tokensCount += 1
                    output += text
                    // Call the chunk callback to update UI in real-time on main thread
                    if let chunkHandler = onChunk {
                        let chunk = text  // Capture to avoid closure issues
                        await MainActor.run {
                            chunkHandler(chunk)
                        }
                    }
                case .info(let info):
                    // Update with token count info
                    let tokenCount = info.tokensPerSecond
                    if tokenCount > 0 {
                        await MainActor.run {
                            targetSlot.loadingProgress = String(format: "Generating: %.1f tokens/s", tokenCount)
                        }
                    }
                default:
                    break
                }
            }
            
            let ttft = firstTokenTime?.timeIntervalSince(startTime) ?? 0
            let genTime = Date().timeIntervalSince(firstTokenTime ?? Date())
            let genSpeed = genTime > 0 ? Double(tokensCount) / genTime : 0
            
            targetSlot.loadingProgress = "Generation complete."
            return (output.trimmingCharacters(in: .whitespacesAndNewlines), GenerationStats(timeToFirstToken: ttft, generationSpeed: genSpeed))
            
        } catch {
            print("MLX Generation error: \(error)")
            return ("Hardware Generation Error: \(error.localizedDescription)", GenerationStats(timeToFirstToken: 0, generationSpeed: 0))
        }
    }
    
    private func generateExternal(prompt: String, systemPrompt: String, temperature: Float, onChunk: ((String) -> Void)?, slot: ModelSlot) async -> (String, GenerationStats) {
        let targetSlot = slot
        let urlSuffix = targetSlot.apiType == .openAICompatible ? "/chat/completions" : "/messages"
        guard let url = URL(string: "\(targetSlot.apiBaseURL)\(urlSuffix)") else {
            return ("Invalid API URL configured.", GenerationStats(timeToFirstToken: 0, generationSpeed: 0))
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !targetSlot.apiKey.isEmpty {
            if targetSlot.apiType == .openAICompatible {
                request.setValue("Bearer \(targetSlot.apiKey)", forHTTPHeaderField: "Authorization")
            } else if targetSlot.apiType == .anthropic {
                request.setValue(targetSlot.apiKey, forHTTPHeaderField: "x-api-key")
                request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            }
        }
        
        var body: [String: Any] = [
            "model": targetSlot.externalModelName,
            "stream": true,
            "temperature": temperature
        ]
        
        if targetSlot.apiType == .openAICompatible {
            body["messages"] = [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": prompt]
            ]
        } else if targetSlot.apiType == .anthropic {
            body["system"] = systemPrompt
            body["messages"] = [
                ["role": "user", "content": prompt]
            ]
            body["max_tokens"] = maxOutputTokens
        }
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 60 // Allow up to 60s for time-to-first-token
        
        var output = ""
        let startTime = Date()
        var firstTokenTime: Date?
        var tokensCount = 0
        
        do {
            targetSlot.loadingProgress = "Contacting external API..."
            let (result, response) = try await URLSession.shared.bytes(for: request)
            
            if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
                var errorBody = ""
                // Just try reading a bit of error to display
                for try await line in result.lines {
                    errorBody += line
                }
                return ("API HTTP Error \(httpResponse.statusCode): \(errorBody.prefix(200))", GenerationStats(timeToFirstToken: 0, generationSpeed: 0))
            }
            
            for try await line in result.lines {
                if cancelGeneration { break }
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { continue }
                
                if trimmed.hasPrefix("data: ") {
                    let jsonString = String(trimmed.dropFirst(6))
                    // OpenAI stream ends with "[DONE]"
                    if jsonString == "[DONE]" { break }
                    
                    if let data = jsonString.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        
                        var token = ""
                        
                        if targetSlot.apiType == .openAICompatible {
                            if let choices = json["choices"] as? [[String: Any]],
                               let delta = choices.first?["delta"] as? [String: Any],
                               let content = delta["content"] as? String {
                                token = content
                            }
                        } else if targetSlot.apiType == .anthropic {
                            // Anthropic format
                            if let type = json["type"] as? String {
                                if type == "content_block_delta",
                                   let delta = json["delta"] as? [String: Any],
                                   let text = delta["text"] as? String {
                                    token = text
                                } else if type == "error" {
                                    if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
                                        token = "\n[Error: \(msg)]"
                                    }
                                }
                            }
                        }
                        
                        if !token.isEmpty {
                            if firstTokenTime == nil {
                                firstTokenTime = Date()
                            }
                            tokensCount += 1
                            output += token
                            // Dispatch to MainActor for real-time UI streaming
                            if let chunkHandler = onChunk {
                                let chunk = token
                                await MainActor.run {
                                    chunkHandler(chunk)
                                }
                            }
                        }
                    }
                }
            }
            
            let ttft = firstTokenTime?.timeIntervalSince(startTime) ?? 0
            let genTime = Date().timeIntervalSince(firstTokenTime ?? Date())
            let genSpeed = genTime > 0 ? Double(tokensCount) / genTime : 0
            
            targetSlot.loadingProgress = "Generation complete."
            return (output.trimmingCharacters(in: .whitespacesAndNewlines), GenerationStats(timeToFirstToken: ttft, generationSpeed: genSpeed))
            
        } catch {
            print("API Generation error: \(error)")
            return ("API request failed: \(error.localizedDescription)", GenerationStats(timeToFirstToken: 0, generationSpeed: 0))
        }
    }
    
    // MARK: - 2nd Opinion Generation
    
    /// Generate a 2nd opinion review using the secondary model slot.
    /// The reviewer sees: user question + RAG page content + primary model answer.
    /// It forms its own answer, then compares with the primary and reports on correctness.
    public func generateSecondOpinion(
        originalQuestion: String,
        pageContent: String,
        primaryAnswer: String,
        onChunk: @escaping (String) -> Void
    ) async -> (String, GenerationStats) {
        guard secondarySlot.isReady else {
            return ("Error: Secondary model is not loaded.", GenerationStats(timeToFirstToken: 0, generationSpeed: 0))
        }
        
        let reviewPrompt = """
        You are an independent reviewer. Your task is to verify the correctness of another AI model's answer.
        
        Follow these steps:
        1. Read the user's question and the source document content below.
        2. Form your OWN answer to the question based solely on the source documents.
        3. Compare your answer with the "Primary Model Answer" provided below.
        4. Report your findings:
           - State whether the primary model's answer is CORRECT, PARTIALLY CORRECT, or INCORRECT.
           - Highlight any factual errors, missing information, or unsupported claims.
           - If the primary answer is correct, confirm it and note any additional details you found.

        === USER QUESTION ===
        \(originalQuestion)

        === SOURCE DOCUMENT CONTENT ===
        \(pageContent)

        === PRIMARY MODEL ANSWER ===
        \(primaryAnswer)

        === YOUR REVIEW ===
        Provide your independent verification below. Start with your own brief answer, then compare with the primary model's response.
        """
        
        let systemPrompt = "You are a rigorous fact-checking assistant that verifies answers against source documents. Be concise but thorough."
        
        let (review, stats) = await generate(
            prompt: reviewPrompt,
            systemPrompt: systemPrompt,
            temperature: 0.2,
            onChunk: onChunk,
            slot: secondarySlot
        )
        
        return (review, stats)
    }
    
    // MARK: - PDF Extraction
    
    private func extractPDFText(url: URL) -> [(page: Int, text: String)] {
        guard let document = PDFDocument(url: url) else { return [] }
        var pages: [(page: Int, text: String)] = []
        for i in 0..<document.pageCount {
            if let page = document.page(at: i), let text = page.string {
                pages.append((page: i + 1, text: text))
            }
        }
        return pages
    }
    
    // MARK: - Document Management
    
    public func indexDocument(filePath: String, progressHandler: @escaping (String) -> Void) async -> String {
        let url = URL(fileURLWithPath: filePath)
        let docId = UUID().uuidString
        let pages = extractPDFText(url: url)
        
        progressHandler("Building document tree using MLX engine...")
        
        var structure: [[String: Any]] = []
        var pageTexts: [String: String] = [:]
        var links: [String: [Int]] = [:]
        
        for page in pages {
            pageTexts[String(page.page)] = page.text
            progressHandler("Analyzing page \(page.page) of \(pages.count)... (Semantic Graph)")
            
            let prompt = """
            Analyze the following page from a \(pages.count)-page document and provide:
            1. A 1-sentence summary (under 15 words) for a Table of Contents.
            2. A list of other page numbers (1-\(pages.count)) that are semantically related (referenced, contextually linked, or containing prerequisite info).
            
            Return ONLY a raw JSON object: {"summary": "...", "links": [1, 2, 3]}. No markdown code blocks, no explanation.
            
            Page Content:
            \(page.text.prefix(2500))
            """
            let systemP = "You are an expert document indexer."
            
            let resultData = await generate(prompt: prompt, systemPrompt: systemP, temperature: 0.1)
            let response = resultData.0.trimmingCharacters(in: .whitespacesAndNewlines)
            
            var summary = "No valid content"
            var pageLinks: [Int] = []
            
            // Basic JSON parsing to handle raw output
            if let data = response.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                summary = json["summary"] as? String ?? summary
                pageLinks = (json["links"] as? [Int] ?? []).filter { $0 > 0 && $0 <= pages.count && $0 != page.page }
            } else {
                // Fallback for non-JSON or partial responses
                summary = response.prefix(150).replacingOccurrences(of: "\n", with: " ")
            }
            
            let cleanedSummary = summary.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            structure.append(["page": page.page, "preview": cleanedSummary.isEmpty ? "No valid content" : cleanedSummary])
            if !pageLinks.isEmpty {
                links[String(page.page)] = pageLinks
            }
        }
        
        let structureJson: String
        if let data = try? JSONSerialization.data(withJSONObject: structure),
           let json = String(data: data, encoding: .utf8) {
            structureJson = json
        } else {
            structureJson = "[]"
        }
        
        progressHandler("Finalizing structure mapping...")
        let doc = DocumentInfo(
            id: docId, name: url.lastPathComponent, path: filePath,
            pageCount: pages.count, structure: structureJson, pageTexts: pageTexts,
            links: links
        )
        
        Task { @MainActor in
            documents.append(doc)
            saveDocument(doc)
        }
        
        return docId
    }
    
    public func deleteDocument(_ docId: String) {
        documents.removeAll { $0.id == docId }
        let file = workspaceDir.appendingPathComponent("\(docId).json")
        try? FileManager.default.removeItem(at: file)
    }
    
    // MARK: - RAG Query
    
    /// Result of a query, optionally including a 2nd opinion review
    public struct QueryResult {
        public var primaryAnswer: String
        public var primaryStats: GenerationStats?
        public var reviewAnswer: String?
        public var reviewStats: GenerationStats?
    }
    
    public func query(queryText: String, selectedDocIDs: Set<String>, secondOpinion: Bool = false, onChunk: @escaping (String) -> Void, onReviewChunk: ((String) -> Void)? = nil) async -> QueryResult {
        let activeDocs = documents.filter { selectedDocIDs.contains($0.id) }
        guard !activeDocs.isEmpty else {
            return QueryResult(primaryAnswer: "No documents selected. Please tick at least one document to query on.", primaryStats: nil)
        }
        
        cancelGeneration = false
        isGenerating = true
        activeRAGNodes.removeAll()
        
        defer { 
            isGenerating = false
            activeRAGNodes.removeAll()
        }
        
        // Step 1: Ask LLM for relevant pages sequentially
        var pageContent = ""
        
        for doc in activeDocs {
            if cancelGeneration { break }
            
            let prompt1 = """
            I will provide you with the structure of a document (page numbers and text previews).
            Your task is to tell me which pages contain the information necessary to answer the user's question.
            
            Document Structure:
            \(doc.structure)
            
            User Question: \(queryText)
            
            Reply ONLY with a raw JSON array of page number integers. Example: [1, 2, 5]. No markdown, no explanation.
            """
            let sys1 = "You are an expert document assistant."
            
            // Don't stream routing step to UI - pass nil for onChunk so only the final answer is streamed
            let (pagesResponse, _) = await generate(prompt: prompt1, systemPrompt: sys1, temperature: 0.0, onChunk: nil)
            let directPageNumbers = parsePageNumbers(from: pagesResponse).prefix(3) // Top 3 direct hits
            
            var expandedPages = Set(directPageNumbers)
            
            // Graph Walk: Depth 1 Expansion
            if let docLinks = doc.links {
                for page in directPageNumbers {
                    if let neighbors = docLinks[String(page)] {
                        // Add up to 2 semantic neighbors per hit to avoid bloat
                        for neighbor in neighbors.prefix(2) {
                            expandedPages.insert(neighbor)
                        }
                    }
                }
            }
            
            // Final cap to 6 pages total to protect memory bounds
            let finalPageNumbers = Array(expandedPages).sorted().prefix(6)
            
            // Highlight the active nodes for the graph UI (direct + expanded)
            activeRAGNodes[doc.id] = Set(finalPageNumbers)
            
            var docContent = ""
            for num in finalPageNumbers {
                if let text = doc.pageTexts[String(num)] {
                    docContent += "\n--- Page \(num) ---\n\(text)\n"
                }
            }
            if !docContent.isEmpty {
                pageContent += "\n==== Document: \(doc.name) ====\n\(docContent)"
            }
        }
        
        guard !pageContent.isEmpty else {
            return QueryResult(primaryAnswer: "No content found for the selected pages.", primaryStats: nil)
        }
        
        // Step 2: Primary model generates answer
        let prompt2 = """
        Answer the user's question strictly based on the provided page content.
        At the end of your answer, you MUST list the exact page number(s) where you found the information.
        
        Page Content:
        \(pageContent)
        
        User Question: \(queryText)
        
        Provide a comprehensive answer and include the page references.
        """
        let sys2 = "You are an expert document assistant."
        
        let (primaryAnswer, primaryStats) = await generate(prompt: prompt2, systemPrompt: sys2, temperature: 0.3, onChunk: onChunk)
        
        // Step 3: If 2nd Opinion enabled, run reviewer
        if secondOpinion && !cancelGeneration {
            let (reviewAnswer, reviewStats) = await generateSecondOpinion(
                originalQuestion: queryText,
                pageContent: pageContent,
                primaryAnswer: primaryAnswer,
                onChunk: onReviewChunk ?? { _ in }
            )
            
            return QueryResult(
                primaryAnswer: primaryAnswer,
                primaryStats: primaryStats,
                reviewAnswer: reviewAnswer,
                reviewStats: reviewStats
            )
        }
        
        return QueryResult(primaryAnswer: primaryAnswer, primaryStats: primaryStats)
    }
    
    private func parsePageNumbers(from text: String) -> [Int] {
        var cleaned = text
            .replacingOccurrences(of: "<|im_end|>", with: "")
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        if let s = cleaned.firstIndex(of: "["), let e = cleaned.lastIndex(of: "]") {
            cleaned = String(cleaned[s...e])
        }
        
        guard let data = cleaned.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            return []
        }
        
        var result: [Int] = []
        for item in array {
            if let n = item as? Int {
                result.append(n)
            } else if let s = item as? String {
                if s.contains("-") {
                    let parts = s.split(separator: "-")
                    if parts.count == 2,
                       let a = Int(parts[0].trimmingCharacters(in: .whitespaces)),
                       let b = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
                        result.append(contentsOf: a...b)
                    }
                } else if let n = Int(s.trimmingCharacters(in: .whitespaces)) {
                    result.append(n)
                }
            }
        }
        return Array(Set(result)).sorted()
    }
    
    // MARK: - Persistence
    
    private func saveDocument(_ doc: DocumentInfo) {
        let file = workspaceDir.appendingPathComponent("\(doc.id).json")
        if let data = try? JSONEncoder().encode(doc) {
            try? data.write(to: file)
        }
    }
    
    private func loadSavedDocuments() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: workspaceDir, includingPropertiesForKeys: nil
        ) else { return }
        for file in files where file.pathExtension == "json" {
            if let data = try? Data(contentsOf: file),
               let doc = try? JSONDecoder().decode(DocumentInfo.self, from: data) {
                documents.append(doc)
            }
        }
    }
}
