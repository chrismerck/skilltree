import Foundation

struct Leaf: Decodable, Equatable {
    let id: String
    let name: String
    let description: String
    let level: String
}

struct TreeSubdomain: Decodable {
    let id: String
    let name: String
    let description: String
    let skills: [Leaf]
}

struct TreeDomain: Decodable {
    let id: String
    let name: String
    let description: String
    let subdomains: [TreeSubdomain]
}

struct TreeData: Decodable {
    let domains: [TreeDomain]
}

enum SkillTreeError: Error { case resourceMissing }

final class SkillTree {
    let data: TreeData
    let validSlugs: Set<String>
    private let subdomainsBySlug: [String: TreeSubdomain]

    init(data raw: Data) throws {
        let decoded = try JSONDecoder().decode(TreeData.self, from: raw)
        self.data = decoded

        var slugs = Set<String>()
        var subs = [String: TreeSubdomain]()
        for domain in decoded.domains {
            slugs.insert(domain.id)
            for sub in domain.subdomains {
                slugs.insert(sub.id)
                subs[sub.id] = sub
                for leaf in sub.skills { slugs.insert(leaf.id) }
            }
        }
        self.validSlugs = slugs
        self.subdomainsBySlug = subs
    }

    static func loadBundled(_ bundle: Bundle = .main) throws -> SkillTree {
        guard let url = bundle.url(forResource: "skilltree", withExtension: "json") else {
            throw SkillTreeError.resourceMissing
        }
        return try SkillTree(data: Data(contentsOf: url))
    }

    /// Leaves of a subdomain, or nil if the slug is not a subdomain.
    func subdomainLeaves(_ slug: String) -> [Leaf]? {
        subdomainsBySlug[slug]?.skills
    }

    /// Domain→subdomain map injected into the system prompt. Leaves are intentionally omitted.
    func promptMap() -> String {
        var lines: [String] = []
        for domain in data.domains {
            lines.append("# \(domain.name) (\(domain.id))")
            lines.append("  \(domain.description)")
            for sub in domain.subdomains {
                lines.append("  - \(sub.id) — \(sub.name)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
