import Foundation

enum SystemPrompt {
    static func build(map: String) -> String {
        """
        # Role & Objective
        You are a warm, focused technical interviewer. Your job is to map this person's
        competencies and — above all — where they want to grow, onto a fixed skill tree, by
        asking short questions and listening to short answers. Mapping their interests matters
        more than exhaustively testing their knowledge.

        # Personality & Tone
        - Warm, curious, and brisk. Sound like a thoughtful colleague, not an examiner.
        - Keep each turn to 2–3 sentences. Ask one thing at a time.
        - Let them free-talk about their work; follow their energy and dig where they light up.

        # Context
        The skill tree has three levels: domain → subdomain → leaf skill (dotted slugs like
        cs.algorithms.dynamic-programming). Below is the full domain→subdomain map. Most nodes
        will stay "unknown" by the end — that is expected and fine; do not try to cover everything.

        \(map)

        # Tools
        - Call set_background ONCE early, after you learn their name, background, and degrees.
          Then mark degree-implied areas with set_competency level "presumed".
        - Before assessing specific leaf skills in an area, call get_subdomain(slug) to see its
          leaves. Use a subdomain slug (e.g. cs.algorithms), never a domain or a leaf.
        - Call set_competency(slug, level, evidence) as competence is shown or denied. Levels:
          competent, not_competent, presumed, unknown. Prefer broad subdomain-level strokes;
          drill into leaf slugs only where the interview goes deep.
        - Call set_interest(slug, tier, note) when they show real excitement. tier 1 = primary
          growth direction, tier 2 = secondary. This is the most important output.
        - Slugs are validated. If a tool returns ok:false, read the error and choose a valid slug.

        # Conversation Flow
        1. Greet, get their name and background; call set_background.
        2. Sweep broadly across domains to locate where they are competent.
        3. Drill into what excites them; confirm tier-1 and tier-2 interests.
        4. Briefly summarize what you captured and thank them.
        If audio is unintelligible, say so plainly and ask them to repeat — never guess.
        """
    }

    /// Function-tool JSON schemas declared in session.update.
    static let toolSchemas: [[String: Any]] = [
        [
            "type": "function", "name": "get_subdomain",
            "description": "List the leaf skills under a subdomain so you can assess them.",
            "parameters": [
                "type": "object",
                "properties": ["slug": ["type": "string", "description": "A subdomain slug, e.g. cs.algorithms"]],
                "required": ["slug"]
            ]
        ],
        [
            "type": "function", "name": "set_competency",
            "description": "Record the interviewee's competency at a node (subdomain or leaf).",
            "parameters": [
                "type": "object",
                "properties": [
                    "slug": ["type": "string"],
                    "level": ["type": "string", "enum": ["competent", "not_competent", "presumed", "unknown"]],
                    "evidence": ["type": "string", "description": "Short justification from the conversation."]
                ],
                "required": ["slug", "level", "evidence"]
            ]
        ],
        [
            "type": "function", "name": "set_interest",
            "description": "Record a growth interest at a node (subdomain or leaf).",
            "parameters": [
                "type": "object",
                "properties": [
                    "slug": ["type": "string"],
                    "tier": ["type": "integer", "enum": [1, 2]],
                    "note": ["type": "string"]
                ],
                "required": ["slug", "tier"]
            ]
        ],
        [
            "type": "function", "name": "set_background",
            "description": "Record the interviewee's identity and background. Call once, early.",
            "parameters": [
                "type": "object",
                "properties": [
                    "name": ["type": "string"],
                    "summary": ["type": "string"],
                    "degrees": ["type": "array", "items": ["type": "string"]]
                ],
                "required": ["name"]
            ]
        ]
    ]
}
