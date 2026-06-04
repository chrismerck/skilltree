import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: InterviewModel
    @Environment(\.dismiss) private var dismiss
    @State private var key: String = ""
    @State private var voice: String = "marin"

    private let voices = ["marin", "cedar", "alloy"]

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
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    model.apiKey = key
                    model.setVoice(voice)
                    dismiss()
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 420)
        .onAppear { key = model.apiKey }
    }
}
