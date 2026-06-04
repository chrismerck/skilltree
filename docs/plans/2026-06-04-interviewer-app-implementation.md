# Skill Tree Interviewer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a self-contained, redistributable native macOS app that runs a voice interview with OpenAI's `gpt-realtime-2` model and produces a shareable JSON artifact mapping the interviewee's competencies and tiered growth interests onto the bundled skill tree.

**Architecture:** A single SwiftUI macOS app (Xcode project generated from a text `project.yml` via XcodeGen). Pure, testable logic — skill-tree loading + slug validation, the artifact model, tool dispatch, the system-prompt builder, and realtime-event coding — is unit-tested with XCTest. The I/O layer — a `URLSessionWebSocketTask` realtime client, an `AVAudioEngine` capture/playback engine, and the Keychain store — is built with complete code and verified manually. The whole skill tree is bundled as one read-only `skilltree.json`; the model gets the domain→subdomain map in its system prompt and pulls leaf detail on demand via a tool call. The only outbound connection is to `api.openai.com`; the only disk write is a user-initiated save panel.

**Tech Stack:** Swift 5.9 / SwiftUI, AVFoundation, URLSession (WebSocket), Security (Keychain), XCTest. Build tooling: Node ≥20 (reusing `lib/load.js`) to assemble the bundled JSON; XcodeGen (`brew install xcodegen`) to generate the `.xcodeproj` from text; Xcode command-line tools (`xcodebuild`). All app *runtime* dependencies are first-party Apple frameworks only.

**Prerequisites for the engineer:** macOS with Xcode + command-line tools installed; `brew install xcodegen`; Node ≥20 already used by this repo. Spec: `docs/plans/2026-06-04-interviewer-app-design.md`.

**Canonical types (defined once, used throughout — do not rename):**

- `SkillTree` (class): `validSlugs: Set<String>`, `subdomainLeaves(_ slug: String) -> [Leaf]?`, `promptMap() -> String`, `init(data: Data) throws`, `static func loadBundled(_ bundle: Bundle = .main) throws -> SkillTree`.
- Decodable tree types: `TreeData{ domains:[TreeDomain] }`, `TreeDomain{ id,name,description:String; subdomains:[TreeSubdomain] }`, `TreeSubdomain{ id,name,description:String; skills:[Leaf] }`, `Leaf{ id,name,description,level:String }`.
- `Competency` (String enum): `competent`, `not_competent`, `presumed`, `unknown`.
- `Artifact` (Codable struct) with `setCompetency`, `setInterest`, `setBackground`, `toJSON()`.
- `ToolDispatcher.dispatch(name:argumentsJSON:tree:artifact:) -> String` (returns the `function_call_output` JSON string).
- `SystemPrompt.build(map:) -> String`.
- `ServerEvent` enum + `ServerEvent.parse(_:) -> ServerEvent`; `OutgoingEvent` builders returning `Data`.

---

## Task 1: Bundle the skill tree as `skilltree.json`

**Files:**
- Create: `bin/build-app-tree.js`
- Modify: `package.json:7-13` (add `build-app-tree` script)
- Test: `test/build-app-tree.test.js`

- [ ] **Step 1: Write the failing test**

Create `test/build-app-tree.test.js`:

```js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { loadTree } from '../lib/load.js';
import { buildAppTree } from '../bin/build-app-tree.js';

test('buildAppTree emits one slug per domain/subdomain/leaf', async () => {
  const { tree, nodes } = await loadTree(process.cwd());
  const data = buildAppTree(tree);

  const domains = data.domains.length;
  const subs = data.domains.reduce((n, d) => n + d.subdomains.length, 0);
  const leaves = data.domains.reduce(
    (n, d) => n + d.subdomains.reduce((m, s) => m + s.skills.length, 0), 0);

  // Every node in the authoritative loader must be representable in the bundle.
  assert.equal(domains + subs + leaves, nodes.size);
  assert.ok(leaves > 1500, `expected >1500 leaves, got ${leaves}`);

  // Leaf shape is exactly what get_subdomain returns to the model.
  const leaf = data.domains[0].subdomains[0].skills[0];
  assert.deepEqual(Object.keys(leaf).sort(), ['description', 'id', 'level', 'name']);
});
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `npm test -- test/build-app-tree.test.js`
Expected: FAIL — `Cannot find module '../bin/build-app-tree.js'` (or `buildAppTree is not a function`).

- [ ] **Step 3: Write the build script**

Create `bin/build-app-tree.js`:

```js
#!/usr/bin/env node
// Assembles the whole tree into app/Interviewer/Resources/skilltree.json,
// the single read-only resource the macOS app bundles. Reuses the authoritative loader.
import { writeFile, mkdir } from 'node:fs/promises';
import { dirname } from 'node:path';
import { loadTree } from '../lib/load.js';

// Pure transform — exported so tests can assert on it without touching disk.
export function buildAppTree(tree) {
  return {
    domains: tree.domains.map(d => ({
      id: d.id, name: d.name, description: d.description,
      subdomains: (d._subdomains || []).map(s => ({
        id: s.id, name: s.name, description: s.description,
        skills: (s.skills || []).map(k => ({
          id: k.id, name: k.name, description: k.description, level: k.level
        }))
      }))
    }))
  };
}

