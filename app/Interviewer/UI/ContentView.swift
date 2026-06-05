import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model = InterviewModel()
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            if let msg = errorMessage { errorBanner(msg) }
            HSplitView {
                TranscriptView(turns: model.transcript)
                    .frame(minWidth: 380)
                SkillMapView(artifact: model.artifact)
                    .frame(minWidth: 320)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                statusLabel
                Spacer()
                Button(isLive ? "Stop" : "Start", action: toggle)
                Button("Copy JSON") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.artifactJSON(), forType: .string)
                }
                Button("Copy transcript") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.transcriptText(), forType: .string)
                }
                Button("Save…", action: save)
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView(model: model) }
        .frame(minWidth: 900, minHeight: 600)
    }

    private var isLive: Bool { model.connection == .live || model.connection == .connecting }

    @ViewBuilder private var statusLabel: some View {
        switch model.connection {
        case .idle: Label("Idle", systemImage: "circle").foregroundStyle(.secondary)
        case .connecting: Label("Connecting…", systemImage: "circle.dotted").foregroundStyle(.orange)
        case .live: Label("Live", systemImage: "circle.fill").foregroundStyle(.green)
        case .error(let m): Label(m, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }

    private var errorMessage: String? {
        if case .error(let m) = model.connection { return m }
        return nil
    }

    @ViewBuilder private func errorBanner(_ msg: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(msg)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Dismiss") { model.stop() }
                .buttonStyle(.borderless)
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red)
    }

    private func toggle() { isLive ? model.stop() : model.start() }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "skill-profile.json"
        if panel.runModal() == .OK, let url = panel.url {
            try? model.artifactJSON().write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
