import SwiftUI

struct ExplorerPanelView: View {
    @ObservedObject var store: StudioStore

    var body: some View {
        VStack(spacing: 0) {
            // Quick insert bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    insertButton("Block", icon: "cube.fill") { store.addPart(shape: .block) }
                    insertButton("Sphere", icon: "circle.fill") { store.addPart(shape: .sphere) }
                    insertButton("Cylinder", icon: "cylinder.fill") { store.addPart(shape: .cylinder) }
                    insertButton("Wedge", icon: "triangle.fill") { store.addPart(shape: .wedge) }
                    insertButton("Spawn", icon: "flag.checkered") { store.addSpawnLocation() }
                    insertButton("Light", icon: "lightbulb.fill") { store.addPointLight() }
                    insertButton("Script", icon: "doc.text.fill") { store.addScript() }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .background(Color(.tertiarySystemBackground))

            Divider()

            if let project = store.activeProject {
                List {
                    let services = project.nodes.filter { $0.kind.isService }
                    ForEach(services) { service in
                        Section {
                            nodeRow(service, indent: 0)
                            let children = project.nodes.filter { $0.parentId == service.id }
                            ForEach(children) { child in
                                nodeRow(child, indent: 18)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func insertButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.blue.opacity(0.18))
                .foregroundColor(.cyan)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .disabled(store.isPlaying)
    }

    private func nodeRow(_ node: SceneNode, indent: CGFloat) -> some View {
        let isSelected = store.selectedNodeId == node.id
        return HStack(spacing: 8) {
            Spacer().frame(width: indent)
            Image(systemName: node.kind.iconName)
                .foregroundColor(node.kind.tintColor)
                .frame(width: 18)
            Text(node.name)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .lineLimit(1)
            Spacer()
            if isSelected && !node.kind.isService && !store.isPlaying {
                Button { store.focusCameraOnSelected() } label: {
                    Image(systemName: "scope").font(.caption)
                }
                .buttonStyle(.borderless)
                Button { store.duplicateSelected() } label: {
                    Image(systemName: "plus.square.on.square").font(.caption)
                }
                .buttonStyle(.borderless)
                Button(role: .destructive) { store.deleteSelected() } label: {
                    Image(systemName: "trash").font(.caption)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(isSelected ? Color.blue.opacity(0.22) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            store.selectedNodeId = node.id
        }
    }
}

struct PropertiesPanelView: View {
    @ObservedObject var store: StudioStore

    var body: some View {
        if let node = store.selectedNode {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if node.kind == .lighting, let lighting = store.activeProject?.lighting {
                        lightingEditor(lighting)
                    } else if node.kind.is3DObject {
                        objectProperties(node)
                    } else {
                        Text("\(node.name) (\(node.kind.rawValue))")
                            .font(.headline)
                        Text("Selecciona un Part, SpawnLocation, PointLight o Lighting para editar propiedades 3D.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(12)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .font(.title2)
                    .foregroundColor(.secondary)
                Text("Toca un objeto en el viewport o Explorer")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func lightingEditor(_ lighting: LightingSettings) -> some View {
        Text("Lighting (Iluminación global)")
            .font(.headline)

        VStack(alignment: .leading, spacing: 4) {
            Text(String(format: "Hora del día (ClockTime): %.1f h", lighting.clockTime))
                .font(.caption.weight(.semibold))
            Slider(
                value: Binding(
                    get: { lighting.clockTime },
                    set: { v in store.updateLighting { $0.clockTime = v } }
                ),
                in: 0...24,
                step: 0.5
            )
        }

        VStack(alignment: .leading, spacing: 4) {
            Text(String(format: "Brillo: %.2f", lighting.brightness))
                .font(.caption.weight(.semibold))
            Slider(
                value: Binding(
                    get: { lighting.brightness },
                    set: { v in store.updateLighting { $0.brightness = v } }
                ),
                in: 0.2...2.0,
                step: 0.05
            )
        }

        Toggle("Niebla (Fog)", isOn: Binding(
            get: { lighting.fogEnabled },
            set: { v in store.updateLighting { $0.fogEnabled = v } }
        ))
        .font(.subheadline)
    }

    @ViewBuilder
    private func objectProperties(_ node: SceneNode) -> some View {
        HStack {
            Text("Nombre")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            TextField("Nombre", text: Binding(
                get: { node.name },
                set: { v in store.updateSelectedNode { $0.name = v } }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.subheadline)
        }

        if node.kind == .part {
            HStack {
                Text("Forma").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                Spacer()
                Picker("Forma", selection: Binding(
                    get: { node.shape },
                    set: { v in store.updateSelectedNode({ $0.shape = v }, recordHistory: true) }
                )) {
                    ForEach(PartShape.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.segmented)
            }
        }

        vec3Editor("Position", value: node.position, step: 0.5) { updated in
            store.updateSelectedNode { $0.position = updated }
        }

        if node.kind != .pointLight {
            vec3Editor("Size", value: node.size, step: 0.5, minValue: 0.25) { updated in
                store.updateSelectedNode { $0.size = updated }
            }
            vec3Editor("Rotation (°)", value: node.rotation, step: 15.0) { updated in
                store.updateSelectedNode { $0.rotation = updated }
            }
        }

        // Color palette + picker
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Color").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                Spacer()
                ColorPicker("", selection: Binding(
                    get: { node.color.swiftUIColor },
                    set: { c in store.updateSelectedNode { $0.color = RGBA.from(color: c) } }
                ))
                .labelsHidden()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RGBA.palette, id: \.0) { _, swatch in
                        Circle()
                            .fill(swatch.swiftUIColor)
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 1))
                            .onTapGesture {
                                store.updateSelectedNode({ $0.color = swatch }, recordHistory: true)
                            }
                    }
                }
            }
        }

        if node.kind != .pointLight {
            HStack {
                Text("Material").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                Spacer()
                Picker("Material", selection: Binding(
                    get: { node.material },
                    set: { m in store.updateSelectedNode({ $0.material = m }, recordHistory: true) }
                )) {
                    ForEach(PartMaterial.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.menu)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: "Transparency: %.2f", node.transparency))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Slider(
                    value: Binding(
                        get: { node.transparency },
                        set: { t in store.updateSelectedNode { $0.transparency = t } }
                    ),
                    in: 0...0.95,
                    step: 0.05
                )
            }

            Toggle("Anchored (Fijo)", isOn: Binding(
                get: { node.anchored },
                set: { v in store.updateSelectedNode({ $0.anchored = v }, recordHistory: true) }
            ))
            Toggle("CanCollide (Colisión)", isOn: Binding(
                get: { node.canCollide },
                set: { v in store.updateSelectedNode({ $0.canCollide = v }, recordHistory: true) }
            ))
            Toggle("CastShadow (Sombra)", isOn: Binding(
                get: { node.castShadow },
                set: { v in store.updateSelectedNode({ $0.castShadow = v }, recordHistory: true) }
            ))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: "Intensidad: %.0f", node.lightIntensity))
                    .font(.caption.weight(.semibold))
                Slider(
                    value: Binding(
                        get: { node.lightIntensity },
                        set: { v in store.updateSelectedNode { $0.lightIntensity = v } }
                    ),
                    in: 100...4000,
                    step: 100
                )
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: "Alcance: %.0f studs", node.lightRange))
                    .font(.caption.weight(.semibold))
                Slider(
                    value: Binding(
                        get: { node.lightRange },
                        set: { v in store.updateSelectedNode { $0.lightRange = v } }
                    ),
                    in: 4...100,
                    step: 2
                )
            }
        }
    }

    private func vec3Editor(_ title: String, value: Vec3, step: Float, minValue: Float? = nil, onChange: @escaping (Vec3) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundColor(.secondary)
            HStack(spacing: 6) {
                axisChip("X", color: .red, val: value.x, step: step, minValue: minValue) { v in
                    onChange(Vec3(x: v, y: value.y, z: value.z))
                }
                axisChip("Y", color: .green, val: value.y, step: step, minValue: minValue) { v in
                    onChange(Vec3(x: value.x, y: v, z: value.z))
                }
                axisChip("Z", color: .blue, val: value.z, step: step, minValue: minValue) { v in
                    onChange(Vec3(x: value.x, y: value.y, z: v))
                }
            }
        }
    }

    private func axisChip(_ label: String, color: Color, val: Float, step: Float, minValue: Float?, onSet: @escaping (Float) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2.bold())
                .foregroundColor(color)
            Button("-") {
                let next = val - step
                onSet(minValue.map { max($0, next) } ?? next)
            }
            .font(.caption.bold())
            Text(String(format: "%.1f", val))
                .font(.caption2.monospacedDigit())
                .frame(minWidth: 32)
            Button("+") {
                onSet(val + step)
            }
            .font(.caption.bold())
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct ScriptEditorPanelView: View {
    @ObservedObject var store: StudioStore

    private let snippets: [(String, String)] = [
        ("print", "print(\"Hola ArmaxStudio!\")"),
        ("spin", "spin(\"Block1\", 0, 90, 0)"),
        ("bob", "bob(\"Block1\", 1.5, 2.0)"),
        ("setColor", "setColor(\"Block1\", 0.1, 0.85, 0.95)"),
        ("night", "setClockTime(22.0)"),
    ]

    var body: some View {
        if let script = activeScript {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Text(script.name)
                            .font(.caption.bold())
                            .foregroundColor(.mint)
                        ForEach(snippets, id: \.0) { name, code in
                            Button("+ \(name)") {
                                appendSnippet(code, to: script.id)
                            }
                            .font(.caption2.monospaced())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.mint.opacity(0.18))
                            .foregroundColor(.mint)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .background(Color(.tertiarySystemBackground))

                TextEditor(text: Binding(
                    get: { script.scriptSource },
                    set: { newCode in
                        store.selectedNodeId = script.id
                        store.updateSelectedNode { $0.scriptSource = newCode }
                    }
                ))
                .font(.system(.footnote, design: .monospaced))
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .padding(6)
            }
        } else {
            VStack(spacing: 10) {
                Text("No hay un Script seleccionado.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Crear Script") {
                    store.addScript()
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var activeScript: SceneNode? {
        if let sel = store.selectedNode, sel.kind == .script {
            return sel
        }
        return store.activeProject?.nodes.first(where: { $0.kind == .script })
    }

    private func appendSnippet(_ code: String, to id: UUID) {
        store.selectedNodeId = id
        store.updateSelectedNode { node in
            if !node.scriptSource.isEmpty && !node.scriptSource.hasSuffix("\n") {
                node.scriptSource += "\n"
            }
            node.scriptSource += code + "\n"
        }
    }
}

struct OutputPanelView: View {
    @ObservedObject var store: StudioStore

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Output (\(store.outputLogs.count))")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
                Button("Limpiar") {
                    store.clearOutput()
                }
                .font(.caption)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(.tertiarySystemBackground))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(store.outputLogs) { entry in
                        HStack(alignment: .top, spacing: 6) {
                            Text("[\(entry.level.prefix)]")
                                .font(.caption2.monospaced().bold())
                                .foregroundColor(entry.level.color)
                            Text(entry.message)
                                .font(.caption2.monospaced())
                                .foregroundColor(.primary)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(8)
            }
        }
    }
}
