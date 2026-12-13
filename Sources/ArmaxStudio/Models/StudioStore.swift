import Foundation
import SwiftUI

@MainActor
final class StudioStore: ObservableObject {
    @Published var projects: [StudioProject] = []
    @Published var activeProject: StudioProject?
    @Published var selectedNodeId: UUID?
    @Published var activeTool: EditorTool = .select
    @Published var isPlaying: Bool = false
    @Published var outputLogs: [OutputEntry] = []
    @Published var snapIncrement: Float = 0.5
    @Published var focusCameraNonce: Int = 0
    @Published var sceneRevision: Int = 0

    // Runtime animations started by ArmaxScript during Play mode
    @Published var activeAnimations: [ScriptAnimation] = []
    // Virtual joystick input during Play mode (-1...1)
    @Published var moveInput: CGVector = .zero
    @Published var jumpTriggerNonce: Int = 0

    private var undoStack: [StudioProject] = []
    private var redoStack: [StudioProject] = []
    private var playSnapshot: StudioProject?

    private let storage = ProjectStorage()

    init() {
        projects = storage.loadAll()
        if projects.isEmpty {
            let starter = StudioProject.templateBaseplate(name: "Mi Primer Mapa")
            projects = [starter]
            storage.save(starter)
        }
        log("ArmaxStudio listo. Selecciona o crea un proyecto.", level: .info)
    }

