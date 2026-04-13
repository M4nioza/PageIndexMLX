import SwiftUI
import Engine

// MARK: - Graph Window Constants (following ContentView spacing system)
enum GraphSpacing {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
}

struct DocumentGraphWindow: View {
    @EnvironmentObject var engine: NativeMLXEngine
    @State private var zoomScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    
    var body: some View {
        ZStack {
            // Dark "Deep Neural" Background
            Color(red: 0.05, green: 0.07, blue: 0.12).ignoresSafeArea()
            
            // Abstract Grid for Depth (scales with zoom)
            canvasGrid(scale: zoomScale, offset: offset)
            
            if engine.documents.isEmpty {
                emptyState(title: "No Documents", subtitle: "Index documents to see page connections")
            } else if engine.selectedDocIDs.isEmpty {
                emptyState(title: "No Document Selected", subtitle: "Select a document in the sidebar to visualize its connections")
            } else if engine.selectedDocIDs.count > 1 {
                emptyState(title: "Multiple Selections", subtitle: "Select one document at a time to maintain clarity")
            } else {
                let docId = engine.selectedDocIDs.first!
                if let doc = engine.documents.first(where: { $0.id == docId }) {
                    GeometryReader { geo in
                        PageGraph(
                            document: doc, 
                            activeNodes: engine.activeRAGNodes[doc.id] ?? [], 
                            isGenerating: engine.isGenerating,
                            zoomScale: zoomScale,
                            totalOffset: offset,
                            viewportSize: geo.size
                        )
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    lastOffset = offset
                                }
                        )
                    }
                }
            }
            
            // Floating Zoom Controls (bottom-right) - moved from toolbar
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    floatingZoomControls
                        .padding(GraphSpacing.md)
                }
            }
        }
        .navigationTitle("Document Map")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: { 
                    withAnimation(.spring()) { 
                        zoomScale = 1.0
                        offset = .zero
                        lastOffset = .zero
                    }
                }) {
                    Image(systemName: "arrow.counterclockwise")
                }
                .help("Reset view")
                .accessibilityLabel("Reset zoom and position")
            }
        }
    }
    
    // Floating Zoom Controls Panel
    private var floatingZoomControls: some View {
        VStack(spacing: GraphSpacing.xs) {
            HStack(spacing: 4) {
                Button(action: { withAnimation(.easeInOut(duration: 0.2)) { zoomScale = max(0.1, zoomScale * 0.8) } }) {
                    Image(systemName: "minus.magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                }
                .buttonStyle(.borderless)
                .help("Zoom out")
                .accessibilityLabel("Zoom out")
                
                Text("\(Int(zoomScale * 100))%")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 50)
                
                Button(action: { withAnimation(.easeInOut(duration: 0.2)) { zoomScale = min(5.0, zoomScale * 1.2) } }) {
                    Image(systemName: "plus.magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                }
                .buttonStyle(.borderless)
                .help("Zoom in")
                .accessibilityLabel("Zoom in")
            }
        }
        .padding(GraphSpacing.sm)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
    }
    
    private func canvasGrid(scale: CGFloat, offset: CGSize) -> some View {
        Canvas { context, size in
            let step: CGFloat = 50 * scale
            let offsetX = offset.width.truncatingRemainder(dividingBy: step)
            let offsetY = offset.height.truncatingRemainder(dividingBy: step)
            
            for x in stride(from: offsetX, through: size.width, by: step) {
                var p = Path()
                p.move(to: CGPoint(x: x, y: 0))
                p.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(p, with: .color(Color.white.opacity(0.02 * (scale > 0.5 ? 1 : 0.5))), lineWidth: 1)
            }
            for y in stride(from: offsetY, through: size.height, by: step) {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y))
                p.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(p, with: .color(Color.white.opacity(0.02 * (scale > 0.5 ? 1 : 0.5))), lineWidth: 1)
            }
        }
        .ignoresSafeArea()
    }
    
    private func emptyState(title: String, subtitle: String) -> some View {
        VStack(spacing: GraphSpacing.md) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 64))
                .foregroundStyle(LinearGradient(colors: [.blue, .purple], startPoint: .top, endPoint: .bottom))
            Text(title)
                .font(.title3.bold())
                .foregroundColor(.white)
            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
        }
    }
}

