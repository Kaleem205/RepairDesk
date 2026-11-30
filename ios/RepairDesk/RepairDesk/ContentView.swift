import SwiftUI

struct ContentView: View {
    @StateObject private var appEnvironment = AppEnvironment()
    @StateObject private var recents = RecentsStore()

    var body: some View {
        TabView {
            AnalyzeView()
                .tabItem { Label("Analyze", systemImage: "waveform") }

            BatchView()
                .tabItem { Label("Batch", systemImage: "square.stack.3d.up") }

            SavedAnalysisView()
                .tabItem { Label("Saved", systemImage: "clock.arrow.circlepath") }
        }
        .tint(Theme.teal)
        .environmentObject(appEnvironment)
        .environmentObject(recents)
    }
}

#Preview {
    ContentView()
}
