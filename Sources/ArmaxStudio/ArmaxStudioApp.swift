import SwiftUI

@main
struct ArmaxStudioApp: App {
    @StateObject private var store = StudioStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.activeProject != nil {
                    EditorWorkspaceView(store: store)
                } else {
                    HomeView(store: store)
                }
            }
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                store.importRBXLX(from: url)
            }
        }
    }
}
