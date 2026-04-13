import SwiftUI
import Foundation
import AppKit
import Combine
import CoreText
import CoreGraphics
import Engine

// MARK: - Design System: 8pt Grid Spacing Constants (Apple HIG compliant)
enum Spacing {
    static let xxs: CGFloat = 4   // 4pt - tight spacing (buttons, inputs)
    static let xs: CGFloat = 8    // 8pt - compact elements  
    static let sm: CGFloat = 12   // 12pt - between xs and md
    static let md: CGFloat = 16   // 16pt - standard content padding
    static let lg: CGFloat = 20   // 20pt - section spacing
    static let xl: CGFloat = 24   // 24pt - large gaps
    static let xxl: CGFloat = 32  // 32pt - major sections
    static let xxxl: CGFloat = 40 // 40pt - screen margins
}

// MARK: - Corner Radius Constants (Apple HIG compliant)
enum CornerRadius {
    static let small: CGFloat = 6    // Buttons, inputs
    static let medium: CGFloat = 8   // Cards, list items
    static let large: CGFloat = 12   // Popovers, sheets
    static let bubble: CGFloat = 18  // Message bubbles (macOS standard)
}

// MARK: - Semantic Typography (Apple HIG compliant - use these instead of .system(size:))
enum Typography {
    // Large titles - for window/screen headers
    static let largeTitle = Font.largeTitle.weight(.bold)       // Use for main titles
    static let title = Font.title.weight(.bold)               // Use for section headers
    static let title2 = Font.title2.weight(.semibold)    // Use for subsection headers
    static let title3 = Font.title3.weight(.semibold)    // Use for card titles
    
    // Headlines - for list items and emphasis
    static let headline = Font.headline.weight(.semibold)    // Use for list item titles
    static let subheadline = Font.subheadline.weight(.medium)  // Use for metadata
    
    // Body - for content
    static let body = Font.body                         // Use for main content
    static let bodyBold = Font.body.weight(.semibold)    // Use for emphasis
    static let callout = Font.callout                  // Use for secondary content
    static let calloutBold = Font.callout.weight(.medium)  // Use for small emphasis
    
    // Caption - for small secondary info
    static let caption = Font.caption.weight(.medium)   // Use for timestamps, labels
    static let caption2 = Font.caption2.weight(.medium)  // Use for very small text
    static let footnote = Font.footnote                 // Use for footnotes
    
    // Monospace - for code/logs only
    static let monospace = Font.system(size: 11, design: .monospaced)
    static let monospaceLarge = Font.system(size: 13, design: .monospaced)
}

// MARK: - Accessibility Identifiers
enum A11yID {
    static let headerTitle = "PageIndex MLX Header"
    static let headerSubtitle = "Subtitle with app description"
    static let engineStatus = "Engine Status Indicator"
    static let modelPicker = "Model Selection Picker"
    static let sidebarDocuments = "Documents list in sidebar"
    static let chatArea = "Chat message area"
    static let chatInput = "Text input for questions"
    static let logConsole = "System log console"
    static let sendButton = "Send message button"
    static let uploadButton = "Upload and index document button"
}

// MARK: - Data Models

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let sender: Sender
    var text: String
    let timestamp = Date()
    var stats: GenerationStats? = nil
    var modelName: String? = nil
    
    enum Sender: Equatable {
        case user
        case bot
        case reviewer  // 2nd Opinion
    }
}

struct LogEntry: Identifiable {
    let id = UUID()
    let text: String
    let level: LogLevel
    let timestamp = Date()
    
    enum LogLevel {
        case info, warning, error, debug
        
        var color: Color {
            switch self {
            case .info: return Color(red: 0.345, green: 0.651, blue: 1.0)
            case .warning: return Color(red: 0.824, green: 0.600, blue: 0.133)
            case .error: return Color(red: 0.973, green: 0.318, blue: 0.286)
            case .debug: return Color(red: 0.545, green: 0.580, blue: 0.620)
            }
        }
    }
}

// MARK: - Design System (Dark theme - maintains branding while supporting system colors)

// Custom dark theme colors (these maintain the app's dark neural aesthetic)
// Note: For full light/dark mode support, use semantic colors like Color(uiColor: .windowBackgroundColor)
extension Color {
    static let bgPrimary = Color(red: 0.051, green: 0.067, blue: 0.090)
    static let bgSidebar = Color(red: 0.086, green: 0.106, blue: 0.133)
    static let bgInput = Color(red: 0.086, green: 0.106, blue: 0.133)
    static let textPrimary = Color(red: 0.902, green: 0.929, blue: 0.953)
    static let textSecondary = Color(red: 0.545, green: 0.580, blue: 0.620)
    static let accentBlue = Color(red: 0.184, green: 0.506, blue: 0.969)
    static let accentBlueHover = Color(red: 0.220, green: 0.545, blue: 0.992)
    static let dangerRed = Color(red: 0.855, green: 0.212, blue: 0.200)
    static let borderColor = Color(red: 0.188, green: 0.212, blue: 0.239)
    static let bubbleUser = Color(red: 0.137, green: 0.525, blue: 0.212)
    static let bubbleBot = Color(red: 0.129, green: 0.149, blue: 0.176)
    static let bubbleReviewer = Color(red: 0.180, green: 0.140, blue: 0.060)
    static let accentAmber = Color(red: 0.918, green: 0.694, blue: 0.149)
    static let logBg = Color(red: 0.004, green: 0.016, blue: 0.035)
}

// MARK: - Main Content View

struct ContentView: View {
    @EnvironmentObject var engine: NativeMLXEngine
    @Environment(\.openWindow) private var openWindow
    @State private var messages: [ChatMessage] = []
    @State private var inputText = ""
    @State private var isLoading = false
    @State private var loadingText = "Processing..."
    @State private var streamingText = ""
    @State private var streamingUpdateCounter = 0
    @State private var secondaryStreamingText = ""
    @State private var secondaryStreamingCounter = 0
    @State private var secondOpinionEnabled = false
    @State private var logEntries: [LogEntry] = []
    @State private var showModelLoader = false
    @State private var modelRepoInput = ""
    @State private var showLogConsole = true
    @State private var downloadedModels: [String] = []
    @State private var consoleHeight: CGFloat = 140
    
