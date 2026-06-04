// Canonical prompt templates + output schemas for the authoring workflow.
// The Workflow script receives these via `args` (it cannot import modules), so this
// module is the single tested source of truth; bin/print-build-args.js ships it to the run.

export function interpolate(tpl, vars) {
  return Object.entries(vars).reduce((s, [k, v]) => s.split(`{{${k}}}`).join(v ?? ''), tpl);
}

const SOURCE_SCHEMA = {
  type: 'object',
  required: ['slug', 'title', 'type', 'url'],
  properties: {
    slug: { type: 'string' },
    title: { type: 'string' },
    authors: { type: 'string' },
    type: { type: 'string', enum: ['book', 'paper', 'docs', 'lectures', 'course'] },
    url: { type: 'string' }
  }
};

export const SCHEMAS = {
  pass1: {
    type: 'object',
    required: ['id', 'name', 'description', 'children'],
    properties: {
      id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
      _sources: { type: 'array', items: { type: 'string' } },
      children: {
        type: 'array',
        items: {
          type: 'object',
          required: ['id', 'name', 'description', 'sources'],
          properties: {
            id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
            sources: { type: 'array', items: SOURCE_SCHEMA }
          }
        }
      }
    }
  },
  pass2: {
    type: 'object',
    required: ['id', 'name', 'description', 'sources', 'skills'],
    properties: {
      id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
      sources: { type: 'array', items: SOURCE_SCHEMA },
      skills: {
        type: 'array',
        items: {
          type: 'object',
          required: ['id', 'name', 'description', 'level', 'prerequisites', 'readings'],
          properties: {
            id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
            level: { type: 'string', enum: ['foundational', 'intermediate', 'advanced', 'expert'] },
            prerequisites: { type: 'array', items: { type: 'string' } },
            readings: { type: 'array', items: { type: 'string' } }
          }
        }
      }
    }
  },
  review: {
    type: 'object',
    required: ['verdict', 'findings'],
    properties: {
      verdict: { type: 'string', enum: ['pass', 'revise'] },
      findings: {
        type: 'array',
        items: {
          type: 'object',
          required: ['severity', 'topic', 'message'],
          properties: { severity: { type: 'string' }, topic: { type: 'string' }, message: { type: 'string' } }
        }
      }
    }
  },
  audit: {
    type: 'object',
    required: ['findings'],
    properties: {
      findings: {
        type: 'array',
        items: {
          type: 'object',
          required: ['severity', 'domain', 'issue', 'suggestion'],
          properties: {
            severity: { type: 'string' }, domain: { type: 'string' },
            issue: { type: 'string' }, suggestion: { type: 'string' }
          }
        }
      }
    }
  },
  critic: {
    type: 'object',
    required: ['findings'],
    properties: {
      findings: {
        type: 'array',
        items: {
          type: 'object',
          required: ['severity', 'area', 'issue'],
          properties: { severity: { type: 'string' }, area: { type: 'string' }, issue: { type: 'string' } }
        }
      }
    }
  }
};

