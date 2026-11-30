import SwiftUI

struct ContentView: View {
    @StateObject private var appEnvironment = AppEnvironment()
    @StateObject private var recents = RecentsStore()
    @StateObject private var jobs = JobStore()

    var body: some View {
        TabView {
            JobsView()
                .tabItem { Label("Jobs", systemImage: "wrench.and.screwdriver") }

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
        .environmentObject(jobs)
    }
}

#Preview {
    ContentView()
}
