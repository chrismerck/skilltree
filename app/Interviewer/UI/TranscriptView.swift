import SwiftUI

struct TranscriptView: View {
    let turns: [TranscriptTurn]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(turns) { turn in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(turn.role == .user ? "Interviewee" : "Interviewer")
                                .font(.caption2).foregroundStyle(.secondary)
                            Text(turn.text)
                                .foregroundStyle(turn.role == .user ? .primary : Color.accentColor)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(turn.id)
                    }
                }
                .padding()
            }
            .onChange(of: turns.last?.text) { _, _ in
                if let last = turns.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }
}
