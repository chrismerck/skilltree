import SwiftUI

struct SkillMapView: View {
    let artifact: Artifact

    private func color(_ level: Competency) -> Color {
        switch level {
        case .competent: return .green
        case .not_competent: return .red
        case .presumed: return .yellow
        case .unknown: return .gray
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                section(title: "Interests") {
                    if artifact.interests.isEmpty {
                        Text("None yet").foregroundStyle(.secondary)
                    }
                    ForEach(artifact.interests, id: \.slug) { i in
                        HStack {
                            Text("Tier \(i.tier)").font(.caption).bold()
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(i.tier == 1 ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.18))
                                .clipShape(Capsule())
                            Text(i.slug)
                            if !i.note.isEmpty { Text("— \(i.note)").foregroundStyle(.secondary) }
                        }
                    }
                }
                section(title: "Competencies") {
                    if artifact.assessments.isEmpty {
                        Text("None yet").foregroundStyle(.secondary)
                    }
                    ForEach(artifact.assessments, id: \.slug) { a in
                        HStack {
                            Circle().fill(color(a.level)).frame(width: 10, height: 10)
                            Text(a.slug)
                            Spacer()
                            Text(a.level.rawValue).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
    }
}