// Run as a script (not when imported by tests).
if (import.meta.url === `file://${process.argv[1]}`) {
  const { tree } = await loadTree(process.cwd());
  const data = buildAppTree(tree);
  const out = 'app/Interviewer/Resources/skilltree.json';
  await mkdir(dirname(out), { recursive: true });
  await writeFile(out, JSON.stringify(data));
  const subs = data.domains.reduce((n, d) => n + d.subdomains.length, 0);
  const leaves = data.domains.reduce(
    (n, d) => n + d.subdomains.reduce((m, s) => m + s.skills.length, 0), 0);
  console.log(`wrote ${out}: ${data.domains.length} domains, ${subs} subdomains, ${leaves} leaves`);
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `npm test -- test/build-app-tree.test.js`
Expected: PASS (all assertions).

- [ ] **Step 5: Add the npm script and generate the file**

Edit `package.json` `scripts` to add (after the `explorer` line):

```json
    "build-app-tree": "node bin/build-app-tree.js"
```

Run: `npm run build-app-tree`
Expected: prints `wrote app/Interviewer/Resources/skilltree.json: 13 domains, 149 subdomains, 1821 leaves` and the file exists.

- [ ] **Step 6: Commit**

```bash
git add bin/build-app-tree.js package.json test/build-app-tree.test.js app/Interviewer/Resources/skilltree.json
git commit -m "feat(app): bundle skill tree as skilltree.json for the macOS app"
```

---

## Task 2: Generate the Xcode project skeleton (XcodeGen)

This bootstraps the app + test targets so every later task can run `xcodebuild test`.

**Files:**
- Create: `app/project.yml`
- Create: `app/Interviewer/InterviewerApp.swift`
- Create: `app/InterviewerTests/SmokeTests.swift`
- Create: `app/.gitignore`

- [ ] **Step 1: Write the XcodeGen spec**

Create `app/project.yml`:

```yaml
name: Interviewer
options:
  bundleIdPrefix: com.zolibrabond
  deploymentTarget:
    macOS: "14.0"
  createIntermediateGroups: true
settings:
  base:
    SWIFT_VERSION: "5.9"
    CODE_SIGN_STYLE: Automatic
    CODE_SIGN_IDENTITY: "-"
    MARKETING_VERSION: "0.1.0"
    CURRENT_PROJECT_VERSION: "1"
targets:
  Interviewer:
    type: application
    platform: macOS
    sources:
      - path: Interviewer
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.zolibrabond.interviewer
        GENERATE_INFOPLIST_FILE: "NO"
        INFOPLIST_FILE: Interviewer/Info.plist
        CODE_SIGN_ENTITLEMENTS: Interviewer/Interviewer.entitlements
  InterviewerTests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - path: InterviewerTests
    dependencies:
      - target: Interviewer
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.zolibrabond.interviewer.tests
        BUNDLE_LOADER: "$(TEST_HOST)"
        TEST_HOST: "$(BUILT_PRODUCTS_DIR)/Interviewer.app/Contents/MacOS/Interviewer"
schemes:
  Interviewer:
    build:
      targets:
        Interviewer: all
    test:
      targets:
        - InterviewerTests
```

- [ ] **Step 2: Write the Info.plist and entitlements**

Create `app/Interviewer/Info.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key>
  <string>Skill Tree Interviewer</string>
  <key>CFBundleName</key>
  <string>Interviewer</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>The interviewer needs your microphone to talk with you during the interview.</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
```

Create `app/Interviewer/Interviewer.entitlements`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key>
  <true/>
  <key>com.apple.security.device.audio-input</key>
  <true/>
  <key>com.apple.security.network.client</key>
  <true/>
  <key>com.apple.security.files.user-selected.read-write</key>
  <true/>
</dict>
</plist>
```

- [ ] **Step 3: Write the app entry point and a smoke test**

Create `app/Interviewer/InterviewerApp.swift`:

```swift
import SwiftUI

@main
struct InterviewerApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Skill Tree Interviewer")
                .frame(minWidth: 900, minHeight: 600)
        }
    }
}
```

Create `app/InterviewerTests/SmokeTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class SmokeTests: XCTestCase {
    func testHostBundleLoads() {
        XCTAssertNotNil(Bundle.main.bundleIdentifier)
    }
}
```

Create `app/.gitignore`:

```
Interviewer.xcodeproj/
*.xcuserstate
build/
DerivedData/
```

- [ ] **Step 4: Generate the project and run the smoke test**

Run:
```bash
cd app && xcodegen generate && \
xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer \
  -destination 'platform=macOS' 2>&1 | tail -20
```
Expected: `xcodegen` reports created project; `xcodebuild` ends with `** TEST SUCCEEDED **`.

> If `xcodebuild` complains about signing, confirm `CODE_SIGN_IDENTITY: "-"` (ad-hoc) is present in `project.yml` and re-run `xcodegen generate`.

- [ ] **Step 5: Commit**

```bash
git add app/project.yml app/Interviewer/InterviewerApp.swift app/Interviewer/Info.plist \
  app/Interviewer/Interviewer.entitlements app/InterviewerTests/SmokeTests.swift app/.gitignore
git commit -m "feat(app): XcodeGen project skeleton with app + test targets"
```

---

## Task 3: `SkillTree` — load, validate slugs, build prompt map

**Files:**
- Create: `app/Interviewer/Model/SkillTree.swift`
- Test: `app/InterviewerTests/SkillTreeTests.swift`
- Test fixture: `app/InterviewerTests/Fixtures/MiniTree.swift`

- [ ] **Step 1: Write the test fixture**

Create `app/InterviewerTests/Fixtures/MiniTree.swift`:

```swift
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
```

- [ ] **Step 2: Write the failing test**

Create `app/InterviewerTests/SkillTreeTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class SkillTreeTests: XCTestCase {
    private func tree() throws -> SkillTree { try SkillTree(data: MiniTree.data) }

    func testValidSlugsIncludeEveryLevel() throws {
        let t = try tree()
        XCTAssertTrue(t.validSlugs.contains("cs"))                    // domain
        XCTAssertTrue(t.validSlugs.contains("cs.algorithms"))         // subdomain
        XCTAssertTrue(t.validSlugs.contains("cs.algorithms.dp"))      // leaf
        XCTAssertFalse(t.validSlugs.contains("cs.nonsense"))
        XCTAssertEqual(t.validSlugs.count, 2 + 3 + 4) // 2 domains + 3 subs + 4 leaves
    }

    func testSubdomainLeavesReturnsLeavesForSubdomainOnly() throws {
        let t = try tree()
        let leaves = try XCTUnwrap(t.subdomainLeaves("cs.algorithms"))
        XCTAssertEqual(leaves.map(\.id), ["cs.algorithms.dp", "cs.algorithms.greedy"])
        XCTAssertNil(t.subdomainLeaves("cs"))                 // domain, not a subdomain
        XCTAssertNil(t.subdomainLeaves("cs.algorithms.dp"))  // leaf, not a subdomain
        XCTAssertNil(t.subdomainLeaves("nope"))
    }

    func testPromptMapListsDomainsAndSubdomains() throws {
        let map = try tree().promptMap()
        XCTAssertTrue(map.contains("# Computer Science (cs)"))
        XCTAssertTrue(map.contains("cs.algorithms — Algorithms"))
        XCTAssertTrue(map.contains("math.analysis — Analysis"))
        XCTAssertFalse(map.contains("cs.algorithms.dp")) // leaves are NOT in the map
    }

    func testLoadBundledSucceedsAndIsLarge() throws {
        let t = try SkillTree.loadBundled()           // reads the app's bundled skilltree.json
        XCTAssertTrue(t.validSlugs.count > 1500)
    }
}
```

- [ ] **Step 3: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'SkillTree' in scope`.

