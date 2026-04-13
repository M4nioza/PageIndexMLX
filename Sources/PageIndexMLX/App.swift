import SwiftUI
import AppKit
import Engine

@main
struct PageIndexApp: App {
    @StateObject private var engine = NativeMLXEngine()
    
    init() {
        // macOS won't show windows for a raw SPM executable unless we force it to become a regular app.
        NSApplication.shared.setActivationPolicy(.regular)
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(engine)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 1100, height: 750)
        
        WindowGroup("Knowledge Graph", id: "knowledge_graph") {
            DocumentGraphWindow()
                .environmentObject(engine)
        }
        .defaultSize(width: 800, height: 800)
    }
}
