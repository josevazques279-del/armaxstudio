import Foundation
import SwiftUI

struct Vec3: Codable, Equatable, Hashable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = Vec3(x: 0, y: 0, z: 0)
    static let one = Vec3(x: 1, y: 1, z: 1)
}

struct RGBA: Codable, Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double = 1.0

    var swiftUIColor: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var uiColor: UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }

    static func from(color: Color) -> RGBA {
        let ui = UIColor(color)
        var r: CGFloat = 0.5
        var g: CGFloat = 0.5
        var b: CGFloat = 0.5
        var a: CGFloat = 1.0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGBA(r: Double(r), g: Double(g), b: Double(b), a: Double(a))
    }

    static let palette: [(String, RGBA)] = [
        ("Medium Stone", RGBA(r: 0.64, g: 0.64, b: 0.65)),
        ("Dark Slate", RGBA(r: 0.25, g: 0.27, b: 0.30)),
        ("Bright Red", RGBA(r: 0.85, g: 0.22, b: 0.22)),
        ("Electric Blue", RGBA(r: 0.16, g: 0.52, b: 0.96)),
        ("Emerald", RGBA(r: 0.16, g: 0.72, b: 0.42)),
        ("Amber Gold", RGBA(r: 0.96, g: 0.72, b: 0.14)),
        ("Neon Cyan", RGBA(r: 0.10, g: 0.86, b: 0.92)),
        ("Violet", RGBA(r: 0.58, g: 0.32, b: 0.92)),
        ("Coral", RGBA(r: 0.96, g: 0.42, b: 0.36)),
        ("Snow White", RGBA(r: 0.95, g: 0.96, b: 0.98)),
    ]
}

enum PartShape: String, Codable, CaseIterable, Identifiable {
    case block = "Block"
    case sphere = "Sphere"
    case cylinder = "Cylinder"
    case wedge = "Wedge"

    var id: String { rawValue }
}

enum PartMaterial: String, Codable, CaseIterable, Identifiable {
    case plastic = "Plastic"
    case smoothPlastic = "SmoothPlastic"
    case metal = "Metal"
    case neon = "Neon"
    case wood = "Wood"
    case glass = "Glass"

    var id: String { rawValue }
}

enum NodeKind: String, Codable, CaseIterable {
    case workspace = "Workspace"
    case lighting = "Lighting"
    case serverScriptService = "ServerScriptService"
    case folder = "Folder"
    case part = "Part"
    case spawnLocation = "SpawnLocation"
    case pointLight = "PointLight"
    case script = "Script"

    var iconName: String {
        switch self {
        case .workspace: return "globe.americas.fill"
        case .lighting: return "sun.max.fill"
        case .serverScriptService: return "terminal.fill"
        case .folder: return "folder.fill"
        case .part: return "cube.fill"
        case .spawnLocation: return "flag.checkered"
        case .pointLight: return "lightbulb.fill"
        case .script: return "doc.text.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .workspace: return .blue
        case .lighting: return .yellow
        case .serverScriptService: return .purple
        case .folder: return .orange
        case .part: return .cyan
        case .spawnLocation: return .green
        case .pointLight: return .yellow
        case .script: return .mint
        }
    }

    var isService: Bool {
        switch self {
        case .workspace, .lighting, .serverScriptService:
            return true
        default:
            return false
        }
    }

    var is3DObject: Bool {
        switch self {
        case .part, .spawnLocation, .pointLight:
            return true
        default:
            return false
        }
    }
}

struct SceneNode: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var kind: NodeKind
    var parentId: UUID?

    var shape: PartShape = .block
    var position: Vec3 = .zero
    var size: Vec3 = Vec3(x: 4, y: 1, z: 4)
    var rotation: Vec3 = .zero // degrees
    var color: RGBA = RGBA(r: 0.64, g: 0.64, b: 0.65)
    var material: PartMaterial = .plastic
    var transparency: Double = 0.0
    var anchored: Bool = true
    var canCollide: Bool = true
    var castShadow: Bool = true

    var lightIntensity: Double = 1000.0
    var lightRange: Double = 24.0

    var scriptSource: String = ""
}

struct LightingSettings: Codable, Equatable {
    var clockTime: Double = 14.0 // 0..24
    var brightness: Double = 1.0
    var fogEnabled: Bool = false
}

