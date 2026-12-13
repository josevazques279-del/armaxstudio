import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @ObservedObject var store: StudioStore
    @State private var showImporter = false
    @State private var newProjectName = ""
    @State private var showNewAlert = false

    private let templates: [(title: String, subtitle: String, icon: String, accent: Color, builder: () -> StudioProject)] = [
        ("Baseplate", "Mapa vacío clásico con Spawn", "square.grid.3x3.fill", .blue, { .templateBaseplate(name: "Baseplate") }),
        ("Obby Starter", "Plataformas + moneda giratoria con script", "figure.run", .purple, { .templateObby(name: "Obby Starter") }),
        ("Neon Arena", "Iluminación nocturna, niebla y cristal", "sparkles", .cyan, { .templateNeonArena(name: "Neon Arena") }),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header banner
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(LinearGradient(colors: [.cyan, .blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 56, height: 56)
                            Image(systemName: "cube.transparent.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.white)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ArmaxStudio")
                                .font(.title2.bold())
                            Text("Editor 3D nativo para iOS • Sin telemetría")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button {
                            showImporter = true
                        } label: {
                            Label("Importar .rbxlx", systemImage: "square.and.arrow.down")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.blue.opacity(0.2))
                                .foregroundColor(.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.horizontal)

                    // Templates
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Plantillas")
                            .font(.headline)
                            .padding(.horizontal)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(templates, id: \.title) { tpl in
                                    Button {
                                        store.createProject(from: tpl.builder())
                                    } label: {
                                        VStack(alignment: .leading, spacing: 10) {
                                            Image(systemName: tpl.icon)
                                                .font(.title2)
                                                .foregroundColor(tpl.accent)
                                            Text(tpl.title)
                                                .font(.headline)
                                                .foregroundColor(.primary)
                                            Text(tpl.subtitle)
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                                .multilineTextAlignment(.leading)
                                        }
                                        .frame(width: 170, height: 112, alignment: .topLeading)
                                        .padding(14)
                                        .background(Color(.secondarySystemBackground))
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .stroke(tpl.accent.opacity(0.35), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }

                    // Recent projects
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Mis Proyectos")
                                .font(.headline)
                            Spacer()
                            Button {
                                newProjectName = "Mapa \(store.projects.count + 1)"
                                showNewAlert = true
                            } label: {
                                Label("Nuevo", systemImage: "plus")
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .padding(.horizontal)

                        if store.projects.isEmpty {
                            Text("Aún no tienes proyectos. Toca una plantilla para comenzar.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.horizontal)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(store.projects) { project in
                                    HStack(spacing: 12) {
                                        Image(systemName: "cube.fill")
                                            .font(.title3)
                                            .foregroundColor(.cyan)
                                            .frame(width: 40, height: 40)
                                            .background(Color.cyan.opacity(0.14))
                                            .clipShape(RoundedRectangle(cornerRadius: 10))

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(project.name)
                                                .font(.body.weight(.semibold))
                                            Text("\(project.nodes.count) objetos • \(project.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }

                                        Spacer()

                                        Button(role: .destructive) {
                                            store.deleteProject(project)
                                        } label: {
                                            Image(systemName: "trash")
                                                .foregroundColor(.red.opacity(0.8))
                                                .padding(8)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(12)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        store.openProject(project)
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.vertical, 16)
            }
            .background(Color(.systemBackground))
            .navigationBarHidden(true)
            .alert("Nuevo Proyecto", isPresented: $showNewAlert) {
                TextField("Nombre del proyecto", text: $newProjectName)
                Button("Crear") {
                    let trimmed = newProjectName.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.createProject(from: .templateBaseplate(name: trimmed.isEmpty ? "Nuevo Mapa" : trimmed))
                }
                Button("Cancelar", role: .cancel) {}
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [UTType.xml, UTType.data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let first = urls.first {
                    store.importRBXLX(from: first)
                }
            }
        }
    }
}
