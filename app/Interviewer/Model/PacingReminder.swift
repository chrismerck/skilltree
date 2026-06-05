import Foundation

/// Builds the periodic "[TIME UPDATE]" note injected into the live session so the model paces
/// an extensive interview. Pure and deterministic — no I/O, no clock — so it is unit-tested.
enum PacingReminder {
    /// Seconds remaining at/under which the model should wrap up.
    static let wrapUpWindow: TimeInterval = 90

    static func build(elapsed: TimeInterval, total: TimeInterval, artifact: Artifact) -> String {
        let remaining = max(0, total - elapsed)
        let wrapUp = remaining <= wrapUpWindow || elapsed >= total

        let background = artifact.interviewee.name.isEmpty
            ? "background not yet captured" : "background captured"
        let competencies = "\(artifact.assessments.count) competencies recorded"
        let leaf = artifact.assessments.contains { $0.slug.filter { $0 == "." }.count >= 2 }
            ? "leaf-level skills assessed" : "no leaf-level skills assessed"
        let tier1 = artifact.interests.contains { $0.tier == 1 }
            ? "tier-1 interest set" : "tier-1 interest not yet set"
        let tier2 = artifact.interests.contains { $0.tier == 2 }
            ? "tier-2 interest set" : "tier-2 interest not yet set"
        let domains = Set(
            (artifact.assessments.map(\.slug) + artifact.interests.map(\.slug))
                .compactMap { $0.split(separator: ".").first.map(String.init) }
        )
        let breadth = "\(domains.count) domains touched"

        let directive: String
        if wrapUp {
            directive = "WRAP UP NOW: give a brief spoken recap of what you captured and thank them."
        } else if domains.count < 4 {
            directive = "Broaden first — you have only touched \(domains.count) domain(s). Survey "
                + "more domain areas with a quick question each before drilling deep. Do not wrap up yet."
        } else {
            directive = "Keep going — dig deep where there is signal and keep moving to domains you "
                + "have not touched yet. Do not wrap up yet."
        }

        return """
        [TIME UPDATE — private pacing note, do not read aloud]
        Time: \(mmss(elapsed)) elapsed of \(mmss(total)) (\(mmss(remaining)) left).
        Progress: \(background); \(competencies); \(leaf); \(tier1); \(tier2); \(breadth).
        \(directive)
        """
    }

    private static func mmss(_ t: TimeInterval) -> String {
        let secs = Int(max(0, t))
        return "\(secs / 60):\(String(format: "%02d", secs % 60))"
    }
}
