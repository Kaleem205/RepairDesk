import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var showFilePicker = false
    @State private var selectedFile: URL?
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Import a support recording")
                    .font(.headline)

                Text("Choose an MP3 or WAV file from your iPhone.")
                    .foregroundStyle(.secondary)

                Button {
                    showFilePicker = true
                } label: {
                    Label("Choose Audio File", systemImage: "waveform")
                }
                .buttonStyle(.borderedProminent)

                if let selectedFile {
                    Label(selectedFile.lastPathComponent, systemImage: "checkmark.circle")
                }

                if let importError {
                    Text(importError)
                        .foregroundStyle(.red)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .navigationTitle("RepairDesk")
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.mp3, .wav]
        ) { result in
            switch result {
            case .success(let file):
                selectedFile = file
                importError = nil
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
    }
}

#Preview {
    ContentView()
}
