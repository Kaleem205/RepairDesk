import SwiftUI

struct ContentView: View {
    @StateObject private var appEnvironment = AppEnvironment()
    @StateObject private var recents = RecentsStore()

    var body: some View {
        AnalyzeView()
            .tint(Theme.teal)
            .environmentObject(appEnvironment)
            .environmentObject(recents)
    }
}

#Preview {
    ContentView()
}