// MARK: - Page Graph (formerly NeuronGraph)

struct PageGraph: View {
    let document: NativeMLXEngine.DocumentInfo
    let activeNodes: Set<Int>
    let isGenerating: Bool
    let zoomScale: CGFloat
    let totalOffset: CGSize
    let viewportSize: CGSize
    
    @State private var nodePositions: [Int: CGPoint] = [:]
    @State private var hoverNode: Int? = nil
    @State private var selectedPage: Int? = nil
    @State private var pulsePhase: Double = 0
    
    // Internal helper to get screen coordinates
    private func screenPos(for i: Int) -> CGPoint? {
        guard let pos = nodePositions[i] else { return nil }
        let center = CGPoint(x: viewportSize.width / 2, y: viewportSize.height / 2)
        return CGPoint(
            x: center.x + (pos.x - 400) * zoomScale + totalOffset.width,
            y: center.y + (pos.y - 400) * zoomScale + totalOffset.height
        )
    }
    
    var body: some View {
        ZStack {
            // Draw Links between pages - Canvas redraws on zoomScale or totalOffset change
            Canvas { context, size in
                for (sourceStr, targets) in document.links ?? [:] {
                    guard let source = Int(sourceStr),
                          let startPos = screenPos(for: source) else { continue }
                    
                    for target in targets {
                        guard let endPos = screenPos(for: target) else { continue }
                        
                        let path = Path { p in
                            p.move(to: startPos)
                            // Bezier curve for "connection wire" look
                            let midX = (startPos.x + endPos.x) / 2
                            let midY = (startPos.y + endPos.y) / 2
                            // Offset control point for organic curve
                            let dx = endPos.x - startPos.x
                            let dy = endPos.y - startPos.y
                            let control = CGPoint(x: midX - dy * 0.1, y: midY + dx * 0.1)
                            p.addQuadCurve(to: endPos, control: control)
                        }
                        
                        let isActive = activeNodes.contains(source) && activeNodes.contains(target)
                        let color = isActive ? Color.cyan : Color.blue.opacity(0.15)
                        let width: CGFloat = (isActive ? 2.5 : 1.0) * max(0.5, min(zoomScale, 1.5))
                        
                        context.stroke(path, with: .color(color), lineWidth: width)
                        
                        if isActive && isGenerating {
                            // Energy pulse follows the zoom-pushed path
                            context.stroke(path, with: .color(Color.white.opacity(0.4)), 
                                         style: StrokeStyle(lineWidth: width + 1, dash: [10 * zoomScale, 20 * zoomScale], dashPhase: CGFloat(pulsePhase * 50 * zoomScale)))
                        }
                    }
                }
            }
            
            // Draw Page Nodes
            ForEach(1...document.pageCount, id: \.self) { i in
                if let pos = screenPos(for: i) {
                    PageNodeView(
                        pageNumber: i,
                        isActive: activeNodes.contains(i),
                        isHovered: hoverNode == i,
                        isSelected: selectedPage == i,
                        preview: document.pageTexts[String(i)] ?? "",
                        currentScale: zoomScale
                    )
                    .position(pos)
                    .onHover { hovering in
                        withAnimation { hoverNode = hovering ? i : nil }
                    }
                    .onTapGesture {
                        withAnimation(.spring()) {
                            selectedPage = (selectedPage == i ? nil : i)
                        }
                    }
                }
            }
            
            // Selection Detail Side Panel
            if let selected = selectedPage {
                HStack {
                    Spacer()
                    VStack(alignment: .leading, spacing: GraphSpacing.md) {
                        HStack {
                            Text("Page \(selected)")
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .foregroundColor(.cyan)
                            Spacer()
                            Button(action: { withAnimation { selectedPage = nil } }) {
                                Image(systemName: "xmark")
                                    .foregroundColor(.white.opacity(0.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Close detail panel")
                        }
                        
                        Divider().background(Color.white.opacity(0.2))
                        
                        ScrollView {
                            VStack(alignment: .leading, spacing: GraphSpacing.sm) {
                                Text("Content Preview")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white.opacity(0.6))
                                
                                Text(document.pageTexts[String(selected)] ?? "No data available")
                                    .font(.body)
                                    .lineSpacing(4)
                                    .foregroundColor(.white.opacity(0.9))
                                
                                Text("Connections")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white.opacity(0.6))
                                    .padding(.top, Spacing.xs)
                                
                                let links = document.links?[String(selected)] ?? []
                                if links.isEmpty {
                                    Text("No direct connections")
                                        .font(.callout)
                                        .italic()
                                        .foregroundColor(.white.opacity(0.4))
                                } else {
                                    ForEach(links, id: \.self) { target in
                                        HStack {
                                            Image(systemName: "link")
                                                .foregroundColor(.cyan)
                                                .font(.system(size: 8))
                                            Text("Link to Page \(target)")
                                                .font(.callout)
                                                .foregroundColor(.white.opacity(0.8))
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(GraphSpacing.lg)
                    .frame(width: 320)
                    .background(.ultraThinMaterial)
                    .background(Color.bgSidebar.opacity(0.8))
                    .overlay(Rectangle().frame(width: 1).foregroundColor(.white.opacity(0.1)), alignment: .leading)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                .ignoresSafeArea()
            }
        }
        .onAppear {
            generatePageLayout()
        }
        .onReceive(Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()) { _ in
            if isGenerating {
                pulsePhase += 0.05
            }
        }
    }
    
    private func generatePageLayout() {
        var positions: [Int: CGPoint] = [:]
        let center = CGPoint(x: 400, y: 400) // Virtual center for generation
        let scale: CGFloat = 80.0
        let angleStep = Double.pi * (3.0 - sqrt(5.0))
        
        for i in 1...document.pageCount {
            let r = scale * sqrt(CGFloat(i))
            let theta = angleStep * Double(i)
            
            let x = center.x + r * cos(theta)
            let y = center.y + r * sin(theta) * 0.7
            
            positions[i] = CGPoint(x: x, y: y)
        }
        self.nodePositions = positions
    }
}

// MARK: - Page Node View (formerly NeuronNodeView)

struct PageNodeView: View {
    let pageNumber: Int
    let isActive: Bool
    let isHovered: Bool
    let isSelected: Bool
    let preview: String
    let currentScale: CGFloat
    
    var body: some View {
        let baseSize: CGFloat = (isActive || isSelected) ? 24 : 16
        // Scale node slightly but not linearly to keep it visible/legible
        let displaySize = baseSize * (currentScale > 1.0 ? pow(currentScale, 0.5) : currentScale)
        
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill((isActive || isSelected) ? Color.cyan.opacity(0.3) : Color.blue.opacity(0.1))
                    .frame(width: displaySize * 1.6, height: displaySize * 1.6)
                    .blur(radius: ((isActive || isSelected) ? 8 : 4) * currentScale)
                
                Circle()
                    .fill(
                        LinearGradient(
                            colors: (isActive || isSelected) ? [.cyan, .blue] : [.gray.opacity(0.4), .blue.opacity(0.3)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: displaySize, height: displaySize)
                    .overlay(
                        Circle()
                            .stroke((isActive || isSelected) ? Color.white.opacity(0.6) : Color.blue.opacity(0.4), lineWidth: isSelected ? 2 : 1)
                    )
                
                if (isActive || isSelected || isHovered) && currentScale > 0.4 {
                    Text("\(pageNumber)")
                        .font(.system(size: 10 * currentScale, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .shadow(radius: 2)
                }
            }
            
            if isHovered {
                Text("Page \(pageNumber)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(4)
                    .offset(y: 5)
                    .fixedSize()
            }
        }
        .scaleEffect(isHovered ? 1.2 : 1.0)
        .animation(.spring(response: 0.3), value: isHovered)
        .animation(.spring(response: 0.3), value: isSelected)
        .popover(isPresented: .constant(isHovered)) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Page \(pageNumber)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.cyan)
                Divider().background(Color.white.opacity(0.1))
                Text(preview.prefix(200) + "...")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 200, alignment: .leading)
            }
            .padding(GraphSpacing.sm)
            .background(Color(red: 0.08, green: 0.1, blue: 0.15))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Page \(pageNumber)")
        .accessibilityValue(isActive ? "Active" : "Inactive")
        .accessibilityAddTraits(.isButton)
    }
}