export const TEMPLATES = {
  pass1: `You are authoring one level of a hierarchical professional-development "skill tree" for a technology company spanning both hardware and software. The tree has EXACTLY 3 levels — DOMAIN -> SUBDOMAIN -> SKILL — each branching about 10 ways.

PROJECT INTENT: Map the domains of expertise a tech company needs, grounded in the curricula of reputable university programs and the practical systems work done in industry. It serves as a map for professional development.

THE TOP-LEVEL DOMAINS (context so you understand boundaries and do NOT stray into a sibling domain's territory):
{{ALL_DOMAINS_LIST}}

YOUR TASK: Produce the SUBDOMAIN breakdown for the domain **{{TARGET_DOMAIN_NAME}}** (id: \`{{TARGET_DOMAIN_ID}}\`). Description: {{TARGET_DOMAIN_DESCRIPTION}}

MUST-COVER (ensure your breakdown gives a clear home to each of these): {{DOMAIN_HINTS}}

ANCHOR TEXTS (canonical works that MUST appear in the appropriate subdomain's foundational \`sources\` — place each in the best-fitting subdomain, creating one if your breakdown lacks it, and reuse the given slug verbatim): {{DOMAIN_ANCHOR_TEXTS}}

- Output about 10 subdomains (8-12 acceptable) that cleanly partition this domain, following how reputable university programs structure their undergraduate and early-graduate curriculum.
- BEFORE writing, RESEARCH with web search: consult 2-4 real university curricula/course catalogs AND standard textbook tables of contents. Favor reputable programs (MIT, Stanford, CMU, Cambridge, Berkeley). Actually perform the searches; do not rely on memory alone.
- Avoid overlap with the OTHER domains (their scopes are listed above).
- Order subdomains in a sensible curriculum progression (foundational first).

For each subdomain provide: id (\`{{TARGET_DOMAIN_ID}}.<kebab-slug>\`), name, description (1-2 sentences), and a draft \`sources\` list — the FOUNDATIONAL/AUTHORITATIVE works (canonical textbooks; or where no canonical book exists, the authoritative documentation, lecture series, or papers). Each source: { slug (short, unique within the subdomain), title, authors (if any), type (book|paper|docs|lectures|course), url }. List 2-5 genuinely authoritative works. Include the ANCHOR TEXTS in the right subdomain, reusing their slugs.

FILE OUTPUT: Using the Write tool, write the domain index file to \`{{DOMAIN_INDEX_PATH}}\` as JSON: { "id", "name", "description", "children": [ordered subdomain ids], "_sources": [URL strings of curricula consulted] }.

Then RETURN as your structured output: { id, name, description, _sources, children: [ { id, name, description, sources } ] } — the full subdomain stubs WITH their draft sources.`,

  pass2: `You are authoring the LEAF level of a hierarchical professional-development "skill tree" for a technology company spanning hardware and software. The tree has EXACTLY 3 levels — DOMAIN -> SUBDOMAIN -> SKILL. You are filling in the ~10 SKILLS for ONE subdomain.

PROJECT INTENT: Map the domains of expertise a tech company needs, grounded in reputable university curricula and real industry practice.

=== ANCESTOR & SIBLING CONTEXT ===
TOP-LEVEL DOMAINS (great-uncles): {{ALL_DOMAINS_SHORT}}

PARENT DOMAIN — \`{{PARENT_DOMAIN_ID}}\` ({{PARENT_DOMAIN_NAME}}): {{PARENT_DOMAIN_DESCRIPTION}}

SIBLING SUBDOMAINS within \`{{PARENT_DOMAIN_ID}}\` (uncles — do NOT duplicate their material; point cross-subdomain prerequisites at them):
{{SIBLING_SUBDOMAINS_LIST}}

=== YOUR TARGET SUBDOMAIN ===
id: \`{{TARGET_SUBDOMAIN_ID}}\`
name: {{TARGET_SUBDOMAIN_NAME}}
description: {{TARGET_SUBDOMAIN_DESCRIPTION}}
DRAFT FOUNDATIONAL SOURCES (compiled by Pass 1 — treat as the canon; cite them from your skills, and refine/extend only if a genuinely authoritative work is missing):
{{SUBDOMAIN_SOURCES}}

=== YOUR TASK ===
Produce about 10 SKILLS (8-12 acceptable) following how a rigorous university sequence and standard texts organize this subdomain.
- BEFORE writing, RESEARCH with web search: consult a real syllabus or two AND a standard source's table of contents. Do not rely on memory alone.
- Each skill: id (\`{{TARGET_SUBDOMAIN_ID}}.<kebab-slug>\`), name, description (1-2 sentences: what the learner can do), level (EXACTLY one of "foundational"|"intermediate"|"advanced"|"expert"), prerequisites (array of skill ids: reference skills in THIS subdomain by full id; for outside deps reference a sibling subdomain id; [] if none), readings (array of source slugs from this subdomain's \`sources\`; >=1 for any non-trivial skill).
- You MAY add new sources to \`sources\` (additional readings, same shape) and cite them, but preserve the Pass 1 foundational canon.
- Order skills in curriculum progression (foundational first).
{{REVIEW_FINDINGS}}

FILE OUTPUT: Using the Write tool, write the complete subdomain file to \`{{SUBDOMAIN_PATH}}\` as JSON: { "id", "name", "description", "sources": [...], "skills": [...] }.

Then RETURN that same object as your structured output.`,

  review: `You are an adversarial reviewer for a curriculum-grounded skill tree. Review ONE subdomain's authored skills.

SIBLING SUBDOMAINS (material owned elsewhere — flag duplication):
{{SIBLING_SUBDOMAINS_LIST}}

SUBDOMAIN UNDER REVIEW: \`{{TARGET_SUBDOMAIN_ID}}\`
AUTHORED OUTPUT (JSON):
{{AUTHORED_JSON}}

Check and report problems for each of:
1. Curriculum fidelity — do these ~10 skills match how a rigorous course/text covers this subdomain? Missing core topics or non-standard inclusions?
2. Sibling overlap — does any skill duplicate a sibling subdomain's material?
3. Schema & ids — well-formed dotted kebab ids under the subdomain; valid level enum; count in 8-13.
4. Prerequisites — well-formed; intra-subdomain refs resolve; cross-subdomain refs point at a real sibling/domain id; no obvious cycle.
5. Leveling — level tags reasonable and roughly monotonic with prerequisite depth.
6. Readings & sources — every non-trivial skill cites >=1 readings slug resolving to this subdomain's sources; foundational sources genuinely authoritative.

Return verdict ("pass"|"revise") and specific, actionable findings. Default to "revise" if any core topic is missing or any overlap/id problem exists.`,

  audit: `You are auditing the STRUCTURE of a curriculum-grounded skill tree after its domain->subdomain breakdown (before leaf skills are authored). Here is the whole skeleton:

{{SKELETON}}

Audit the WHOLE skeleton for: coverage gaps; cross-domain overlap/duplication; balance (target ~10 subdomains per domain, range 8-13); id/naming hygiene; curriculum fidelity vs reputable programs; and whether seeded anchor texts are housed in sensible subdomains.

Return findings, each with severity (info|warn|error), the domain concerned, the issue, and a concrete suggestion (add/remove/rename/move a subdomain).`,

  critic: `You are the completeness critic for a finished curriculum-grounded skill tree. Here is a digest of the built tree (subdomains, skill counts, review verdicts):

{{TREE_DIGEST}}

Identify what is missing or wrong at the whole-tree level: thin subdomains, miscategorized areas, missing cross-cutting skills, prerequisite-graph gaps, and any subdomain whose review verdict indicates remaining problems. Return findings with severity (info|warn|error), the area, and the issue.`
};