- [ ] **Step 4: Implement `SkillTree`**

Create `app/Interviewer/Model/SkillTree.swift`:

```swift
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
```

- [ ] **Step 5: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **` (all `SkillTreeTests` pass, including `testLoadBundledSucceedsAndIsLarge`).

- [ ] **Step 6: Commit**

```bash
git add app/Interviewer/Model/SkillTree.swift app/InterviewerTests/SkillTreeTests.swift app/InterviewerTests/Fixtures/MiniTree.swift
git commit -m "feat(app): SkillTree loader, slug set, and prompt-map builder"
```

---

## Task 4: `Artifact` — the output model with idempotent updates

**Files:**
- Create: `app/Interviewer/Model/Artifact.swift`
- Test: `app/InterviewerTests/ArtifactTests.swift`

- [ ] **Step 1: Write the failing test**

Create `app/InterviewerTests/ArtifactTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class ArtifactTests: XCTestCase {
    func testSetCompetencyIsIdempotentBySlug() {
        var a = Artifact(createdAt: "2026-06-04T00:00:00Z")
        a.setCompetency(slug: "cs.algorithms", level: .competent, evidence: "first", source: "interview")
        a.setCompetency(slug: "cs.algorithms", level: .not_competent, evidence: "second", source: "interview")
        XCTAssertEqual(a.assessments.count, 1)
        XCTAssertEqual(a.assessments[0].level, .not_competent)
        XCTAssertEqual(a.assessments[0].evidence, "second")
    }

    func testSetInterestIsIdempotentBySlug() {
        var a = Artifact(createdAt: "t")
        a.setInterest(slug: "ai.deep-learning", tier: 1, note: "infra")
        a.setInterest(slug: "ai.deep-learning", tier: 2, note: "later")
        XCTAssertEqual(a.interests.count, 1)
        XCTAssertEqual(a.interests[0].tier, 2)
    }

    func testSetBackgroundOverwrites() {
        var a = Artifact(createdAt: "t")
        a.setBackground(name: "Ada", summary: "EE grad", degrees: ["BS EE"])
        XCTAssertEqual(a.interviewee.name, "Ada")
        XCTAssertEqual(a.interviewee.degrees, ["BS EE"])
    }

    func testToJSONRoundTrips() throws {
        var a = Artifact(createdAt: "2026-06-04T00:00:00Z")
        a.setBackground(name: "Ada", summary: "EE grad", degrees: ["BS EE"])
        a.setCompetency(slug: "phys", level: .presumed, evidence: "BS", source: "degree")
        a.setInterest(slug: "ai", tier: 1, note: "")
        let json = try a.toJSON()
        let back = try JSONDecoder().decode(Artifact.self, from: json.data(using: .utf8)!)
        XCTAssertEqual(back.interviewee.name, "Ada")
        XCTAssertEqual(back.assessments[0].level, .presumed)
        XCTAssertEqual(back.interests[0].slug, "ai")
        XCTAssertEqual(back.version, 1)
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'Artifact' in scope`.

- [ ] **Step 3: Implement `Artifact`**

Create `app/Interviewer/Model/Artifact.swift`:

```swift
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
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add app/Interviewer/Model/Artifact.swift app/InterviewerTests/ArtifactTests.swift
git commit -m "feat(app): Artifact model with idempotent competency/interest updates"
```

---

## Task 5: `ToolDispatcher` — execute tool calls with slug validation

**Files:**
- Create: `app/Interviewer/Model/ToolDispatcher.swift`
- Test: `app/InterviewerTests/ToolDispatcherTests.swift`

- [ ] **Step 1: Write the failing test**

Create `app/InterviewerTests/ToolDispatcherTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class ToolDispatcherTests: XCTestCase {
    private func tree() throws -> SkillTree { try SkillTree(data: MiniTree.data) }

    private func parse(_ s: String) -> [String: Any] {
        try! JSONSerialization.jsonObject(with: s.data(using: .utf8)!) as! [String: Any]
    }

    func testGetSubdomainReturnsLeaves() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "get_subdomain",
            argumentsJSON: #"{"slug":"cs.algorithms"}"#,
            tree: try tree(), artifact: &a)
        let obj = parse(out)
        XCTAssertEqual(obj["ok"] as? Bool, true)
        let leaves = obj["leaves"] as! [[String: Any]]
        XCTAssertEqual(leaves.count, 2)
        XCTAssertEqual(leaves[0]["id"] as? String, "cs.algorithms.dp")
    }

    func testGetSubdomainRejectsNonSubdomain() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "get_subdomain", argumentsJSON: #"{"slug":"cs"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, false)
    }

    func testSetCompetencyValidatesSlugAndMutatesArtifact() throws {
        var a = Artifact(createdAt: "t")
        let ok = ToolDispatcher.dispatch(
            name: "set_competency",
            argumentsJSON: #"{"slug":"cs.algorithms.dp","level":"competent","evidence":"explained it"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(ok)["ok"] as? Bool, true)
        XCTAssertEqual(a.assessments.count, 1)
        XCTAssertEqual(a.assessments[0].source, "interview")

        let bad = ToolDispatcher.dispatch(
            name: "set_competency",
            argumentsJSON: #"{"slug":"cs.bogus","level":"competent","evidence":"x"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(bad)["ok"] as? Bool, false)
        XCTAssertEqual(a.assessments.count, 1) // unchanged
    }

    func testSetCompetencyRejectsBadLevel() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "set_competency",
            argumentsJSON: #"{"slug":"cs","level":"wizard","evidence":"x"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, false)
    }

    func testSetInterestValidatesTier() throws {
        var a = Artifact(createdAt: "t")
        let good = ToolDispatcher.dispatch(
            name: "set_interest", argumentsJSON: #"{"slug":"math","tier":1,"note":"fun"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(good)["ok"] as? Bool, true)
        XCTAssertEqual(a.interests[0].tier, 1)

        let bad = ToolDispatcher.dispatch(
            name: "set_interest", argumentsJSON: #"{"slug":"math","tier":7,"note":"x"}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(bad)["ok"] as? Bool, false)
    }

    func testSetBackground() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "set_background",
            argumentsJSON: #"{"name":"Ada","summary":"EE","degrees":["BS EE"]}"#,
            tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, true)
        XCTAssertEqual(a.interviewee.name, "Ada")
    }

    func testUnknownToolReturnsError() throws {
        var a = Artifact(createdAt: "t")
        let out = ToolDispatcher.dispatch(
            name: "frobnicate", argumentsJSON: "{}", tree: try tree(), artifact: &a)
        XCTAssertEqual(parse(out)["ok"] as? Bool, false)
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'ToolDispatcher' in scope`.

- [ ] **Step 3: Implement `ToolDispatcher`**

Create `app/Interviewer/Model/ToolDispatcher.swift`:

```swift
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
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add app/Interviewer/Model/ToolDispatcher.swift app/InterviewerTests/ToolDispatcherTests.swift
git commit -m "feat(app): tool dispatch with slug + argument validation"
```

---

## Task 6: `SystemPrompt` and tool schema declarations

**Files:**
- Create: `app/Interviewer/Model/SystemPrompt.swift`
- Test: `app/InterviewerTests/SystemPromptTests.swift`

- [ ] **Step 1: Write the failing test**

Create `app/InterviewerTests/SystemPromptTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class SystemPromptTests: XCTestCase {
    func testPromptContainsSkeletonSectionsAndMap() {
        let prompt = SystemPrompt.build(map: "# Computer Science (cs)\n  - cs.algorithms — Algorithms")
        for section in ["Role", "Personality", "Context", "Tools", "Conversation Flow"] {
            XCTAssertTrue(prompt.contains(section), "missing section: \(section)")
        }
        XCTAssertTrue(prompt.contains("cs.algorithms — Algorithms")) // map injected
        XCTAssertTrue(prompt.contains("unintelligible"))             // noisy-audio fallback wording
    }

    func testToolSchemasCoverAllFourTools() {
        let names = SystemPrompt.toolSchemas.compactMap { ($0["name"] as? String) }.sorted()
        XCTAssertEqual(names, ["get_subdomain", "set_background", "set_competency", "set_interest"])
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'SystemPrompt' in scope`.

- [ ] **Step 3: Implement `SystemPrompt`**

Create `app/Interviewer/Model/SystemPrompt.swift`:

```swift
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
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add app/Interviewer/Model/SystemPrompt.swift app/InterviewerTests/SystemPromptTests.swift
git commit -m "feat(app): system prompt builder and tool schemas"
```

---

## Task 7: Realtime event coding (`ServerEvent` parse + `OutgoingEvent` build)

**Files:**
- Create: `app/Interviewer/Net/RealtimeEvents.swift`
- Test: `app/InterviewerTests/RealtimeEventsTests.swift`

- [ ] **Step 1: Write the failing test**

Create `app/InterviewerTests/RealtimeEventsTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class RealtimeEventsTests: XCTestCase {
    private func parse(_ json: String) -> ServerEvent {
        ServerEvent.parse(Data(json.utf8))
    }

    func testParsesFunctionCall() {
        let ev = parse(#"{"type":"response.function_call_arguments.done","call_id":"c1","name":"set_interest","arguments":"{\"slug\":\"ai\"}"}"#)
        guard case let .functionCall(callId, name, args) = ev else { return XCTFail("not a function call") }
        XCTAssertEqual(callId, "c1")
        XCTAssertEqual(name, "set_interest")
        XCTAssertEqual(args, #"{"slug":"ai"}"#)
    }

    func testParsesAudioDeltaAsDecodedBytes() {
        let raw = Data([0x01, 0x02, 0x03, 0x04])
        let b64 = raw.base64EncodedString()
        let ev = parse(#"{"type":"response.audio.delta","delta":"\#(b64)"}"#)
        guard case let .audioDelta(data) = ev else { return XCTFail("not audio") }
        XCTAssertEqual(data, raw)
    }

    func testParsesTranscripts() {
        if case let .assistantTranscriptDelta(t) = parse(#"{"type":"response.audio_transcript.delta","delta":"hel"}"#) {
            XCTAssertEqual(t, "hel")
        } else { XCTFail("assistant delta") }

        if case let .userTranscriptDone(t) = parse(#"{"type":"conversation.item.input_audio_transcription.completed","transcript":"hello there"}"#) {
            XCTAssertEqual(t, "hello there")
        } else { XCTFail("user done") }
    }

    func testParsesError() {
        if case let .error(msg) = parse(#"{"type":"error","error":{"message":"bad session"}}"#) {
            XCTAssertEqual(msg, "bad session")
        } else { XCTFail("error") }
    }

    func testSessionUpdateContainsInstructionsAndTools() throws {
        let data = OutgoingEvent.sessionUpdate(instructions: "PROMPT", voice: "marin",
                                               tools: SystemPrompt.toolSchemas)
        let obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(obj["type"] as? String, "session.update")
        let session = obj["session"] as! [String: Any]
        XCTAssertEqual(session["instructions"] as? String, "PROMPT")
        let tools = session["tools"] as! [[String: Any]]
        XCTAssertEqual(tools.count, 4)
    }

    func testAudioAppendAndFunctionOutputBuild() throws {
        let append = OutgoingEvent.audioAppend(base64: "AAAA")
        let a = try JSONSerialization.jsonObject(with: append) as! [String: Any]
        XCTAssertEqual(a["type"] as? String, "input_audio_buffer.append")
        XCTAssertEqual(a["audio"] as? String, "AAAA")

        let out = OutgoingEvent.functionOutput(callId: "c1", outputJSON: #"{"ok":true}"#)
        let o = try JSONSerialization.jsonObject(with: out) as! [String: Any]
        XCTAssertEqual(o["type"] as? String, "conversation.item.create")
        let item = o["item"] as! [String: Any]
        XCTAssertEqual(item["type"] as? String, "function_call_output")
        XCTAssertEqual(item["call_id"] as? String, "c1")
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'ServerEvent' in scope`.

- [ ] **Step 3: Implement event coding**

Create `app/Interviewer/Net/RealtimeEvents.swift`:

```swift
import Foundation

/// Decoded subset of realtime server events we act on. Anything else maps to .other.
enum ServerEvent {
    case sessionCreated
    case userTranscriptDelta(String)
    case userTranscriptDone(String)
    case assistantTranscriptDelta(String)
    case assistantTranscriptDone(String)
    case audioDelta(Data)
    case functionCall(callId: String, name: String, argumentsJSON: String)
    case responseDone
    case error(String)
    case other(String)

    static func parse(_ data: Data) -> ServerEvent {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = obj["type"] as? String else { return .other("malformed") }

        switch type {
        case "session.created", "session.updated":
            return .sessionCreated
        case "conversation.item.input_audio_transcription.delta":
            return .userTranscriptDelta(obj["delta"] as? String ?? "")
        case "conversation.item.input_audio_transcription.completed":
            return .userTranscriptDone(obj["transcript"] as? String ?? "")
        case "response.audio_transcript.delta":
            return .assistantTranscriptDelta(obj["delta"] as? String ?? "")
        case "response.audio_transcript.done":
            return .assistantTranscriptDone(obj["transcript"] as? String ?? "")
        case "response.audio.delta":
            let b64 = obj["delta"] as? String ?? ""
            return .audioDelta(Data(base64Encoded: b64) ?? Data())
        case "response.function_call_arguments.done":
            return .functionCall(callId: obj["call_id"] as? String ?? "",
                                 name: obj["name"] as? String ?? "",
                                 argumentsJSON: obj["arguments"] as? String ?? "{}")
        case "response.done":
            return .responseDone
        case "error":
            let msg = (obj["error"] as? [String: Any])?["message"] as? String ?? "unknown error"
            return .error(msg)
        default:
            return .other(type)
        }
    }
}

/// Builders for the client→server events we send. Each returns ready-to-send JSON Data.
enum OutgoingEvent {
    static func sessionUpdate(instructions: String, voice: String,
                              tools: [[String: Any]]) -> Data {
        // NOTE: confirm field nesting against the current realtime docs at build time; if the
        // server returns an `error` event on connect, adjust this payload (e.g. audio nesting).
        let session: [String: Any] = [
            "type": "realtime",
            "instructions": instructions,
            "voice": voice,
            "input_audio_format": "pcm16",
            "output_audio_format": "pcm16",
            "turn_detection": ["type": "server_vad"],
            "input_audio_transcription": ["model": "gpt-4o-mini-transcribe"],
            "tools": tools,
            "tool_choice": "auto",
            "reasoning": ["effort": "low"]
        ]
        return encode(["type": "session.update", "session": session])
    }

    static func audioAppend(base64: String) -> Data {
        encode(["type": "input_audio_buffer.append", "audio": base64])
    }

    static func functionOutput(callId: String, outputJSON: String) -> Data {
        encode([
            "type": "conversation.item.create",
            "item": ["type": "function_call_output", "call_id": callId, "output": outputJSON]
        ])
    }

    static func responseCreate() -> Data {
        encode(["type": "response.create"])
    }

    private static func encode(_ dict: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: dict)) ?? Data()
    }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add app/Interviewer/Net/RealtimeEvents.swift app/InterviewerTests/RealtimeEventsTests.swift
git commit -m "feat(app): realtime server-event parsing and outgoing-event builders"
```

---

## Task 8: `KeychainStore` — persist the API key

Keychain round-trips need the signed host app, so this is verified by a host-app test plus manual use.

**Files:**
- Create: `app/Interviewer/Store/KeychainStore.swift`
- Test: `app/InterviewerTests/KeychainStoreTests.swift`

- [ ] **Step 1: Write the failing test**

Create `app/InterviewerTests/KeychainStoreTests.swift`:

```swift
import XCTest
@testable import Interviewer

final class KeychainStoreTests: XCTestCase {
    func testRoundTrip() {
        let store = KeychainStore(account: "unit-test-account")
        store.delete()
        XCTAssertNil(store.read())
        store.save("sk-test-123")
        XCTAssertEqual(store.read(), "sk-test-123")
        store.save("sk-test-456")            // overwrite
        XCTAssertEqual(store.read(), "sk-test-456")
        store.delete()
        XCTAssertNil(store.read())
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'KeychainStore' in scope`.

- [ ] **Step 3: Implement `KeychainStore`**

Create `app/Interviewer/Store/KeychainStore.swift`:

```swift
import Foundation
import Security

/// Stores the OpenAI API key as a generic-password item in the macOS Keychain.
struct KeychainStore {
    let service = "com.zolibrabond.interviewer.openai-key"
    var account = "default"

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ value: String) {
        let data = Data(value.utf8)
        if read() == nil {
            var add = baseQuery
            add[kSecValueData as String] = data
            SecItemAdd(add as CFDictionary, nil)
        } else {
            SecItemUpdate(baseQuery as CFDictionary,
                          [kSecValueData as String: data] as CFDictionary)
        }
    }

    func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **`.

> If this test fails with a `-34018` (missing entitlement) error in the CI/sandbox, it is an environment limitation, not a code bug; verify manually by running the app (Task 12) and confirming the key persists across launches.

- [ ] **Step 5: Commit**

```bash
git add app/Interviewer/Store/KeychainStore.swift app/InterviewerTests/KeychainStoreTests.swift
git commit -m "feat(app): Keychain store for the OpenAI API key"
```

---

## Task 9: `AudioEngine` — mic capture + playback (manual verification)

I/O-bound; built complete and verified by running the app. No unit test.

**Files:**
- Create: `app/Interviewer/Audio/AudioEngine.swift`

- [ ] **Step 1: Implement `AudioEngine`**

Create `app/Interviewer/Audio/AudioEngine.swift`:

```swift
import Foundation
import AVFoundation

/// Captures microphone audio as 24 kHz mono PCM16 (base64 chunks via onAudioChunk) and plays
/// back 24 kHz mono PCM16 audio deltas. All Apple frameworks; no third-party code.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                             sampleRate: 24_000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?

    /// Called on a background thread with base64-encoded 24 kHz mono PCM16 mic frames.
    var onAudioChunk: ((String) -> Void)?
    /// Called when local playback starts/stops (for barge-in coordination + UI).
    var onPlaybackActiveChanged: ((Bool) -> Void)?

    private(set) var isRunning = false

    func start() throws {
        guard !isRunning else { return }
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        converter = AVAudioConverter(from: inputFormat, to: targetFormat)

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: targetFormat)

        input.installTap(onBus: 0, bufferSize: 2_048, format: inputFormat) { [weak self] buffer, _ in
            self?.handleMicBuffer(buffer)
        }

        engine.prepare()
        try engine.start()
        player.play()
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        isRunning = false
    }

    /// Drop any queued playback (used on barge-in when the user starts speaking).
    func interruptPlayback() {
        player.stop()
        player.play()
        onPlaybackActiveChanged?(false)
    }

    func enqueuePlayback(pcm16: Data) {
        guard let buffer = Self.buffer(from: pcm16, format: targetFormat) else { return }
        onPlaybackActiveChanged?(true)
        player.scheduleBuffer(buffer) { [weak self] in
            // Approximate end-of-playback signal; fine for UI/barge-in purposes.
            self?.onPlaybackActiveChanged?(false)
        }
    }

    // MARK: - Mic conversion

    private func handleMicBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0,
              let channel = out.int16ChannelData else { return }

        let byteCount = Int(out.frameLength) * MemoryLayout<Int16>.size
        let data = Data(bytes: channel[0], count: byteCount)
        onAudioChunk?(data.base64EncodedString())
    }

    private static func buffer(from pcm16: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(pcm16.count / MemoryLayout<Int16>.size)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.int16ChannelData else { return nil }
        buffer.frameLength = frameCount
        pcm16.withUnsafeBytes { raw in
            channel[0].update(from: raw.bindMemory(to: Int16.self).baseAddress!, count: Int(frameCount))
        }
        return buffer
    }
}
```

- [ ] **Step 2: Build to verify it compiles**

Run: `cd app && xcodebuild build -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -15`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add app/Interviewer/Audio/AudioEngine.swift
git commit -m "feat(app): AVAudioEngine mic capture + playback at 24kHz PCM16"
```

---

## Task 10: `RealtimeClient` — WebSocket transport (manual verification)

**Files:**
- Create: `app/Interviewer/Net/RealtimeClient.swift`

- [ ] **Step 1: Implement `RealtimeClient`**

Create `app/Interviewer/Net/RealtimeClient.swift`:

```swift
import Foundation

/// WebSocket client for the OpenAI realtime API. Sends OutgoingEvent payloads and emits parsed
/// ServerEvents. Native apps authenticate with the key directly — no ephemeral token needed.
final class RealtimeClient: NSObject {
    static let model = "gpt-realtime-2"

    private var task: URLSessionWebSocketTask?
    private lazy var session = URLSession(configuration: .default,
                                          delegate: self, delegateQueue: nil)
    private let apiKey: String

    var onEvent: ((ServerEvent) -> Void)?
    var onConnected: (() -> Void)?
    var onDisconnected: ((Error?) -> Void)?

    init(apiKey: String) { self.apiKey = apiKey }

    func connect() {
        var req = URLRequest(url: URL(string:
            "wss://api.openai.com/v1/realtime?model=\(Self.model)")!)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        // If the server rejects the connection citing a beta header, uncomment:
        // req.setValue("realtime=v1", forHTTPHeaderField: "OpenAI-Beta")
        let task = session.webSocketTask(with: req)
        self.task = task
        task.resume()
        receiveLoop()
    }

    func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    func send(_ data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(text)) { error in
            if let error { print("realtime send error: \(error)") }
        }
    }

    private func receiveLoop() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.onDisconnected?(error)
                return
            case .success(let message):
                switch message {
                case .string(let text):
                    self.onEvent?(ServerEvent.parse(Data(text.utf8)))
                case .data(let data):
                    self.onEvent?(ServerEvent.parse(data))
                @unknown default:
                    break
                }
                self.receiveLoop()
            }
        }
    }
}

extension RealtimeClient: URLSessionWebSocketDelegate {
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didOpenWithProtocol proto: String?) {
        onConnected?()
    }
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith code: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        onDisconnected?(nil)
    }
}
```

- [ ] **Step 2: Build to verify it compiles**

Run: `cd app && xcodebuild build -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -15`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add app/Interviewer/Net/RealtimeClient.swift
git commit -m "feat(app): WebSocket realtime client"
```

---

## Task 11: `InterviewModel` — orchestrator

Wires client ⇄ audio ⇄ tools ⇄ artifact and publishes UI state. The tool-handling path is unit-tested with an injected tree + artifact; the rest is verified end-to-end in Task 12.

**Files:**
- Create: `app/Interviewer/State/InterviewModel.swift`
- Test: `app/InterviewerTests/InterviewModelTests.swift`

- [ ] **Step 1: Write the failing test**

Create `app/InterviewerTests/InterviewModelTests.swift`:

```swift
import XCTest
@testable import Interviewer

@MainActor
final class InterviewModelTests: XCTestCase {
    func testHandleFunctionCallMutatesArtifactAndReturnsOutput() throws {
        let model = InterviewModel()
        model.tree = try SkillTree(data: MiniTree.data)

        let output = model.handleFunctionCallForTesting(
            name: "set_interest",
            argumentsJSON: #"{"slug":"cs.algorithms","tier":1,"note":"loves DP"}"#)

        let obj = try JSONSerialization.jsonObject(with: Data(output.utf8)) as! [String: Any]
        XCTAssertEqual(obj["ok"] as? Bool, true)
        XCTAssertEqual(model.artifact.interests.first?.slug, "cs.algorithms")
    }

    func testTranscriptAppendsTurns() {
        let model = InterviewModel()
        model.appendUserTranscriptForTesting("hello")
        model.appendAssistantTranscriptForTesting("hi there")
        XCTAssertEqual(model.transcript.count, 2)
        XCTAssertEqual(model.transcript[0].role, .user)
        XCTAssertEqual(model.transcript[1].role, .assistant)
    }
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: FAIL — `cannot find 'InterviewModel' in scope`.

- [ ] **Step 3: Implement `InterviewModel`**

Create `app/Interviewer/State/InterviewModel.swift`:

```swift
import Foundation
import SwiftUI

struct TranscriptTurn: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

enum ConnectionState: Equatable { case idle, connecting, live, error(String) }

@MainActor
final class InterviewModel: ObservableObject {
    @Published var transcript: [TranscriptTurn] = []
    @Published var connection: ConnectionState = .idle
    @Published var artifact = Artifact(createdAt: ISO8601DateFormatter().string(from: Date()))
    @Published var inputLevel: Float = 0

    var tree: SkillTree?
    private let keychain = KeychainStore()
    private var client: RealtimeClient?
    private let audio = AudioEngine()
    private var voice = "marin"

    // MARK: API key

    var apiKey: String {
        get { keychain.read() ?? "" }
        set { newValue.isEmpty ? keychain.delete() : keychain.save(newValue) }
    }

    func setVoice(_ v: String) { voice = v }

    // MARK: Lifecycle

    func start() {
        guard connection == .idle || isErrorState else { return }
        let key = keychain.read() ?? ""
        guard !key.isEmpty else { connection = .error("Paste your OpenAI API key in Settings."); return }
        do {
            if tree == nil { tree = try SkillTree.loadBundled() }
        } catch {
            connection = .error("Skill tree resource missing."); return
        }
        connection = .connecting

        let client = RealtimeClient(apiKey: key)
        self.client = client
        wire(client)
        client.connect()
    }

    func stop() {
        audio.stop()
        client?.disconnect()
        client = nil
        connection = .idle
    }

    private var isErrorState: Bool { if case .error = connection { return true }; return false }

    // MARK: Wiring

    private func wire(_ client: RealtimeClient) {
        client.onConnected = { [weak self] in
            Task { @MainActor in self?.onConnected() }
        }
        client.onDisconnected = { [weak self] error in
            Task { @MainActor in
                self?.connection = error == nil ? .idle : .error(error!.localizedDescription)
                self?.audio.stop()
            }
        }
        client.onEvent = { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        audio.onAudioChunk = { [weak self] b64 in
            self?.client?.send(OutgoingEvent.audioAppend(base64: b64))
        }
    }

    private func onConnected() {
        guard let tree else { return }
        let prompt = SystemPrompt.build(map: tree.promptMap())
        client?.send(OutgoingEvent.sessionUpdate(instructions: prompt, voice: voice,
                                                 tools: SystemPrompt.toolSchemas))
        do { try audio.start() } catch {
            connection = .error("Microphone unavailable: \(error.localizedDescription)"); return
        }
        connection = .live
    }

    // MARK: Event handling

    private func handle(_ event: ServerEvent) {
        switch event {
        case .userTranscriptDelta(let t): appendUser(t)
        case .userTranscriptDone(let t): if !t.isEmpty { replaceLastUser(t) }
        case .assistantTranscriptDelta(let t): appendAssistant(t)
        case .assistantTranscriptDone: break
        case .audioDelta(let pcm): audio.enqueuePlayback(pcm16: pcm)
        case .functionCall(let callId, let name, let args):
            let output = handleFunctionCall(name: name, argumentsJSON: args)
            client?.send(OutgoingEvent.functionOutput(callId: callId, outputJSON: output))
            client?.send(OutgoingEvent.responseCreate())
        case .error(let msg): connection = .error(msg)
        case .sessionCreated, .responseDone, .other: break
        }
    }

    private func handleFunctionCall(name: String, argumentsJSON: String) -> String {
        guard let tree else { return #"{"ok":false,"error":"tree not loaded"}"# }
        return ToolDispatcher.dispatch(name: name, argumentsJSON: argumentsJSON,
                                       tree: tree, artifact: &artifact)
    }

    // MARK: Transcript helpers (append into the current turn, or start a new one)

    private func appendUser(_ text: String) {
        if let last = transcript.last, last.role == .user {
            transcript[transcript.count - 1].text += text
        } else {
            transcript.append(TranscriptTurn(role: .user, text: text))
        }
    }
    private func replaceLastUser(_ text: String) {
        if let last = transcript.last, last.role == .user {
            transcript[transcript.count - 1].text = text
        } else {
            transcript.append(TranscriptTurn(role: .user, text: text))
        }
    }
    private func appendAssistant(_ text: String) {
        if let last = transcript.last, last.role == .assistant {
            transcript[transcript.count - 1].text += text
        } else {
            transcript.append(TranscriptTurn(role: .assistant, text: text))
        }
    }

    // MARK: Export

    func artifactJSON() -> String { (try? artifact.toJSON()) ?? "{}" }

    // MARK: Test seams
    #if DEBUG
    func handleFunctionCallForTesting(name: String, argumentsJSON: String) -> String {
        handleFunctionCall(name: name, argumentsJSON: argumentsJSON)
    }
    func appendUserTranscriptForTesting(_ t: String) { transcript.append(TranscriptTurn(role: .user, text: t)) }
    func appendAssistantTranscriptForTesting(_ t: String) { transcript.append(TranscriptTurn(role: .assistant, text: t)) }
    #endif
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20`
Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add app/Interviewer/State/InterviewModel.swift app/InterviewerTests/InterviewModelTests.swift
git commit -m "feat(app): InterviewModel orchestrator wiring client/audio/tools/artifact"
```

---

## Task 12: SwiftUI views + wire up the app

**Files:**
- Create: `app/Interviewer/UI/ContentView.swift`
- Create: `app/Interviewer/UI/TranscriptView.swift`
- Create: `app/Interviewer/UI/SkillMapView.swift`
- Create: `app/Interviewer/UI/SettingsView.swift`
- Modify: `app/Interviewer/InterviewerApp.swift`

- [ ] **Step 1: Implement the transcript view**

Create `app/Interviewer/UI/TranscriptView.swift`:

```swift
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
```

- [ ] **Step 2: Implement the skill-map view**

Create `app/Interviewer/UI/SkillMapView.swift`:

```swift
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
```

- [ ] **Step 3: Implement the settings view**

Create `app/Interviewer/UI/SettingsView.swift`:

```swift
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
```

- [ ] **Step 4: Implement the main content view**

Create `app/Interviewer/UI/ContentView.swift`:

```swift
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model = InterviewModel()
    @State private var showSettings = false

    var body: some View {
        HSplitView {
            TranscriptView(turns: model.transcript)
                .frame(minWidth: 380)
            SkillMapView(artifact: model.artifact)
                .frame(minWidth: 320)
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
```

- [ ] **Step 5: Wire ContentView into the app entry**

Replace the body of `app/Interviewer/InterviewerApp.swift`:

```swift
import SwiftUI

@main
struct InterviewerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentMinSize)
    }
}
```

- [ ] **Step 6: Regenerate, build, and run the full test suite**

Run:
```bash
cd app && xcodegen generate && \
xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer -destination 'platform=macOS' 2>&1 | tail -20
```
Expected: `** TEST SUCCEEDED **` (all tests across Tasks 3–11 still pass; UI compiles).

- [ ] **Step 7: Commit**

```bash
git add app/Interviewer/UI app/Interviewer/InterviewerApp.swift
git commit -m "feat(app): SwiftUI UI (transcript, skill map, settings) wired to the model"
```

---

## Task 13: End-to-end manual verification + README

**Files:**
- Create: `app/README.md`

- [ ] **Step 1: Build a runnable app and launch it**

Run:
```bash
cd app && xcodebuild build -project Interviewer.xcodeproj -scheme Interviewer \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath build 2>&1 | tail -5
open build/Build/Products/Debug/Interviewer.app
```
Expected: `** BUILD SUCCEEDED **` and the app window opens with an empty transcript (left) and skill map (right).

- [ ] **Step 2: Manual end-to-end checklist**

Verify each (this is the acceptance test for the I/O layer that has no unit tests):
- Open Settings (gear), paste a real OpenAI key, pick a voice, Save. Quit and relaunch → key persists (Keychain works).
- Click Start → status goes Connecting… → Live; macOS prompts for microphone permission the first time (grant it).
- Speak: your words appear under "Interviewee"; the interviewer replies in voice and its text appears under "Interviewer".
- During the chat, confirm entries appear under "Competencies" and "Interests" as the model calls tools (color dots + tiers).
- Interrupt the interviewer mid-sentence by speaking → its playback stops (barge-in).
- Click Copy JSON → paste elsewhere → valid artifact JSON. Click Save… → choose a file → it writes.
- Click Stop → status returns to Idle.

- [ ] **Step 3: Write the README**

Create `app/README.md`:

```markdown
# Skill Tree Interviewer (macOS)

A self-contained macOS voice app that interviews someone with OpenAI's `gpt-realtime-2`
model and produces a JSON artifact mapping their competencies and growth interests onto
the skill tree. Design: `../docs/plans/2026-06-04-interviewer-app-design.md`.

The app makes exactly one network connection — to `api.openai.com` — and writes to disk
only when you choose a file via Save…. Your API key is stored in the macOS Keychain.

## Build

Prerequisites: Xcode + command-line tools, `brew install xcodegen`, Node ≥20.

```bash
npm run build-app-tree          # from repo root: regenerate the bundled skilltree.json
cd app && xcodegen generate     # generate Interviewer.xcodeproj from project.yml
xcodebuild build -project Interviewer.xcodeproj -scheme Interviewer \
  -configuration Debug -destination 'platform=macOS' -derivedDataPath build
open build/Build/Products/Debug/Interviewer.app
```

## Test

```bash
cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer \
  -destination 'platform=macOS'
```

## Use

1. Open Settings (gear icon), paste your OpenAI API key, pick a voice, Save.
2. Click Start and grant microphone access.
3. Talk. Watch the transcript and skill map fill in.
4. Copy JSON or Save… to export the artifact.

## Distribution

This build is ad-hoc signed only (not Developer-ID signed or notarized). On another Mac,
the first launch needs right-click → Open to bypass Gatekeeper. Developer-ID signing +
notarization is a later packaging step.
```

- [ ] **Step 4: Commit**

```bash
git add app/README.md
git commit -m "docs(app): README with build, test, and usage instructions"
```

---

## Self-review notes (for the implementer)

- **Spec coverage:** WebSocket transport to `gpt-realtime-2` (Tasks 7, 10); PCM16/24 kHz audio + barge-in (Task 9); 4 tools with slug validation (Tasks 5, 6); 4 competency levels + 2 interest tiers + idempotent updates (Task 4); domain→subdomain map in prompt, leaves fetched on demand (Tasks 3, 6); bundled read-only tree (Task 1); Keychain key storage (Task 8); live transcript + live skill map (Task 12); Copy/Save export, no silent disk writes (Task 12); sandbox entitlements, ad-hoc signing (Task 2); OpenAI-only network (Tasks 2, 10). All design sections map to a task.
- **One genuine API-version risk:** the exact `session.update` field nesting (flat `input_audio_format` vs nested `session.audio.*`) and the transcription model name can drift. The connect path surfaces server `error` events into the UI (Task 11 → `.error`), so a schema mismatch shows immediately during Task 13, Step 2; adjust `OutgoingEvent.sessionUpdate` if needed. This is the only spot expected to need live-doc confirmation.
- **No placeholders:** every code step is complete and copy-pasteable; every test asserts concrete behavior.