    var body: some View {
        VStack(spacing: 0) {
            headerBar
            
            HSplitView {
                sidebarView
                    .frame(minWidth: 220, idealWidth: 260, maxWidth: 300)
                
                ZStack {
                    chatArea
                    if isLoading { loadingOverlay }
                }
            }
            
            if showLogConsole {
                logConsoleView
                    .frame(height: consoleHeight)
            }
        }
        .background(Color.bgPrimary)
        .frame(minWidth: 900, minHeight: 650)
        .onAppear {
            appendLog("PageIndex Native launching...", level: .info)
            appendLog("100% Native Swift — No Python backend required", level: .info)
            downloadedModels = engine.getLocalModels()
        }
    }
    
    // MARK: - Header Bar
    
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("PageIndex MLX")
                    .font(Typography.title)
                    .foregroundColor(.textPrimary)
                Text("100% Native · Apple Silicon RAG")
                    .font(Typography.subheadline)
                    .foregroundColor(.textSecondary)
            }
            
            Spacer()
            
            // Export to PDF button
            if !messages.isEmpty {
                Button(action: { exportChatToPDF() }) {
                    HStack(spacing: Spacing.xxs) {
                        Image(systemName: "doc.richtext")
                            .font(.system(size: 12))
                        Text("Export PDF")
                            .font(Typography.caption)
                    }
                    .foregroundColor(.textSecondary)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xxs)
                    .background(Color.bgPrimary.opacity(0.6))
                    .cornerRadius(CornerRadius.small)
                    .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Export chat history to PDF")
            }
            
            // Primary slot status
            slotStatusPill(engine.primarySlot, label: "1°")
            
            // Secondary slot status  
            slotStatusPill(engine.secondarySlot, label: "2°")
            
            Divider().frame(height: 24).padding(.horizontal, Spacing.xs)
            
            modelManagerBar
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(Color.bgSidebar)
        .overlay(Rectangle().frame(height: 1).foregroundColor(.borderColor), alignment: .bottom)
    }
    
    // MARK: - Slot Status Pill
    
    private func slotStatusPill(_ slot: ModelSlot, label: String) -> some View {
        let isOnline = slot.engineMode == .externalAPI ? !slot.externalModelName.isEmpty : slot.isModelLoaded
        let statusText = slot.engineMode == .externalAPI
            ? (slot.externalModelName.isEmpty ? "No API" : slot.externalModelName)
            : (slot.isModelLoaded ? slot.activeModelName : (slot.loadingProgress.isEmpty ? "Empty" : slot.loadingProgress))
        let accentColor: Color = label == "1°" ? .accentBlue : .accentAmber
        
        return HStack(spacing: Spacing.xxs) {
            Text(label)
                .font(Typography.caption2)
                .foregroundColor(accentColor)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(accentColor.opacity(0.15))
                .cornerRadius(3)
            Circle()
                .fill(isOnline ? Color.green : Color.orange)
                .frame(width: 6, height: 6)
                .shadow(color: isOnline ? Color.green.opacity(0.6) : Color.orange.opacity(0.6), radius: 3)
            Text(statusText)
                .font(Typography.caption2)
                .foregroundColor(.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, 3)
        .background(Color.bgPrimary.opacity(0.6))
        .cornerRadius(CornerRadius.small)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
        .accessibilityLabel("\(label) model status: \(statusText)")
    }
    
    // MARK: - Model Manager Bar
    
    private var modelManagerBar: some View {
        Button(action: { showModelLoader.toggle() }) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "gearshape")
                    .font(.system(size: 14))
                    .foregroundColor(.textSecondary)
                Text("Models")
                    .font(Typography.subheadline)
                    .foregroundColor(.textPrimary)
            }
            .lineLimit(1)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
        }
        .buttonStyle(.plain)
        .background(Color.bgPrimary.opacity(0.5))
        .cornerRadius(CornerRadius.medium)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.medium).stroke(Color.borderColor, lineWidth: 1))
        .help("Open model settings")
        .popover(isPresented: $showModelLoader, arrowEdge: .bottom) {
            loadModelPopover
        }
    }
    
    // MARK: - Model Settings Popover (Dual Slot)
    
    private var loadModelPopover: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Model Settings")
                    .font(Typography.title3)
                    .foregroundColor(.textPrimary)
                Spacer()
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.sm)
            
            ScrollView {
                VStack(spacing: Spacing.md) {
                    slotConfigCard(slot: engine.primarySlot, title: "Primary Model (1°)", accentColor: .accentBlue)
                    slotConfigCard(slot: engine.secondarySlot, title: "2nd Opinion Model (2°)", accentColor: .accentAmber)
                    cachedModelsSection
                }
                .padding(.horizontal, Spacing.md)
            }
            
            HStack {
                Spacer()
                Button(action: { showModelLoader = false }) {
                    Text("Done")
                        .font(Typography.subheadline)
                        .foregroundColor(.accentBlue)
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.xs)
                        .background(Color.bgPrimary)
                        .cornerRadius(CornerRadius.small)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
        }
        .frame(width: 460, height: 600)
        .background(Color.bgSidebar)
        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.large))
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.large).stroke(Color.borderColor, lineWidth: 1))
        .onAppear { refreshLocalModels() }
    }
    
    private func slotConfigCard(slot: ModelSlot, title: String, accentColor: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Image(systemName: slot.engineMode == .local ? "cpu" : "cloud")
                    .font(.system(size: 16))
                    .foregroundColor(accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Typography.calloutBold)
                        .foregroundColor(.textPrimary)
                    Text(slot.displayName)
                        .font(Typography.caption)
                        .foregroundColor(slot.isReady ? .green : .textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                if slot.isModelLoaded && slot.engineMode == .local {
                    Button("Unload") { slot.unload() }
                        .font(Typography.caption2)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            
            // Mode toggle
            HStack(spacing: 0) {
                Button(action: { slot.engineMode = .local }) {
                    HStack(spacing: Spacing.xxs) {
                        Image(systemName: "cpu").font(.system(size: 10))
                        Text("Local").font(Typography.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.xxs)
                    .background(slot.engineMode == .local ? accentColor.opacity(0.15) : Color.clear)
                    .foregroundColor(slot.engineMode == .local ? accentColor : .textSecondary)
                }
                .buttonStyle(.plain)
                Divider().frame(height: 18)
                Button(action: { slot.engineMode = .externalAPI }) {
                    HStack(spacing: Spacing.xxs) {
                        Image(systemName: "cloud").font(.system(size: 10))
                        Text("API").font(Typography.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.xxs)
                    .background(slot.engineMode == .externalAPI ? accentColor.opacity(0.15) : Color.clear)
                    .foregroundColor(slot.engineMode == .externalAPI ? accentColor : .textSecondary)
                }
                .buttonStyle(.plain)
            }
            .background(Color.bgPrimary)
            .cornerRadius(CornerRadius.small)
            .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
            
            if slot.engineMode == .externalAPI {
                slotAPIConfig(slot: slot)
            }
            
            if !slot.loadingProgress.isEmpty && slot.engineMode == .local {
                VStack(alignment: .leading, spacing: 2) {
                    let progressValue = extractProgress(from: slot.loadingProgress)
                    ProgressView(value: Double(progressValue) / 100.0)
                        .tint(accentColor)
                        .scaleEffect(y: 0.6)
                    Text(slot.loadingProgress)
                        .font(Typography.caption2)
                        .foregroundColor(.textSecondary)
                }
                .transition(.opacity)
            }
        }
        .padding(Spacing.sm)
        .background(Color.bgPrimary)
        .cornerRadius(CornerRadius.medium)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.medium).stroke(accentColor.opacity(0.3), lineWidth: 1))
    }
    
    private func slotAPIConfig(slot: ModelSlot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack {
                Text("Provider").font(Typography.caption2).foregroundColor(.textSecondary)
                Spacer()
                Picker("", selection: Binding(get: { slot.apiType }, set: { slot.apiType = $0 })) {
                    Text("OpenAI").tag(APIType.openAICompatible)
                    Text("Anthropic").tag(APIType.anthropic)
                }
                .pickerStyle(.segmented).frame(width: 130)
            }
            TextField("Base URL", text: Binding(get: { slot.apiBaseURL }, set: { slot.apiBaseURL = $0 }))
                .textFieldStyle(.plain).font(Typography.caption).padding(Spacing.xxs)
                .background(Color.bgPrimary).cornerRadius(CornerRadius.small)
                .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
            HStack {
                TextField("Model name", text: Binding(get: { slot.externalModelName }, set: { slot.externalModelName = $0 }))
                    .textFieldStyle(.plain).font(Typography.caption).padding(Spacing.xxs)
                    .background(Color.bgPrimary).cornerRadius(CornerRadius.small)
                    .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
                if slot.apiType == .openAICompatible {
                    Button(action: { Task { await engine.fetchExternalModels(for: slot) } }) {
                        if slot.fetchingExternalModels {
                            ProgressView().controlSize(.mini).scaleEffect(0.5)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9)).foregroundColor(.accentBlue)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            if !slot.availableExternalModels.isEmpty {
                Picker("", selection: Binding(get: { slot.externalModelName }, set: { slot.externalModelName = $0 })) {
                    ForEach(slot.availableExternalModels, id: \.self) { model in Text(model).tag(model) }
                }
                .labelsHidden().frame(maxWidth: .infinity)
            }
            SecureField("API Key", text: Binding(get: { slot.apiKey }, set: { slot.apiKey = $0 }))
                .textFieldStyle(.plain).font(Typography.caption).padding(Spacing.xxs)
                .background(Color.bgPrimary).cornerRadius(CornerRadius.small)
                .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
            if let err = slot.externalModelFetchError {
                Text(err).font(Typography.caption2).foregroundColor(.dangerRed)
            }
        }
    }
    
    private var cachedModelsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                TextField("HuggingFace Repo (e.g. mlx-community/...)", text: $modelRepoInput)
                    .textFieldStyle(.plain).font(Typography.caption).padding(Spacing.xxs)
                    .background(Color.bgPrimary).cornerRadius(CornerRadius.small)
                    .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor, lineWidth: 1))
                Button(action: { Task { await loadNewModel(modelRepoInput, into: engine.primarySlot) } }) {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 16)).foregroundColor(.accentBlue)
                }
                .buttonStyle(.plain).disabled(modelRepoInput.isEmpty).help("Download & load as primary")
            }
            HStack {
                Text("Cached Models (\(downloadedModels.count))").font(Typography.caption).foregroundColor(.textSecondary)
                Spacer()
                Button(action: refreshLocalModels) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10)).foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)
            }
            if downloadedModels.isEmpty {
                Text("No cached models. Download one above.")
                    .font(Typography.caption).foregroundColor(.textSecondary).padding(.vertical, Spacing.xs)
            } else {
                ForEach(downloadedModels, id: \.self) { repo in localModelRow(repo) }
            }
        }
        .padding(Spacing.sm)
        .background(Color.bgPrimary)
        .cornerRadius(CornerRadius.medium)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.medium).stroke(Color.borderColor, lineWidth: 1))
    }
    
    private func extractProgress(from text: String) -> Int {
        let digits = text.filter { $0.isNumber }
        if let num = Int(digits.prefix(3)) { return min(100, max(0, num)) }
        return 0
    }
    
    private func localModelRow(_ repo: String) -> some View {
        let modelShort = repo.split(separator: "/").last.map(String.init) ?? repo
        let isPrimary = engine.primarySlot.activeModelName.contains(modelShort) && engine.primarySlot.isModelLoaded
        let isSecondary = engine.secondarySlot.activeModelName.contains(modelShort) && engine.secondarySlot.isModelLoaded
        
        return HStack(spacing: Spacing.xxs) {
            VStack(alignment: .leading, spacing: 2) {
                Text(repo).font(Typography.caption2)
                    .foregroundColor(isPrimary || isSecondary ? .green : .textPrimary)
                    .lineLimit(1).truncationMode(.middle)
                HStack(spacing: 4) {
                    if isPrimary {
                        Text("1°").font(.system(size: 8, weight: .bold)).foregroundColor(.accentBlue)
                            .padding(.horizontal, 3).padding(.vertical, 1)
                            .background(Color.accentBlue.opacity(0.15)).cornerRadius(2)
                    }
                    if isSecondary {
                        Text("2°").font(.system(size: 8, weight: .bold)).foregroundColor(.accentAmber)
                            .padding(.horizontal, 3).padding(.vertical, 1)
                            .background(Color.accentAmber.opacity(0.15)).cornerRadius(2)
                    }
                }
            }
            Spacer()
            if isPrimary {
                Button("Unload 1°") { engine.primarySlot.unload() }
                    .font(.system(size: 9)).buttonStyle(.bordered).controlSize(.mini)
            } else {
                Button("1°") { Task { await loadNewModel(repo, into: engine.primarySlot) } }
                    .font(.system(size: 9)).buttonStyle(.bordered).controlSize(.mini).help("Load as Primary")
            }
            if isSecondary {
                Button("Unload 2°") { engine.secondarySlot.unload() }
                    .font(.system(size: 9)).buttonStyle(.bordered).controlSize(.mini)
            } else {
                Button("2°") { Task { await loadNewModel(repo, into: engine.secondarySlot) } }
                    .font(.system(size: 9)).buttonStyle(.bordered).controlSize(.mini).help("Load as 2nd Opinion")
            }
            Button(action: { Task { await deleteModelCache(repo) } }) {
                Image(systemName: "trash").font(.system(size: 9)).foregroundColor(.dangerRed)
            }
            .buttonStyle(.plain).accessibilityLabel("Delete model cache")
        }
        .padding(.horizontal, Spacing.xs).padding(.vertical, 3)
        .background(Color.bgSidebar).cornerRadius(CornerRadius.small)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.small).stroke(Color.borderColor.opacity(0.5), lineWidth: 1))
    }
    
    private func refreshLocalModels() {
        downloadedModels = engine.getLocalModels()
    }
    
    // MARK: - Sidebar
    
    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("DOCUMENTS")
                    .font(Typography.caption)
                    .tracking(0.8)
                    .foregroundColor(.textSecondary)
                Spacer()
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.sm)
            
            Button(action: uploadDocument) {
                HStack {
                    Image(systemName: "doc.badge.plus")
                    Text("Upload & Index")
                        .font(Typography.bodyBold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.xs)
            }
            .buttonStyle(.borderedProminent)
            .tint(.accentBlue)
            .accessibilityLabel(A11yID.uploadButton)
            .accessibilityHint("Opens file picker to select PDF documents")
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.xs)
            
            Button(action: { openWindow(id: "knowledge_graph") }) {
                HStack {
                    Image(systemName: "network")
                    Text("View Node Graph")
                        .font(Typography.subheadline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.xxs)
            }
            .buttonStyle(.bordered)
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.sm)
            
            Divider().background(Color.borderColor)
            
            ScrollView {
                LazyVStack(spacing: Spacing.xs) {
                    if engine.documents.isEmpty {
                        VStack(spacing: Spacing.xs) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(size: 28))
                                .foregroundColor(.textSecondary.opacity(0.5))
                            Text("No documents indexed")
                                .font(Typography.callout)
                                .foregroundColor(.textSecondary)
                            Text("Upload a PDF to begin")
                                .font(Typography.caption)
                                .foregroundColor(.textSecondary.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.xl)
                    } else {
                        ForEach(engine.documents) { doc in
                            documentRow(doc)
                        }
                    }
                }
                .padding(Spacing.sm)
            }
            .accessibilityLabel(A11yID.sidebarDocuments)
            
            Spacer()
            
            Divider().background(Color.borderColor)
            Button(action: { showLogConsole.toggle() }) {
                HStack {
                    Image(systemName: showLogConsole ? "terminal.fill" : "terminal")
                        .font(.system(size: 11))
                    Text(showLogConsole ? "Hide Logs" : "Show Logs")
                        .font(Typography.caption)
                    Spacer()
                }
                .foregroundColor(.textSecondary)
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
            }
            .buttonStyle(.plain)
        }
        .background(Color.bgSidebar)
        .overlay(Rectangle().frame(width: 1).foregroundColor(.borderColor), alignment: .trailing)
    }
    
    private func documentRow(_ doc: NativeMLXEngine.DocumentInfo) -> some View {
        let isSelected = engine.selectedDocIDs.contains(doc.id)
        return HStack {
            Button(action: {
                if isSelected { engine.selectedDocIDs.remove(doc.id) }
                else { engine.selectedDocIDs.insert(doc.id) }
            }) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundColor(isSelected ? .accentBlue : .textSecondary)
                    .font(.system(size: 14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "Deselect" : "Select")
            
            Image(systemName: "doc.text.fill")
                .font(.system(size: 12))
                .foregroundColor(.accentBlue)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(doc.name)
                    .font(Typography.callout)
                    .foregroundColor(.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(doc.pageCount) pages")
                    .font(Typography.caption2)
                    .foregroundColor(.textSecondary)
            }
            
            Spacer()
            
            Button(action: { engine.deleteDocument(doc.id) }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.dangerRed.opacity(0.7))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete document")
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .background(Color.bgPrimary)
        .cornerRadius(CornerRadius.medium)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.medium).stroke(Color.borderColor, lineWidth: 1))
    }
    
    // MARK: - Chat Area
    
    private var chatArea: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: Spacing.sm) {
                        if messages.isEmpty { emptyStateView }
                        ForEach(messages) { message in
                            messageBubble(message).id(message.id)
                        }
                        // Primary streaming bubble
                        if engine.isGenerating {
                            if !streamingText.isEmpty {
                                messageBubble(ChatMessage(sender: .bot, text: streamingText, modelName: engine.primarySlot.displayName))
                                    .id("streaming-\(streamingUpdateCounter)")
                            } else if secondaryStreamingText.isEmpty {
                                let statusMessage = engine.primarySlot.loadingProgress.isEmpty ? "Processing..." : engine.primarySlot.loadingProgress
                                messageBubble(ChatMessage(sender: .bot, text: statusMessage))
                                    .id("streaming-status")
                            }
                        }
                        // Secondary (reviewer) streaming bubble
                        if engine.isGenerating && !secondaryStreamingText.isEmpty {
                            messageBubble(ChatMessage(sender: .reviewer, text: secondaryStreamingText, modelName: engine.secondarySlot.displayName))
                                .id("review-streaming-\(secondaryStreamingCounter)")
                        }
                    }
                    .padding(Spacing.md)
                }
                .onChange(of: messages) { _, _ in
                    if let last = messages.last {
                        withAnimation(.easeOut(duration: 0.1)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: streamingUpdateCounter) { _, newVal in
                    withAnimation(.easeOut(duration: 0.1)) {
                        proxy.scrollTo("streaming-\(newVal)", anchor: .bottom)
                    }
                }
                .onChange(of: secondaryStreamingCounter) { _, newVal in
                    withAnimation(.easeOut(duration: 0.1)) {
                        proxy.scrollTo("review-streaming-\(newVal)", anchor: .bottom)
                    }
                }
            }
            chatInputArea
        }
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.102, green: 0.125, blue: 0.188),
                    Color.bgPrimary
                ]),
                startPoint: .topTrailing, endPoint: .bottomLeading
            )
        )
        .accessibilityLabel(A11yID.chatArea)
    }
    
    private var emptyStateView: some View {
        VStack(spacing: Spacing.md) {
            Spacer().frame(height: Spacing.xxl)
            
            Image(systemName: "brain.head.profile")
                .font(.system(size: 48))
                .foregroundStyle(
                    LinearGradient(colors: [.accentBlue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            
            Text("PageIndex MLX")
                .font(Typography.largeTitle)
                .foregroundColor(.textPrimary)
            
            Text("Upload a document and ask questions.\nAll processing runs locally on your Apple Silicon.")
                .font(Typography.body)
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            
            HStack(spacing: Spacing.md) {
                featureCard(icon: "cpu", title: "On-Device LLM", subtitle: "MLX Native Swift")
                featureCard(icon: "doc.text.magnifyingglass", title: "Vectorless RAG", subtitle: "Reasoning Tree")
                featureCard(icon: "lock.shield", title: "100% Private", subtitle: "Zero Dependencies")
            }
            .padding(.top, Spacing.sm)
        }
    }
    
    private func featureCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(.accentBlue)
            Text(title)
                .font(Typography.caption)
                .foregroundColor(.textPrimary)
            Text(subtitle)
                .font(Typography.caption2)
                .foregroundColor(.textSecondary)
        }
        .frame(width: 120, height: 80)
        .background(Color.bubbleBot)
        .cornerRadius(CornerRadius.medium)
        .overlay(RoundedRectangle(cornerRadius: CornerRadius.medium).stroke(Color.borderColor, lineWidth: 1))
    }
    
    private func messageBubble(_ message: ChatMessage) -> some View {
        let isReviewer = message.sender == .reviewer
        
        return HStack {
            if message.sender == .user { Spacer(minLength: 60) }
            
            VStack(alignment: message.sender == .user ? .trailing : .leading, spacing: 4) {
                if message.sender == .bot || message.sender == .reviewer {
                    HStack {
                        // Reviewer badge
                        if isReviewer {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.shield")
                                    .font(.system(size: 10))
                                    .foregroundColor(.accentAmber)
                                Text("2nd Opinion")
                                    .font(Typography.caption2)
                                    .foregroundColor(.accentAmber)
                                if let name = message.modelName {
                                    Text("· \(name)")
                                        .font(Typography.caption2)
                                        .foregroundColor(.textSecondary)
                                }
                            }
                        } else if let name = message.modelName {
                            Text(name)
                                .font(Typography.caption2)
                                .foregroundColor(.textSecondary)
                        }
                        Spacer()
                        Button(action: {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(message.text, forType: .string)
                        }) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundColor(.textSecondary)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 2)
                        .help("Copy to clipboard")
                        .accessibilityLabel("Copy message to clipboard")
                    }
                }
                
                Text(message.text)
                    .font(Typography.body)
                    .foregroundColor(.white)
                    .textSelection(.enabled)
                    .lineSpacing(3)
                
                HStack(alignment: .center) {
                    Text(message.timestamp, style: .time)
                        .font(Typography.caption2)
                        .foregroundColor(.white.opacity(0.4))
                    
                    if let stats = message.stats {
                        Spacer()
                        Text(String(format: "TTFT: %.2fs | Speed: %.1f t/s", stats.timeToFirstToken, stats.generationSpeed))
                            .font(Typography.monospace)
                            .foregroundColor(isReviewer ? .accentAmber.opacity(0.8) : .accentBlue.opacity(0.8))
                    }
                }
            }
            .padding(.horizontal, Spacing.sm + 2)
            .padding(.vertical, Spacing.sm)
            .background(
                message.sender == .user
                    ? AnyShapeStyle(LinearGradient(
                        colors: [Color.bubbleUser, Color.bubbleUser.opacity(0.85)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                      ))
                    : message.sender == .reviewer
                        ? AnyShapeStyle(LinearGradient(
                            colors: [Color.bubbleReviewer, Color.bubbleReviewer.opacity(0.85)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                          ))
                        : AnyShapeStyle(Color.bubbleBot)
            )
            .cornerRadius(CornerRadius.bubble)
            .overlay(
                RoundedRectangle(cornerRadius: CornerRadius.bubble)
                    .stroke(isReviewer ? Color.accentAmber.opacity(0.3) : (message.sender == .bot ? Color.borderColor : Color.clear), lineWidth: 1)
            )
            
            if message.sender == .bot || message.sender == .reviewer { Spacer(minLength: 60) }
        }
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .move(edge: .bottom)),
            removal: .opacity
        ))
    }
    
    // MARK: - Chat Input Area (with 2nd Opinion toggle)
    
    private var chatInputArea: some View {
        HStack(spacing: Spacing.sm) {
            // 2nd Opinion toggle
            Button(action: { secondOpinionEnabled.toggle() }) {
                HStack(spacing: 3) {
                    Image(systemName: secondOpinionEnabled ? "checkmark.shield.fill" : "checkmark.shield")
                        .font(.system(size: 13))
                    Text("2nd")
                        .font(Typography.caption2)
                }
                .foregroundColor(secondOpinionEnabled ? .accentAmber : .textSecondary)
                .padding(.horizontal, Spacing.xs)
                .padding(.vertical, Spacing.xxs)
                .background(secondOpinionEnabled ? Color.accentAmber.opacity(0.15) : Color.bgSidebar)
                .cornerRadius(CornerRadius.small)
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.small)
                        .stroke(secondOpinionEnabled ? Color.accentAmber.opacity(0.4) : Color.borderColor, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(!engine.canSecondOpinion)
            .opacity(engine.canSecondOpinion ? 1.0 : 0.4)
            .help(engine.canSecondOpinion ? "Toggle 2nd Opinion review" : "Load a secondary model to enable 2nd Opinion")
            
            TextField("Ask a question about your documents...", text: $inputText)
                .textFieldStyle(.plain)
                .font(Typography.body)
                .foregroundColor(.textPrimary)
                .padding(Spacing.sm)
                .background(Color.bgSidebar)
                .cornerRadius(CornerRadius.medium)
                .overlay(RoundedRectangle(cornerRadius: CornerRadius.medium).stroke(Color.borderColor, lineWidth: 1))
                .disabled(engine.isGenerating)
                .onSubmit { Task { await sendMessage() } }
                .accessibilityLabel(A11yID.chatInput)
                .accessibilityHint("Type your question here")
            
            if engine.isGenerating {
                Button(action: { engine.cancelGeneration = true }) {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(
                            LinearGradient(colors: [.dangerRed, .red], startPoint: .top, endPoint: .bottom)
                        )
                }
                .buttonStyle(.plain)
                .help("Stop Generation")
                .accessibilityLabel("Stop generation")
            } else {
                Button(action: { Task { await sendMessage() } }) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(
                            inputText.isEmpty
                                ? LinearGradient(colors: [.gray], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [.accentBlue, .accentBlueHover], startPoint: .top, endPoint: .bottom)
                        )
                }
                .buttonStyle(.plain)
                .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel(A11yID.sendButton)
                .accessibilityHint("Press Enter to send")
            }
        }
        .padding(Spacing.md)
        .background(Color.bgPrimary)
        .overlay(Rectangle().frame(height: 1).foregroundColor(.borderColor), alignment: .top)
    }
    
    // MARK: - Loading Overlay
    
    private var loadingOverlay: some View {
        ZStack {
            Color.bgPrimary.opacity(0.75).ignoresSafeArea()
            
            VStack(spacing: Spacing.md) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .scaleEffect(1.3)
                    .tint(.accentBlue)
                
                Text(loadingText)
                    .font(Typography.body)
                    .foregroundColor(.textPrimary)
                    .opacity(pulseOpacity)
                    .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulseOpacity)
            }
            .padding(Spacing.lg)
            .background(.ultraThinMaterial)
            .cornerRadius(CornerRadius.large)
        }
        .transition(.opacity)
        .onAppear { pulseOpacity = 1.0 }
    }
    
    @State private var pulseOpacity: Double = 0.6
    
    // MARK: - Log Console
    
    private var logConsoleView: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.textSecondary)
                Text("System Logs")
                    .font(Typography.caption)
                    .foregroundColor(.textSecondary)
                Spacer()
                Button("Clear") { logEntries.removeAll() }
                    .font(Typography.caption)
                    .foregroundColor(.textSecondary)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
            .background(Color.bgSidebar)
            .overlay(Rectangle().frame(height: 1).foregroundColor(.borderColor), alignment: .bottom)
            
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(logEntries) { entry in
                            Text("[\(entry.timestamp, style: .time)] \(entry.text)")
                                .font(Typography.monospace)
                                .foregroundColor(entry.level.color)
                                .textSelection(.enabled)
                                .id(entry.id)
                        }
                    }
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xs)
                }
                .onChange(of: logEntries.count) { _, _ in
                    if let last = logEntries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            .background(Color.logBg)
            .accessibilityLabel(A11yID.logConsole)
        }
        .overlay(Rectangle().frame(height: 1).foregroundColor(.borderColor), alignment: .top)
    }
    
    // MARK: - Actions
    
    private func sendMessage() async {
        let text = inputText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        
        withAnimation(.spring(response: 0.35)) {
            messages.append(ChatMessage(sender: .user, text: text))
        }
        inputText = ""
        
        appendLog("Sending query to RAG engine: \(text)", level: .info)
        if secondOpinionEnabled && engine.canSecondOpinion {
            appendLog("2nd Opinion enabled — will review with \(engine.secondarySlot.displayName)", level: .info)
        }
        
        streamingText = ""
        streamingUpdateCounter = 0
        secondaryStreamingText = ""
        secondaryStreamingCounter = 0
        
        let useSecondOpinion = secondOpinionEnabled && engine.canSecondOpinion
        
        let result = await engine.query(
            queryText: text,
            selectedDocIDs: engine.selectedDocIDs,
            secondOpinion: useSecondOpinion,
            onChunk: { newChunk in
                self.streamingText += newChunk
                self.streamingUpdateCounter += 1
            },
            onReviewChunk: useSecondOpinion ? { newChunk in
                // When primary is done and review starts, clear primary streaming
                if !self.streamingText.isEmpty && self.secondaryStreamingText.isEmpty {
                    // First review chunk: finalize primary message
                    withAnimation(.spring(response: 0.35)) {
                        self.messages.append(ChatMessage(sender: .bot, text: self.streamingText, modelName: self.engine.primarySlot.displayName))
                        self.streamingText = ""
                    }
                }
                self.secondaryStreamingText += newChunk
                self.secondaryStreamingCounter += 1
            } : nil
        )
        
        withAnimation(.spring(response: 0.35)) {
            // Add primary answer if not already added by review chunk handler
            if !result.primaryAnswer.isEmpty && streamingText.isEmpty && !messages.contains(where: { $0.text == result.primaryAnswer }) {
                // Primary was already finalized during review, skip
            } else if !streamingText.isEmpty {
                // Primary wasn't finalized yet (no review ran)
                messages.append(ChatMessage(sender: .bot, text: result.primaryAnswer, stats: result.primaryStats, modelName: engine.primarySlot.displayName))
            } else {
                messages.append(ChatMessage(sender: .bot, text: result.primaryAnswer, stats: result.primaryStats, modelName: engine.primarySlot.displayName))
            }
            streamingText = ""
            
            // Add reviewer answer if present
            if let reviewAnswer = result.reviewAnswer {
                messages.append(ChatMessage(sender: .reviewer, text: reviewAnswer, stats: result.reviewStats, modelName: engine.secondarySlot.displayName))
            }
            secondaryStreamingText = ""
        }
        appendLog("Received response from RAG engine.", level: .info)
    }
    
    private func uploadDocument() {
        let dialog = NSOpenPanel()
        dialog.title = "Select a Document to Index"
        dialog.allowedContentTypes = [.pdf]
        dialog.allowsMultipleSelection = false
        dialog.canChooseDirectories = false
        
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        
        Task {
            isLoading = true
            loadingText = "Reading \(url.lastPathComponent)..."
            appendLog("Indexing document: \(url.lastPathComponent)", level: .info)
            
            let docId = await engine.indexDocument(filePath: url.path) { status in
                Task { @MainActor in
                    self.loadingText = status
                    self.appendLog(status, level: .info)
                }
            }
            
            engine.selectedDocIDs.insert(docId)
            
            isLoading = false
            appendLog("Document indexed with MLX Tree: \(docId)", level: .info)
            withAnimation(.spring(response: 0.35)) {
                messages.append(ChatMessage(sender: .bot, text: "✅ Document \"\(url.lastPathComponent)\" indexed successfully! You can now ask questions about it."))
            }
        }
    }
    
    private func loadNewModel(_ repoId: String, into slot: ModelSlot) async {
        let cleanId = repoId.trimmingCharacters(in: .whitespaces)
        guard !cleanId.isEmpty else { return }
        
        let slotLabel = slot === engine.primarySlot ? "Primary" : "2nd Opinion"
        
        showModelLoader = false
        isLoading = true
        loadingText = "Loading \(slotLabel) Model: \(cleanId)..."
        appendLog("Loading \(slotLabel) model: \(cleanId)", level: .info)
        
        await engine.loadModel(cleanId, into: slot)
        
        isLoading = false
        refreshLocalModels()
        
        if slot.isModelLoaded {
            appendLog("\(slotLabel) model loaded: \(slot.activeModelName)", level: .info)
            withAnimation(.spring(response: 0.35)) {
                let emoji = slot === engine.primarySlot ? "✅" : "🔍"
                messages.append(ChatMessage(sender: .bot, text: "\(emoji) \(slotLabel) model \(slot.activeModelName) loaded and ready!"))
            }
        } else {
            appendLog("\(slotLabel) model load failed: \(slot.loadingProgress)", level: .error)
            withAnimation(.spring(response: 0.35)) {
                messages.append(ChatMessage(sender: .bot, text: "❌ Failed to load \(slotLabel) model. \(slot.loadingProgress)"))
            }
        }
    }
    
    private func deleteModelCache(_ repoId: String) async {
        let cleanId = repoId.trimmingCharacters(in: .whitespaces)
        guard !cleanId.isEmpty else { return }
        
        appendLog("Deleting cache for model: \(cleanId)", level: .warning)
        let success = engine.deleteModelCache(cleanId)
        if success {
            appendLog("Successfully deleted cache for \(cleanId)", level: .info)
            withAnimation(.spring(response: 0.35)) {
                messages.append(ChatMessage(sender: .bot, text: "🗑️ Cache deleted for model: \(cleanId)"))
            }
        } else {
            appendLog("Cache not found or could not be deleted for \(cleanId)", level: .warning)
        }
        
        let modelShort = cleanId.split(separator: "/").last.map(String.init) ?? cleanId
        if engine.primarySlot.activeModelName.contains(modelShort) {
            engine.primarySlot.unload()
        }
        if engine.secondarySlot.activeModelName.contains(modelShort) {
            engine.secondarySlot.unload()
        }
        
        refreshLocalModels()
    }
    
    private func appendLog(_ text: String, level: LogEntry.LogLevel) {
        logEntries.append(LogEntry(text: text, level: level))
    }
    
    // MARK: - PDF Export
    
    private func exportChatToPDF() {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.pdf]
        savePanel.nameFieldStringValue = "Chat_Export_\(Date().formatted(.dateTime.year().month().day())).pdf"
        savePanel.title = "Export Chat to PDF"
        
        guard savePanel.runModal() == .OK, let url = savePanel.url else { return }
        
        Task {
            await generatePDF(to: url)
        }
    }
    
    private func generatePDF(to url: URL) async {
        // Get model name for header
        let modelName = engine.activeModelName.isEmpty 
            ? (engine.engineMode == .externalAPI ? engine.externalModelName : "Local Model")
            : engine.activeModelName
        
        // Page dimensions (A4-like)
        let pageWidth: CGFloat = 612
        let pageHeight: CGFloat = 792
        let margin: CGFloat = 50
        let contentWidth = pageWidth - (margin * 2)
        
        // PDF rendering using Core Graphics
        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        
        guard let consumer = CGDataConsumer(data: pdfData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return
        }
        
        // Use CTFont with Helvetica for proper Unicode support
        let headerFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 18, nil)
        let actorFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 12, nil)
        let bodyFont = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        let smallFont = CTFontCreateWithName("Helvetica" as CFString, 9, nil)
        
        var currentY: CGFloat = pageHeight - margin
        var pageNumber = 1
        
        // Start first page
        context.beginPDFPage(nil)
        
        // Draw header
        let headerText = "Chat Transcript"
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: headerFont,
            .foregroundColor: NSColor(red: 0.184, green: 0.506, blue: 0.969, alpha: 1.0)
        ]
        let headerString = NSAttributedString(string: headerText, attributes: headerAttrs)
        let headerLine = CTLineCreateWithAttributedString(headerString)
        
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: margin, y: currentY - 20)
        CTLineDraw(headerLine, context)
        context.restoreGState()
        currentY -= 40
        
        // Draw model info
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
        let dateString = dateFormatter.string(from: Date())
        let modelInfo = "Model: \(modelName) | Exported: \(dateString)"
        let modelInfoAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.gray
        ]
        let modelInfoString = NSAttributedString(string: modelInfo, attributes: modelInfoAttrs)
        let modelInfoLine = CTLineCreateWithAttributedString(modelInfoString)
        
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: margin, y: currentY - 12)
        CTLineDraw(modelInfoLine, context)
        context.restoreGState()
        currentY -= 30
        
        // Draw separator line
        context.setStrokeColor(NSColor.lightGray.cgColor)
        context.setLineWidth(0.5)
        context.move(to: CGPoint(x: margin, y: currentY))
        context.addLine(to: CGPoint(x: pageWidth - margin, y: currentY))
        context.strokePath()
        currentY -= 20
        
        // Draw messages
        for message in messages {
            // Check if we need a new page
            if currentY < margin + 60 {
                // Draw page number
                let pageText = "Page \(pageNumber)"
                let pageAttrs: [NSAttributedString.Key: Any] = [
                    .font: smallFont,
                    .foregroundColor: NSColor.gray
                ]
                let pageString = NSAttributedString(string: pageText, attributes: pageAttrs)
                let pageLine = CTLineCreateWithAttributedString(pageString)
                
                context.saveGState()
                context.textMatrix = .identity
                context.textPosition = CGPoint(x: pageWidth / 2 - 20, y: margin - 20)
                CTLineDraw(pageLine, context)
                context.restoreGState()
                
                context.endPDFPage()
                pageNumber += 1
                context.beginPDFPage(nil)
                currentY = pageHeight - margin
            }
            
            let actorName: String
            switch message.sender {
            case .user: actorName = "User"
            case .bot: actorName = message.modelName ?? modelName
            case .reviewer: actorName = "🔍 2nd Opinion (\(message.modelName ?? "Reviewer"))"
            }
            
            // Actor name
            let actorColor: NSColor = message.sender == .reviewer
                ? NSColor(red: 0.918, green: 0.694, blue: 0.149, alpha: 1.0)
                : NSColor(red: 0.184, green: 0.506, blue: 0.969, alpha: 1.0)
            let actorAttrs: [NSAttributedString.Key: Any] = [
                .font: actorFont,
                .foregroundColor: actorColor
            ]
            let actorString = NSAttributedString(string: "\(actorName):", attributes: actorAttrs)
            let actorLine = CTLineCreateWithAttributedString(actorString)
            
            context.saveGState()
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: margin, y: currentY - 12)
            CTLineDraw(actorLine, context)
            context.restoreGState()
            currentY -= 18
            
            // Message text with word wrap - paragraph styling
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = 4
            paragraphStyle.alignment = .left
            
            // User messages need dark text on white PDF, model messages use dark gray
            let nsTextColor: NSColor
            switch message.sender {
            case .user:
                nsTextColor = NSColor(red: 0.137, green: 0.525, blue: 0.212, alpha: 1.0)
            case .reviewer:
                nsTextColor = NSColor(red: 0.4, green: 0.3, blue: 0.1, alpha: 1.0)
            case .bot:
                nsTextColor = NSColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1.0)
            }
            
            let fullAttrs: [NSAttributedString.Key: Any] = [
                .font: bodyFont,
                .foregroundColor: nsTextColor,
                .paragraphStyle: paragraphStyle
            ]
            
            let messageString = NSAttributedString(string: message.text, attributes: fullAttrs)
            
            // Calculate wrapped lines using Core Text
            let framesetter = CTFramesetterCreateWithAttributedString(messageString)
            let suggestedSize = CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter,
                CFRange(location: 0, length: message.text.count),
                nil,
                CGSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude),
                nil
            )
            
            let path = CGMutablePath()
            path.addRect(CGRect(x: margin, y: currentY - suggestedSize.height, width: contentWidth, height: suggestedSize.height))
            
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
            
            // Draw text without coordinate system flip - just use the path directly
            CTFrameDraw(frame, context)
            
            currentY -= (suggestedSize.height + 20)
            
            // Timestamp
            let timeFormatter = DateFormatter()
            timeFormatter.dateFormat = "HH:mm"
            let timeString = NSAttributedString(
                string: timeFormatter.string(from: message.timestamp),
                attributes: [
                    .font: smallFont,
                    .foregroundColor: NSColor.gray
                ]
            )
            let timeLine = CTLineCreateWithAttributedString(timeString)
            
            context.saveGState()
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: margin, y: currentY - 10)
            CTLineDraw(timeLine, context)
            context.restoreGState()
            
            currentY -= 20
        }
        
        // Draw final page number
        let finalPageText = "Page \(pageNumber)"
        let finalPageAttrs: [NSAttributedString.Key: Any] = [
            .font: smallFont,
            .foregroundColor: NSColor.gray
        ]
        let finalPageString = NSAttributedString(string: finalPageText, attributes: finalPageAttrs)
        let finalPageLine = CTLineCreateWithAttributedString(finalPageString)
        
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: pageWidth / 2 - 20, y: margin - 20)
        CTLineDraw(finalPageLine, context)
        context.restoreGState()
        
        context.endPDFPage()
        context.closePDF()
        
        // Write to file
        do {
            try pdfData.write(to: url, options: .atomic)
            await MainActor.run {
                appendLog("Chat exported to PDF: \(url.lastPathComponent)", level: .info)
            }
        } catch {
            await MainActor.run {
                appendLog("Failed to export PDF: \(error.localizedDescription)", level: .error)
            }
        }
    }
}

// MARK: - Preview

#if DEBUG
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(NativeMLXEngine())
    }
}
#endif