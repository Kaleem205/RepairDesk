import SwiftUI

struct ContentView: View {
    private enum Tab {
        case jobs, analyze, batch, saved
    }

    @StateObject private var appEnvironment = AppEnvironment()
    @StateObject private var recents = RecentsStore()
    @StateObject private var jobs = JobStore()
    @StateObject private var analysis = AnalyzeViewModel()
    @State private var selectedTab: Tab = .jobs
    @State private var showImportBusy = false

    var body: some View {
        TabView(selection: $selectedTab) {
            JobsView()
                .tag(Tab.jobs)
                .tabItem { Label("Jobs", systemImage: "wrench.and.screwdriver") }

            AnalyzeView(vm: analysis)
                .tag(Tab.analyze)
                .tabItem { Label("Analyze", systemImage: "waveform") }

            BatchView()
                .tag(Tab.batch)
                .tabItem { Label("Batch", systemImage: "square.stack.3d.up") }

            SavedAnalysisView()
                .tag(Tab.saved)
                .tabItem { Label("Saved", systemImage: "clock.arrow.circlepath") }
        }
        .tint(Theme.teal)
        .environmentObject(appEnvironment)
        .environmentObject(recents)
        .environmentObject(jobs)
        .onOpenURL { url in
            guard url.isFileURL else { return }
            guard !analysis.isProcessing else {
                showImportBusy = true
                return
            }
            selectedTab = .analyze
            analysis.importRecording(url)
        }
        .alert("Recording in progress", isPresented: $showImportBusy) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Wait for the current analysis to finish, then open the new recording again.")
        }
    }
}

#Preview {
    ContentView()
}
