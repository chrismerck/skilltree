import Foundation

enum Competency: String, Codable {
    case competent, not_competent, presumed, unknown
}

struct Interviewee: Codable, Equatable {
    var name: String = ""
    var summary: String = ""
    var degrees: [String] = []
}

struct Assessment: Codable, Equatable {
    var slug: String
    var level: Competency
    var evidence: String
    var source: String   // "interview" | "degree"
}

struct Interest: Codable, Equatable {
    var slug: String
    var tier: Int        // 1 | 2
    var note: String
}

struct Artifact: Codable {
    var version: Int = 1
    var interviewee = Interviewee()
    var createdAt: String
    var assessments: [Assessment] = []
    var interests: [Interest] = []

    mutating func setBackground(name: String, summary: String, degrees: [String]) {
        interviewee = Interviewee(name: name, summary: summary, degrees: degrees)
    }

    mutating func setCompetency(slug: String, level: Competency, evidence: String, source: String) {
        let entry = Assessment(slug: slug, level: level, evidence: evidence, source: source)
        if let i = assessments.firstIndex(where: { $0.slug == slug }) {
            assessments[i] = entry
        } else {
            assessments.append(entry)
        }
    }

    mutating func setInterest(slug: String, tier: Int, note: String) {
        let entry = Interest(slug: slug, tier: tier, note: note)
        if let i = interests.firstIndex(where: { $0.slug == slug }) {
            interests[i] = entry
        } else {
            interests.append(entry)
        }
    }

    func toJSON() throws -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(data: try enc.encode(self), encoding: .utf8)!
    }
}