    var selectedNode: SceneNode? {
        guard let project = activeProject, let id = selectedNodeId else { return nil }
        return project.nodes.first(where: { $0.id == id })
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    // MARK: - Project Lifecycle

    func openProject(_ project: StudioProject) {
        stopPlayIfNeeded()
        activeProject = project
        selectedNodeId = project.nodes.first(where: { $0.kind == .part })?.id ?? project.workspaceId
        undoStack.removeAll()
        redoStack.removeAll()
        sceneRevision += 1
        log("Proyecto abierto: \(project.name)", level: .info)
    }

    func closeProject() {
        stopPlayIfNeeded()
        saveActiveProject()
        activeProject = nil
        selectedNodeId = nil
    }

    func createProject(from template: StudioProject) {
        var copy = template
        copy.id = UUID()
        copy.updatedAt = Date()
        projects.insert(copy, at: 0)
        storage.save(copy)
        openProject(copy)
    }

    func deleteProject(_ project: StudioProject) {
        if activeProject?.id == project.id {
            closeProject()
        }
        projects.removeAll(where: { $0.id == project.id })
        storage.delete(id: project.id)
    }

    func saveActiveProject() {
        guard var project = activeProject else { return }
        if isPlaying, let snap = playSnapshot {
            project = snap
        }
        project.updatedAt = Date()
        if !isPlaying {
            activeProject = project
        }
        if let idx = projects.firstIndex(where: { $0.id == project.id }) {
            projects[idx] = project
        } else {
            projects.insert(project, at: 0)
        }
        storage.save(project)
        log("Proyecto guardado: \(project.name)", level: .info)
    }

    // MARK: - Undo / Redo

    private func recordUndo() {
        guard let current = activeProject, !isPlaying else { return }
        undoStack.append(current)
        if undoStack.count > 40 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard !isPlaying, let prev = undoStack.popLast(), let current = activeProject else { return }
        redoStack.append(current)
        activeProject = prev
        sceneRevision += 1
    }

    func redo() {
        guard !isPlaying, let next = redoStack.popLast(), let current = activeProject else { return }
        undoStack.append(current)
        activeProject = next
        sceneRevision += 1
    }

    // MARK: - Scene Editing

    func addPart(shape: PartShape = .block) {
        guard var project = activeProject, let wsId = project.workspaceId else { return }
        recordUndo()
        let count = project.nodes.filter { $0.kind == .part }.count + 1
        var yPos: Float = 2.0
        var xPos: Float = 0.0
        var zPos: Float = 0.0
        if let sel = selectedNode, sel.kind.is3DObject {
            xPos = sel.position.x + 4
            yPos = max(1, sel.position.y)
            zPos = sel.position.z
        }
        let node = SceneNode(
            name: "\(shape.rawValue)\(count)",
            kind: .part,
            parentId: wsId,
            shape: shape,
            position: Vec3(x: xPos, y: yPos, z: zPos),
            size: shape == .sphere ? Vec3(x: 3, y: 3, z: 3) : Vec3(x: 4, y: 2, z: 4),
            color: RGBA.palette[count % RGBA.palette.count].1,
            material: .plastic,
            anchored: true
        )
        project.nodes.append(node)
        activeProject = project
        selectedNodeId = node.id
        sceneRevision += 1
        saveActiveProject()
    }

    func addSpawnLocation() {
        guard var project = activeProject, let wsId = project.workspaceId else { return }
        recordUndo()
        let node = SceneNode(
            name: "SpawnLocation",
            kind: .spawnLocation,
            parentId: wsId,
            shape: .block,
            position: Vec3(x: 0, y: 0.5, z: 0),
            size: Vec3(x: 6, y: 0.5, z: 6),
            color: RGBA(r: 0.16, g: 0.72, b: 0.42),
            material: .smoothPlastic,
            anchored: true
        )
        project.nodes.append(node)
        activeProject = project
        selectedNodeId = node.id
        sceneRevision += 1
        saveActiveProject()
    }

    func addPointLight() {
        guard var project = activeProject, let wsId = project.workspaceId else { return }
        recordUndo()
        let count = project.nodes.filter { $0.kind == .pointLight }.count + 1
        let node = SceneNode(
            name: "PointLight\(count)",
            kind: .pointLight,
            parentId: wsId,
            position: Vec3(x: 0, y: 8, z: 0),
            size: Vec3(x: 1, y: 1, z: 1),
            color: RGBA(r: 1.0, g: 0.92, b: 0.65),
            lightIntensity: 1400,
            lightRange: 30
        )
        project.nodes.append(node)
        activeProject = project
        selectedNodeId = node.id
        sceneRevision += 1
        saveActiveProject()
    }

    func addScript() {
        guard var project = activeProject else { return }
        recordUndo()
        let parent = project.scriptServiceId ?? project.workspaceId
        let count = project.nodes.filter { $0.kind == .script }.count + 1
        let node = SceneNode(
            name: "Script\(count)",
            kind: .script,
            parentId: parent,
            scriptSource: """
            -- Nuevo script de ArmaxStudio
            print("Hola desde Script\(count)!")
            """
        )
        project.nodes.append(node)
        activeProject = project
        selectedNodeId = node.id
        saveActiveProject()
    }

    func duplicateSelected() {
        guard var project = activeProject, var sel = selectedNode, !sel.kind.isService else { return }
        recordUndo()
        sel.id = UUID()
        sel.name = "\(sel.name)_Copy"
        if sel.kind.is3DObject {
            sel.position.x += 2
        }
        project.nodes.append(sel)
        activeProject = project
        selectedNodeId = sel.id
        sceneRevision += 1
        saveActiveProject()
    }

    func deleteSelected() {
        guard var project = activeProject, let id = selectedNodeId else { return }
        guard let node = project.nodes.first(where: { $0.id == id }), !node.kind.isService else { return }
        recordUndo()
        project.nodes.removeAll { $0.id == id || $0.parentId == id }
        activeProject = project
        selectedNodeId = project.workspaceId
        sceneRevision += 1
        saveActiveProject()
    }

    func updateSelectedNode(_ mutate: (inout SceneNode) -> Void, recordHistory: Bool = false) {
        guard var project = activeProject, let id = selectedNodeId,
              let idx = project.nodes.firstIndex(where: { $0.id == id }) else { return }
        if recordHistory {
            recordUndo()
        }
        mutate(&project.nodes[idx])
        activeProject = project
        sceneRevision += 1
    }

    func nudgeSelected(axis: Int, delta: Float) {
        updateSelectedNode({ node in
            guard node.kind.is3DObject else { return }
            switch activeTool {
            case .select, .move:
                if axis == 0 { node.position.x += delta }
                if axis == 1 { node.position.y += delta }
                if axis == 2 { node.position.z += delta }
            case .scale:
                if axis == 0 { node.size.x = max(0.25, node.size.x + delta) }
                if axis == 1 { node.size.y = max(0.25, node.size.y + delta) }
                if axis == 2 { node.size.z = max(0.25, node.size.z + delta) }
            case .rotate:
                let deg = delta * 15.0
                if axis == 0 { node.rotation.x += deg }
                if axis == 1 { node.rotation.y += deg }
                if axis == 2 { node.rotation.z += deg }
            }
        }, recordHistory: true)
    }

    func updateLighting(_ mutate: (inout LightingSettings) -> Void) {
        guard var project = activeProject else { return }
        mutate(&project.lighting)
        activeProject = project
        sceneRevision += 1
    }

    func focusCameraOnSelected() {
        focusCameraNonce += 1
    }

    // MARK: - Play Mode & Scripting

    func togglePlay() {
        if isPlaying {
            stopPlayIfNeeded()
        } else {
            startPlay()
        }
    }

    private func startPlay() {
        guard let project = activeProject else { return }
        playSnapshot = project
        activeAnimations.removeAll()
        moveInput = .zero
        isPlaying = true
        log("=== Play Mode iniciado (Luau VM real) ===", level: .info)

        let result = ArmaxCoreBridge.runLuau(project: project)
        for line in result.logs {
            log(line.message, level: line.level)
        }
        if let updated = result.updatedProject {
            activeProject = updated
        }
        activeAnimations = result.animations
        sceneRevision += 1
    }

    func stopPlayIfNeeded() {
        guard isPlaying else { return }
        isPlaying = false
        activeAnimations.removeAll()
        moveInput = .zero
        if let snap = playSnapshot {
            activeProject = snap
            playSnapshot = nil
        }
        sceneRevision += 1
        log("=== Play Mode detenido (escena restaurada) ===", level: .info)
    }

    // MARK: - RBXL / RBXLX Import & Export (Rust rbx_binary + rbx_xml)

    func importRBXLX(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let name = url.deletingPathExtension().lastPathComponent
            let imported = try ArmaxCoreBridge.importPlace(data: data, fallbackName: name)
            projects.insert(imported, at: 0)
            storage.save(imported)
            openProject(imported)
            log("Importado \(url.lastPathComponent): \(imported.nodes.count) objetos (Rust rbx_binary/rbx_xml)", level: .info)
        } catch {
            log("Error importando archivo: \(error.localizedDescription)", level: .error)
        }
    }