enum EditorTool: String, CaseIterable, Identifiable {
    case select = "Select"
    case move = "Move"
    case scale = "Scale"
    case rotate = "Rotate"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .select: return "cursorarrow"
        case .move: return "arrow.up.and.down.and.arrow.left.and.right"
        case .scale: return "arrow.up.left.and.arrow.down.right"
        case .rotate: return "arrow.triangle.2.circlepath"
        }
    }
}

struct OutputEntry: Identifiable, Equatable {
    enum Level {
        case info
        case scriptPrint
        case warning
        case error

        var color: Color {
            switch self {
            case .info: return .secondary
            case .scriptPrint: return .cyan
            case .warning: return .yellow
            case .error: return .red
            }
        }

        var prefix: String {
            switch self {
            case .info: return "INFO"
            case .scriptPrint: return "PRINT"
            case .warning: return "WARN"
            case .error: return "ERR"
            }
        }
    }

    let id = UUID()
    let timestamp: Date
    let level: Level
    let message: String
}

struct StudioProject: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var updatedAt: Date = Date()
    var lighting: LightingSettings = LightingSettings()
    var nodes: [SceneNode]

    var workspaceId: UUID? {
        nodes.first(where: { $0.kind == .workspace })?.id
    }

    var scriptServiceId: UUID? {
        nodes.first(where: { $0.kind == .serverScriptService })?.id
    }

    static func templateBaseplate(name: String = "Baseplate") -> StudioProject {
        let ws = SceneNode(name: "Workspace", kind: .workspace)
        let lighting = SceneNode(name: "Lighting", kind: .lighting)
        let sss = SceneNode(name: "ServerScriptService", kind: .serverScriptService)

        let baseplate = SceneNode(
            name: "Baseplate",
            kind: .part,
            parentId: ws.id,
            shape: .block,
            position: Vec3(x: 0, y: -1, z: 0),
            size: Vec3(x: 64, y: 2, z: 64),
            color: RGBA(r: 0.32, g: 0.35, b: 0.38),
            material: .smoothPlastic,
            anchored: true
        )

        let spawn = SceneNode(
            name: "SpawnLocation",
            kind: .spawnLocation,
            parentId: ws.id,
            shape: .block,
            position: Vec3(x: 0, y: 0.25, z: 0),
            size: Vec3(x: 6, y: 0.5, z: 6),
            color: RGBA(r: 0.22, g: 0.72, b: 0.44),
            material: .smoothPlastic,
            anchored: true
        )

        let welcomeScript = SceneNode(
            name: "WelcomeScript",
            kind: .script,
            parentId: sss.id,
            scriptSource: """
            -- Luau real ejecutado en ArmaxCore (Rust + mlua)
            print("ArmaxStudio 2.0 Luau VM iniciado!")
            for i = 1, 3 do
                local p = Instance.new("Part")
                p.Name = "LuauBlock" .. tostring(i)
                p.Size = Vector3.new(3, 3, 3)
                p.Position = Vector3.new(i * 5, 2 + i, -6)
                p.Color = Color3.fromRGB(20, 190, 255)
                p.Material = "Neon"
            end
            spin("LuauBlock2", 0, 90, 0)
            """
        )

        return StudioProject(
            name: name,
            lighting: LightingSettings(clockTime: 14.0, brightness: 1.0, fogEnabled: false),
            nodes: [ws, lighting, sss, baseplate, spawn, welcomeScript]
        )
    }

    static func templateObby(name: String = "Obby Starter") -> StudioProject {
        let ws = SceneNode(name: "Workspace", kind: .workspace)
        let lighting = SceneNode(name: "Lighting", kind: .lighting)
        let sss = SceneNode(name: "ServerScriptService", kind: .serverScriptService)

        var nodes: [SceneNode] = [ws, lighting, sss]

        nodes.append(SceneNode(
            name: "StartPlatform",
            kind: .part,
            parentId: ws.id,
            position: Vec3(x: 0, y: -0.5, z: 0),
            size: Vec3(x: 12, y: 1, z: 12),
            color: RGBA(r: 0.24, g: 0.28, b: 0.34),
            material: .smoothPlastic
        ))

        nodes.append(SceneNode(
            name: "SpawnLocation",
            kind: .spawnLocation,
            parentId: ws.id,
            position: Vec3(x: 0, y: 0.25, z: 0),
            size: Vec3(x: 5, y: 0.5, z: 5),
            color: RGBA(r: 0.16, g: 0.72, b: 0.42),
            material: .neon
        ))

        let colors: [RGBA] = [
            RGBA(r: 0.16, g: 0.52, b: 0.96),
            RGBA(r: 0.58, g: 0.32, b: 0.92),
            RGBA(r: 0.96, g: 0.42, b: 0.36),
            RGBA(r: 0.96, g: 0.72, b: 0.14),
            RGBA(r: 0.10, g: 0.86, b: 0.92),
        ]

        for i in 1...5 {
            nodes.append(SceneNode(
                name: "Platform\(i)",
                kind: .part,
                parentId: ws.id,
                position: Vec3(x: Float(i) * 7.5, y: Float(i) * 1.2, z: Float(i % 2 == 0 ? 2.5 : -2.5)),
                size: Vec3(x: 5, y: 1, z: 5),
                color: colors[(i - 1) % colors.count],
                material: .plastic
            ))
        }

        nodes.append(SceneNode(
            name: "SpinningCoin",
            kind: .part,
            parentId: ws.id,
            shape: .cylinder,
            position: Vec3(x: 37.5, y: 8.5, z: -2.5),
            size: Vec3(x: 2.5, y: 0.6, z: 2.5),
            rotation: Vec3(x: 90, y: 0, z: 0),
            color: RGBA(r: 0.98, g: 0.80, b: 0.18),
            material: .neon
        ))

        nodes.append(SceneNode(
            name: "ObbyLogic",
            kind: .script,
            parentId: sss.id,
            scriptSource: """
            -- ArmaxStudio Obby Script
            print("Obby cargado: llega a SpinningCoin!")
            spin("SpinningCoin", 0, 140, 0)
            bob("Platform3", 1.5, 2.0)
            """
        ))

        return StudioProject(
            name: name,
            lighting: LightingSettings(clockTime: 11.5, brightness: 1.15, fogEnabled: false),
            nodes: nodes
        )
    }

    static func templateNeonArena(name: String = "Neon Arena") -> StudioProject {
        let ws = SceneNode(name: "Workspace", kind: .workspace)
        let lighting = SceneNode(name: "Lighting", kind: .lighting)
        let sss = SceneNode(name: "ServerScriptService", kind: .serverScriptService)

        var nodes: [SceneNode] = [ws, lighting, sss]

        nodes.append(SceneNode(
            name: "ArenaFloor",
            kind: .part,
            parentId: ws.id,
            position: Vec3(x: 0, y: -1, z: 0),
            size: Vec3(x: 48, y: 2, z: 48),
            color: RGBA(r: 0.10, g: 0.12, b: 0.18),
            material: .metal
        ))

        nodes.append(SceneNode(
            name: "SpawnLocation",
            kind: .spawnLocation,
            parentId: ws.id,
            position: Vec3(x: 0, y: 0.25, z: 14),
            size: Vec3(x: 6, y: 0.5, z: 6),
            color: RGBA(r: 0.10, g: 0.86, b: 0.92),
            material: .neon
        ))

        nodes.append(SceneNode(
            name: "CoreCrystal",
            kind: .part,
            parentId: ws.id,
            shape: .sphere,
            position: Vec3(x: 0, y: 5, z: 0),
            size: Vec3(x: 4, y: 4, z: 4),
            color: RGBA(r: 0.58, g: 0.32, b: 0.98),
            material: .neon
        ))

        nodes.append(SceneNode(
            name: "CoreLight",
            kind: .pointLight,
            parentId: ws.id,
            position: Vec3(x: 0, y: 8, z: 0),
            size: Vec3(x: 1, y: 1, z: 1),
            color: RGBA(r: 0.55, g: 0.40, b: 1.0),
            lightIntensity: 1800,
            lightRange: 38
        ))

        nodes.append(SceneNode(
            name: "ArenaController",
            kind: .script,
            parentId: sss.id,
            scriptSource: """
            -- Neon Arena Night Controller
            print("Neon Arena activo!")
            bob("CoreCrystal", 1.8, 1.5)
            spin("CoreCrystal", 25, 65, 10)
            """
        ))

        return StudioProject(
            name: name,
            lighting: LightingSettings(clockTime: 22.0, brightness: 0.65, fogEnabled: true),
            nodes: nodes
        )
    }
}
