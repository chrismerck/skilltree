import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: InterviewModel
    @Environment(\.dismiss) private var dismiss
    @State private var key: String = ""
    @State private var voice: String = "marin"
    @State private var durationMinutes: Int = 10

    private let voices = ["marin", "cedar", "alloy"]
    private let durations = [5, 10, 20, 30]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings").font(.title2).bold()
            VStack(alignment: .leading, spacing: 6) {
                Text("OpenAI API Key").font(.headline)
                SecureField("sk-…", text: $key)
                    .textFieldStyle(.roundedBorder)
                Text("Stored only in your macOS Keychain. Used only to connect to api.openai.com.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Picker("Voice", selection: $voice) {
                ForEach(voices, id: \.self) { Text($0) }
            }
            Picker("Interview length", selection: $durationMinutes) {
                ForEach(durations, id: \.self) { Text("\($0) min") }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    model.apiKey = key
                    model.setVoice(voice)
                    model.durationMinutes = durationMinutes
                    dismiss()
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 420)
        .onAppear {
            key = model.apiKey
            voice = model.currentVoice
            durationMinutes = model.durationMinutes
        }
    }
}
