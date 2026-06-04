import Foundation

enum MiniTree {
    // Two domains, one with two subdomains, leaves under each. Enough to exercise all paths.
    static let json = """
    {
      "domains": [
        {
          "id": "cs", "name": "Computer Science", "description": "Theory.",
          "subdomains": [
            {
              "id": "cs.algorithms", "name": "Algorithms", "description": "Design & analysis.",
              "skills": [
                {"id": "cs.algorithms.dp", "name": "Dynamic Programming", "description": "Memoize.", "level": "intermediate"},
                {"id": "cs.algorithms.greedy", "name": "Greedy", "description": "Exchange args.", "level": "intermediate"}
              ]
            },
            {
              "id": "cs.complexity", "name": "Complexity", "description": "Hardness.",
              "skills": [
                {"id": "cs.complexity.np", "name": "NP-Completeness", "description": "Reductions.", "level": "advanced"}
              ]
            }
          ]
        },
        {
          "id": "math", "name": "Mathematics", "description": "Pure math.",
          "subdomains": [
            {
              "id": "math.analysis", "name": "Analysis", "description": "Limits.",
              "skills": [
                {"id": "math.analysis.limits", "name": "Limits", "description": "Epsilon-delta.", "level": "foundational"}
              ]
            }
          ]
        }
      ]
    }
    """
    static var data: Data { json.data(using: .utf8)! }
}
