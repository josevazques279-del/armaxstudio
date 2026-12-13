import SwiftUI

enum BottomTab: String, CaseIterable, Identifiable {
    case explorer = "Explorer"
    case properties = "Properties"
    case script = "Script"
    case output = "Output"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .explorer: return "list.bullet.indent"
        case .properties: return "slider.horizontal.3"
        case .script: return "chevron.left.forwardslash.chevron.right"
        case .output: return "terminal"
        }
    }
}

struct EditorWorkspaceView: View {
    @ObservedObject var store: StudioStore
    @State private var selectedTab: BottomTab = .explorer
    @State private var drawerExpanded: Bool = true
    @State private var exportURL: URL?
    @State private var showShareSheet: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            topToolbar

            // Main 3D Viewport + floating controls
            ZStack {
                Viewport3DView(store: store)
                    .ignoresSafeArea(edges: .horizontal)

                if store.isPlaying {
                    playModeOverlay
                } else {
                    editModeOverlay
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Collapsible Studio bottom drawer
            if !store.isPlaying {
                bottomDrawer
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $showShareSheet) {
            if let url = exportURL {
                ActivityShareView(items: [url])
            }
        }
    }

    private var topToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    store.closeProject()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.bold())
                        .padding(8)
                        .background(Color(.tertiarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Text(store.activeProject?.name ?? "ArmaxStudio")
                    .font(.subheadline.bold())
                    .lineLimit(1)

                Divider().frame(height: 22)

                // Play / Stop
                Button {
                    store.togglePlay()
                } label: {
                    Label(store.isPlaying ? "Stop" : "Play", systemImage: store.isPlaying ? "stop.fill" : "play.fill")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(store.isPlaying ? Color.red : Color.green)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                if !store.isPlaying {
                    // Transform tools
                    HStack(spacing: 4) {
                        ForEach(EditorTool.allCases) { tool in
                            Button {
                                store.activeTool = tool
                            } label: {
                                Image(systemName: tool.iconName)
                                    .font(.caption.bold())
                                    .padding(8)
                                    .background(store.activeTool == tool ? Color.blue : Color(.tertiarySystemBackground))
                                    .foregroundColor(store.activeTool == tool ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }

                    Button { store.undo() } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .padding(8)
                            .background(Color(.tertiarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(!store.canUndo)

                    Button { store.redo() } label: {
                        Image(systemName: "arrow.uturn.forward")
                            .padding(8)
                            .background(Color(.tertiarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(!store.canRedo)

                    Button {
                        store.saveActiveProject()
                    } label: {
                        Image(systemName: "square.and.arrow.down.fill")
                            .padding(8)
                            .background(Color(.tertiarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Button {
                        if let url = store.exportActiveProjectRBXLX() {
                            exportURL = url
                            showShareSheet = true
                        }
                    } label: {
                        Label(".rbxlx", systemImage: "square.and.arrow.up")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.blue.opacity(0.2))
                            .foregroundColor(.cyan)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemBackground))
    }

    @ViewBuilder
    private var editModeOverlay: some View {
        VStack {
            HStack {
                if let sel = store.selectedNode {
                    HStack(spacing: 6) {
                        Image(systemName: sel.kind.iconName)
                            .foregroundColor(sel.kind.tintColor)
                        Text(sel.name)
                            .font(.caption.bold())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        drawerExpanded.toggle()
                    }
                } label: {
                    Image(systemName: drawerExpanded ? "chevron.down.circle.fill" : "chevron.up.circle.fill")
                        .font(.title3)
                        .padding(6)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                }
            }
            .padding(10)

            Spacer()

            // Quick touch nudge gizmo pad for Move / Scale / Rotate
            if store.activeTool != .select, let sel = store.selectedNode, sel.kind.is3DObject {
                HStack(spacing: 10) {
                    nudgeGroup("X", color: .red, axis: 0)
                    nudgeGroup("Y", color: .green, axis: 1)
                    nudgeGroup("Z", color: .blue, axis: 2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 10)
            }
        }
    }

    private func nudgeGroup(_ label: String, color: Color, axis: Int) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption.bold()).foregroundColor(color)
            Button("-") { store.nudgeSelected(axis: axis, delta: -store.snapIncrement) }
                .font(.caption.bold())
                .frame(width: 26, height: 26)
                .background(color.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            Button("+") { store.nudgeSelected(axis: axis, delta: store.snapIncrement) }
                .font(.caption.bold())
                .frame(width: 26, height: 26)
                .background(color.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private var playModeOverlay: some View {
        VStack {
            HStack {
                Text("PLAY MODE • Física + ArmaxScript activos")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.green.opacity(0.85))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                Spacer()
            }
            .padding(12)

            Spacer()

            HStack(alignment: .bottom) {
                VirtualJoystickView { vec in
                    store.moveInput = vec
                }
                .padding(.leading, 24)
                .padding(.bottom, 24)

                Spacer()

                Button {
                    store.jumpTriggerNonce += 1
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.title2.bold())
                        .frame(width: 68, height: 68)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 2))
                }
                .padding(.trailing, 28)
                .padding(.bottom, 30)
            }
        }
    }

    private var bottomDrawer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(BottomTab.allCases) { tab in
                    Button {
                        selectedTab = tab
                        if !drawerExpanded {
                            withAnimation { drawerExpanded = true }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.caption)
                            Text(tab.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(selectedTab == tab && drawerExpanded ? Color.blue.opacity(0.22) : Color.clear)
                        .foregroundColor(selectedTab == tab && drawerExpanded ? .cyan : .secondary)
                    }
                }
            }
            .background(Color(.secondarySystemBackground))

            if drawerExpanded {
                Divider()
                Group {
                    switch selectedTab {
                    case .explorer:
                        ExplorerPanelView(store: store)
                    case .properties:
                        PropertiesPanelView(store: store)
                    case .script:
                        ScriptEditorPanelView(store: store)
                    case .output:
                        OutputPanelView(store: store)
                    }
                }
                .frame(height: 255)
            }
        }
    }
}

struct VirtualJoystickView: View {
    var onChange: (CGVector) -> Void
    @State private var knobOffset: CGSize = .zero
    private let radius: CGFloat = 46

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: radius * 2, height: radius * 2)
                .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 2))

            Circle()
                .fill(Color.cyan.opacity(0.85))
                .frame(width: 38, height: 38)
                .offset(knobOffset)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let dist = hypot(dx, dy)
                    let clamped = min(dist, radius)
                    let angle = atan2(dy, dx)
                    let ox = cos(angle) * clamped
                    let oy = sin(angle) * clamped
                    knobOffset = CGSize(width: ox, height: oy)
                    onChange(CGVector(dx: ox / radius, dy: oy / radius))
                }
                .onEnded { _ in
                    knobOffset = .zero
                    onChange(.zero)
                }
        )
    }
}

struct ActivityShareView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