    func exportActiveProjectRBXL() -> URL? {
        guard let project = activeProject, let data = ArmaxCoreBridge.exportRBXL(project: project) else {
            log("Error exportando binario .rbxl", level: .error)
            return nil
        }
        let safeName = project.name.replacingOccurrences(of: "/", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).rbxl")
        do {
            try data.write(to: url, options: .atomic)
            log("Exportado binario \(safeName).rbxl (\(data.count) bytes)", level: .info)
            return url
        } catch {
            log("Error guardando .rbxl: \(error.localizedDescription)", level: .error)
            return nil
        }
    }

    func exportActiveProjectRBXLX() -> URL? {
        guard let project = activeProject else { return nil }
        let xml = RbxlxCodec.encode(project: project)
        let safeName = project.name.replacingOccurrences(of: "/", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).rbxlx")
        do {
            try xml.write(to: url, atomically: true, encoding: .utf8)
            log("Exportado \(safeName).rbxlx", level: .info)
            return url
        } catch {
            log("Error exportando .rbxlx: \(error.localizedDescription)", level: .error)
            return nil
        }
    }

    // MARK: - Output

    func log(_ message: String, level: OutputEntry.Level = .info) {
        outputLogs.append(OutputEntry(timestamp: Date(), level: level, message: message))
        if outputLogs.count > 250 {
            outputLogs.removeFirst(outputLogs.count - 250)
        }
    }

    func clearOutput() {
        outputLogs.removeAll()
    }
}
