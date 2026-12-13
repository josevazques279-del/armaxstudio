import Foundation

enum ArmaxCoreBridge {
    private struct CoreProjectDTO: Codable {
        var id: String
        var name: String
        var lighting: LightingSettings
        var nodes: [CoreNodeDTO]
    }

    private struct CoreNodeDTO: Codable {
        var id: String
        var name: String
        var kind: String
        var parentId: String?
        var shape: String
        var position: Vec3
        var size: Vec3
        var rotation: Vec3
        var color: RGBA
        var material: String
        var transparency: Double
        var anchored: Bool
        var canCollide: Bool
        var castShadow: Bool
        var lightIntensity: Double
        var lightRange: Double
        var scriptSource: String
    }

    private struct CoreLogDTO: Codable {
        var level: String
        var message: String
    }

    private struct CoreAnimDTO: Codable {
        var kind: String
        var nodeName: String
        var rx: Float?
        var ry: Float?
        var rz: Float?
        var amplitude: Float?
        var speed: Float?
    }

    private struct CoreLuauResponseDTO: Codable {
        var ok: Bool
        var project: CoreProjectDTO?
        var logs: [CoreLogDTO]?
        var animations: [CoreAnimDTO]?
    }

    private struct CoreErrorDTO: Codable {
        var error: String?
    }

    static func version() -> String {
        guard let ptr = armax_core_version() else { return "ArmaxCore" }
        defer { armax_free_string(ptr) }
        return String(cString: ptr)
    }

    static func importPlace(data: Data, fallbackName: String) throws -> StudioProject {
        let jsonStr: String = data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return "{}" }
            return fallbackName.withCString { cName in
                guard let out = armax_import_place(base, data.count, cName) else { return "{}" }
                defer { armax_free_string(out) }
                return String(cString: out)
            }
        }

        let jsonData = Data(jsonStr.utf8)
        if let err = try? JSONDecoder().decode(CoreErrorDTO.self, from: jsonData), let msg = err.error {
            throw NSError(domain: "ArmaxCore", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let dto = try JSONDecoder().decode(CoreProjectDTO.self, from: jsonData)
        return fromDTO(dto)
    }

    static func exportRBXL(project: StudioProject) -> Data? {
        guard let jsonData = try? JSONEncoder().encode(toDTO(project)),
              let jsonStr = String(data: jsonData, encoding: .utf8) else { return nil }
        let buf = jsonStr.withCString { armax_export_rbxl($0) }
        defer { armax_free_buffer(buf) }
        guard let ptr = buf.ptr, buf.len > 0 else { return nil }
        return Data(bytes: ptr, count: buf.len)
    }

    static func runLuau(project: StudioProject) -> ScriptRunResult {
        guard let jsonData = try? JSONEncoder().encode(toDTO(project)),
              let jsonStr = String(data: jsonData, encoding: .utf8) else {
            return ScriptRunResult(logs: [("Error serializando escena para Luau VM", .error)], animations: [], updatedProject: nil)
        }

        let outStr: String = jsonStr.withCString { cStr in
            guard let ptr = armax_run_luau(cStr) else { return "{}" }
            defer { armax_free_string(ptr) }
            return String(cString: ptr)
        }

        guard let respData = outStr.data(using: .utf8),
              let resp = try? JSONDecoder().decode(CoreLuauResponseDTO.self, from: respData) else {
            return ScriptRunResult(logs: [("Respuesta inválida de Luau VM", .error)], animations: [], updatedProject: nil)
        }

        let logs: [(String, OutputEntry.Level)] = (resp.logs ?? []).map { entry in
            let lvl: OutputEntry.Level
            switch entry.level {
            case "error": lvl = .error
            case "warning": lvl = .warning
            case "print": lvl = .scriptPrint
            default: lvl = .info
            }
            return (entry.message, lvl)
        }

        let anims: [ScriptAnimation] = (resp.animations ?? []).compactMap { a in
            if a.kind == "spin" {
                return .spin(nodeName: a.nodeName, rx: a.rx ?? 0, ry: a.ry ?? 0, rz: a.rz ?? 0)
            } else if a.kind == "bob" {
                return .bob(nodeName: a.nodeName, amplitude: a.amplitude ?? 1, speed: a.speed ?? 1)
            }
            return nil
        }

        let updated = resp.project.map { fromDTO($0) }
        return ScriptRunResult(logs: logs, animations: anims, updatedProject: updated)
    }

    private static func toDTO(_ p: StudioProject) -> CoreProjectDTO {
        CoreProjectDTO(
            id: p.id.uuidString,
            name: p.name,
            lighting: p.lighting,
            nodes: p.nodes.map { n in
                CoreNodeDTO(
                    id: n.id.uuidString,
                    name: n.name,
                    kind: n.kind.rawValue,
                    parentId: n.parentId?.uuidString,
                    shape: n.shape.rawValue,
                    position: n.position,
                    size: n.size,
                    rotation: n.rotation,
                    color: n.color,
                    material: n.material.rawValue,
                    transparency: n.transparency,
                    anchored: n.anchored,
                    canCollide: n.canCollide,
                    castShadow: n.castShadow,
                    lightIntensity: n.lightIntensity,
                    lightRange: n.lightRange,
                    scriptSource: n.scriptSource
                )
            }
        )
    }

    private static func fromDTO(_ dto: CoreProjectDTO) -> StudioProject {
        let nodes: [SceneNode] = dto.nodes.map { n in
            SceneNode(
                id: UUID(uuidString: n.id) ?? UUID(),
                name: n.name,
                kind: NodeKind(rawValue: n.kind) ?? .part,
                parentId: n.parentId.flatMap { UUID(uuidString: $0) },
                shape: PartShape(rawValue: n.shape) ?? .block,
                position: n.position,
                size: n.size,
                rotation: n.rotation,
                color: n.color,
                material: PartMaterial(rawValue: n.material) ?? .plastic,
                transparency: n.transparency,
                anchored: n.anchored,
                canCollide: n.canCollide,
                castShadow: n.castShadow,
                lightIntensity: n.lightIntensity,
                lightRange: n.lightRange,
                scriptSource: n.scriptSource
            )
        }
        return StudioProject(
            id: UUID(uuidString: dto.id) ?? UUID(),
            name: dto.name,
            updatedAt: Date(),
            lighting: dto.lighting,
            nodes: nodes
        )
    }
}
