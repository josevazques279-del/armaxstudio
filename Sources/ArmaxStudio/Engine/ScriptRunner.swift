import Foundation

enum ScriptAnimation: Equatable {
    case spin(nodeName: String, rx: Float, ry: Float, rz: Float)
    case bob(nodeName: String, amplitude: Float, speed: Float)
}

struct ScriptRunResult {
    var logs: [(message: String, level: OutputEntry.Level)] = []
    var animations: [ScriptAnimation] = []
    var updatedProject: StudioProject?
}

/// Lightweight Luau-inspired script engine built specifically for ArmaxStudio.
/// Supported built-ins:
///   print("texto")
///   spin("PartName", rx, ry, rz)
///   bob("PartName", amplitude, speed)
///   setColor("PartName", r, g, b)          -- 0..1 or 0..255
///   setPosition("PartName", x, y, z)
///   setSize("PartName", x, y, z)
///   setTransparency("PartName", value)
///   setClockTime(hours)
final class ScriptRunner {
    func executeAllScripts(in project: StudioProject) -> ScriptRunResult {
        var result = ScriptRunResult()
        var mutableProject = project
        var mutated = false

        let scripts = project.nodes.filter { $0.kind == .script }
        for script in scripts {
            let lines = script.scriptSource.components(separatedBy: .newlines)
            for (index, rawLine) in lines.enumerated() {
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.isEmpty || line.hasPrefix("--") { continue }

                if let args = parseCall(line, name: "print") {
                    let msg = args.map { stripQuotes($0) }.joined(separator: " ")
                    result.logs.append(("[\(script.name)] \(msg)", .scriptPrint))
                } else if let args = parseCall(line, name: "spin"), args.count == 4,
                          let rx = Float(args[1]), let ry = Float(args[2]), let rz = Float(args[3]) {
                    result.animations.append(.spin(nodeName: stripQuotes(args[0]), rx: rx, ry: ry, rz: rz))
                } else if let args = parseCall(line, name: "bob"), args.count == 3,
                          let amp = Float(args[1]), let speed = Float(args[2]) {
                    result.animations.append(.bob(nodeName: stripQuotes(args[0]), amplitude: amp, speed: speed))
                } else if let args = parseCall(line, name: "setColor"), args.count == 4,
                          let r = Double(args[1]), let g = Double(args[2]), let b = Double(args[3]) {
                    let target = stripQuotes(args[0])
                    let nr = r > 1 ? r / 255.0 : r
                    let ng = g > 1 ? g / 255.0 : g
                    let nb = b > 1 ? b / 255.0 : b
                    if let idx = mutableProject.nodes.firstIndex(where: { $0.name == target }) {
                        mutableProject.nodes[idx].color = RGBA(r: nr, g: ng, b: nb)
                        mutated = true
                    } else {
                        result.logs.append(("[\(script.name):\(index + 1)] Objeto no encontrado: \(target)", .warning))
                    }
                } else if let args = parseCall(line, name: "setPosition"), args.count == 4,
                          let x = Float(args[1]), let y = Float(args[2]), let z = Float(args[3]) {
                    let target = stripQuotes(args[0])
                    if let idx = mutableProject.nodes.firstIndex(where: { $0.name == target }) {
                        mutableProject.nodes[idx].position = Vec3(x: x, y: y, z: z)
                        mutated = true
                    }
                } else if let args = parseCall(line, name: "setSize"), args.count == 4,
                          let x = Float(args[1]), let y = Float(args[2]), let z = Float(args[3]) {
                    let target = stripQuotes(args[0])
                    if let idx = mutableProject.nodes.firstIndex(where: { $0.name == target }) {
                        mutableProject.nodes[idx].size = Vec3(x: max(0.25, x), y: max(0.25, y), z: max(0.25, z))
                        mutated = true
                    }
                } else if let args = parseCall(line, name: "setTransparency"), args.count == 2,
                          let t = Double(args[1]) {
                    let target = stripQuotes(args[0])
                    if let idx = mutableProject.nodes.firstIndex(where: { $0.name == target }) {
                        mutableProject.nodes[idx].transparency = min(1, max(0, t))
                        mutated = true
                    }
                } else if let args = parseCall(line, name: "setClockTime"), args.count == 1,
                          let h = Double(args[0]) {
                    mutableProject.lighting.clockTime = min(24, max(0, h))
                    mutated = true
                } else {
                    result.logs.append(("[\(script.name):\(index + 1)] Comando no reconocido: \(line)", .warning))
                }
            }
        }

        if mutated {
            result.updatedProject = mutableProject
        }
        return result
    }

    private func parseCall(_ line: String, name: String) -> [String]? {
        guard line.hasPrefix("\(name)("), line.hasSuffix(")") else { return nil }
        let start = line.index(line.startIndex, offsetBy: name.count + 1)
        let end = line.index(before: line.endIndex)
        let inner = String(line[start..<end]).trimmingCharacters(in: .whitespaces)
        if inner.isEmpty { return [] }

        var parts: [String] = []
        var current = ""
        var inQuotes = false
        for ch in inner {
            if ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
            } else if ch == "," && !inQuotes {
                parts.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            parts.append(current.trimmingCharacters(in: .whitespaces))
        }
        return parts
    }

    private func stripQuotes(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("\"") && t.hasSuffix("\"") && t.count >= 2 {
            t.removeFirst()
            t.removeLast()
        }
        return t
    }
}
