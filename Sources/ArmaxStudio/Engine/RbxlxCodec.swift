import Foundation

enum RbxlxCodec {
    static func encode(project: StudioProject) -> String {
        var xml = """
        <roblox version="4">
          <Item class="Workspace">
            <Properties>
              <string name="Name">Workspace</string>
            </Properties>
        """

        let wsNodes = project.nodes.filter { $0.kind.is3DObject }
        for node in wsNodes {
            let cls: String
            switch node.kind {
            case .spawnLocation: cls = "SpawnLocation"
            case .pointLight: cls = "PointLight"
            default: cls = "Part"
            }
            let escapedName = escapeXML(node.name)
            xml += """

            <Item class="\(cls)">
              <Properties>
                <string name="Name">\(escapedName)</string>
                <CoordinateFrame name="CFrame">
                  <X>\(node.position.x)</X><Y>\(node.position.y)</Y><Z>\(node.position.z)</Z>
                  <R00>1</R00><R01>0</R01><R02>0</R02>
                  <R10>0</R10><R11>1</R11><R12>0</R12>
                  <R20>0</R20><R21>0</R21><R22>1</R22>
                </CoordinateFrame>
                <Vector3 name="size">
                  <X>\(node.size.x)</X><Y>\(node.size.y)</Y><Z>\(node.size.z)</Z>
                </Vector3>
                <Color3 name="Color">
                  <R>\(node.color.r)</R><G>\(node.color.g)</G><B>\(node.color.b)</B>
                </Color3>
                <float name="Transparency">\(node.transparency)</float>
                <bool name="Anchored">\(node.anchored ? "true" : "false")</bool>
                <bool name="CanCollide">\(node.canCollide ? "true" : "false")</bool>
              </Properties>
            </Item>
            """
        }

        xml += """

          </Item>
          <Item class="ServerScriptService">
            <Properties>
              <string name="Name">ServerScriptService</string>
            </Properties>
        """

        for script in project.nodes.filter({ $0.kind == .script }) {
            xml += """

            <Item class="Script">
              <Properties>
                <string name="Name">\(escapeXML(script.name))</string>
                <ProtectedString name="Source"><![CDATA[\(script.scriptSource)]]></ProtectedString>
              </Properties>
            </Item>
            """
        }

        xml += """

          </Item>
        </roblox>
        """
        return xml
    }

    static func decode(data: Data, fallbackName: String) throws -> StudioProject {
        let parser = RbxlxXMLParser(fallbackName: fallbackName)
        return try parser.parse(data: data)
    }

    private static func escapeXML(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private final class RbxlxXMLParser: NSObject, XMLParserDelegate {
    private let fallbackName: String
    private var ws = SceneNode(name: "Workspace", kind: .workspace)
    private var lighting = SceneNode(name: "Lighting", kind: .lighting)
    private var sss = SceneNode(name: "ServerScriptService", kind: .serverScriptService)
    private var nodes: [SceneNode] = []

    private var currentItemClass: String?
    private var currentNode: SceneNode?
    private var currentPropName: String?
    private var currentSubTag: String?
    private var buffer: String = ""

    init(fallbackName: String) {
        self.fallbackName = fallbackName
    }

    func parse(data: Data) throws -> StudioProject {
        nodes = [ws, lighting, sss]
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = self
        guard xmlParser.parse() else {
            throw xmlParser.parserError ?? NSError(domain: "ArmaxStudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "XML inválido"])
        }
        return StudioProject(name: fallbackName, nodes: nodes)
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        buffer = ""
        if elementName == "Item", let cls = attributeDict["class"] {
            currentItemClass = cls
            switch cls {
            case "Part", "WedgePart", "TrussPart", "MeshPart":
                var n = SceneNode(name: cls, kind: .part, parentId: ws.id)
                if cls == "WedgePart" { n.shape = .wedge }
                currentNode = n
            case "SpawnLocation":
                currentNode = SceneNode(name: "SpawnLocation", kind: .spawnLocation, parentId: ws.id)
            case "PointLight":
                currentNode = SceneNode(name: "PointLight", kind: .pointLight, parentId: ws.id)
            case "Script", "LocalScript", "ModuleScript":
                currentNode = SceneNode(name: cls, kind: .script, parentId: sss.id)
            default:
                break
            }
        } else if let name = attributeDict["name"] {
            currentPropName = name
        } else if ["X", "Y", "Z", "R", "G", "B"].contains(elementName) {
            currentSubTag = elementName
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)

        if let sub = currentSubTag, sub == elementName, var node = currentNode, let prop = currentPropName {
            let val = Float(trimmed) ?? 0
            if prop == "CFrame" {
                if sub == "X" { node.position.x = val }
                if sub == "Y" { node.position.y = val }
                if sub == "Z" { node.position.z = val }
            } else if prop == "size" || prop == "Size" {
                if sub == "X" { node.size.x = max(0.25, val) }
                if sub == "Y" { node.size.y = max(0.25, val) }
                if sub == "Z" { node.size.z = max(0.25, val) }
            } else if prop == "Color" || prop == "Color3" {
                if sub == "R" { node.color.r = Double(val) }
                if sub == "G" { node.color.g = Double(val) }
                if sub == "B" { node.color.b = Double(val) }
            }
            currentNode = node
            currentSubTag = nil
        } else if var node = currentNode, let prop = currentPropName {
            if prop == "Name" && elementName == "string" && !trimmed.isEmpty {
                node.name = trimmed
            } else if prop == "Source" && elementName == "ProtectedString" {
                node.scriptSource = buffer
            } else if prop == "Transparency" && elementName == "float" {
                node.transparency = Double(trimmed) ?? 0
            } else if prop == "Anchored" && elementName == "bool" {
                node.anchored = (trimmed.lowercased() == "true")
            } else if prop == "CanCollide" && elementName == "bool" {
                node.canCollide = (trimmed.lowercased() == "true")
            }
            currentNode = node
            if ["string", "ProtectedString", "float", "bool", "CoordinateFrame", "Vector3", "Color3"].contains(elementName) {
                currentPropName = nil
            }
        }

        if elementName == "Item" {
            if let node = currentNode {
                nodes.append(node)
                currentNode = nil
            }
            currentItemClass = nil
        }
    }
}
