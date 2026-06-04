import Foundation

enum ToolDispatcher {
    /// Executes one tool call and returns the JSON string to send back as function_call_output.
    /// Never throws: every failure path returns {"ok":false,"error":...} the model can recover from.
    static func dispatch(name: String, argumentsJSON: String,
                         tree: SkillTree, artifact: inout Artifact) -> String {
        let args = (try? JSONSerialization.jsonObject(
            with: Data(argumentsJSON.utf8))) as? [String: Any] ?? [:]

        switch name {
        case "get_subdomain":
            guard let slug = args["slug"] as? String else { return err("missing 'slug'") }
            guard let leaves = tree.subdomainLeaves(slug) else {
                return err("'\(slug)' is not a subdomain; pick a subdomain slug from the map")
            }
            let payload = leaves.map { ["id": $0.id, "name": $0.name,
                                        "level": $0.level, "description": $0.description] }
            return ok(["leaves": payload])

        case "set_competency":
            guard let slug = args["slug"] as? String else { return err("missing 'slug'") }
            guard tree.validSlugs.contains(slug) else { return err("unknown slug: \(slug)") }
            guard let levelStr = args["level"] as? String,
                  let level = Competency(rawValue: levelStr) else {
                return err("level must be one of: competent, not_competent, presumed, unknown")
            }
            let evidence = args["evidence"] as? String ?? ""
            let source = (args["source"] as? String) ?? (level == .presumed ? "degree" : "interview")
            artifact.setCompetency(slug: slug, level: level, evidence: evidence, source: source)
            return ok(["slug": slug, "level": levelStr])

        case "set_interest":
            guard let slug = args["slug"] as? String else { return err("missing 'slug'") }
            guard tree.validSlugs.contains(slug) else { return err("unknown slug: \(slug)") }
            guard let tier = intValue(args["tier"]), tier == 1 || tier == 2 else {
                return err("tier must be 1 or 2")
            }
            let note = args["note"] as? String ?? ""
            artifact.setInterest(slug: slug, tier: tier, note: note)
            return ok(["slug": slug, "tier": tier])

        case "set_background":
            let name = args["name"] as? String ?? ""
            let summary = args["summary"] as? String ?? ""
            let degrees = (args["degrees"] as? [String]) ?? []
            artifact.setBackground(name: name, summary: summary, degrees: degrees)
            return ok(["name": name])

        default:
            return err("unknown tool: \(name)")
        }
    }

    // JSON numbers may decode as Int, Double, or NSNumber depending on the source.
    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let d = any as? Double { return Int(d) }
        if let n = any as? NSNumber { return n.intValue }
        return nil
    }

    private static func ok(_ extra: [String: Any]) -> String {
        encode(["ok": true].merging(extra) { _, new in new })
    }
    private static func err(_ message: String) -> String {
        encode(["ok": false, "error": message])
    }
    private static func encode(_ dict: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let s = String(data: data, encoding: .utf8) else { return #"{"ok":false,"error":"encode failed"}"# }
        return s
    }
}
