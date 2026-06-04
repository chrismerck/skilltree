import { isValidId, idDepth, parentId } from './ids.js';

const LEVELS = new Set(['foundational', 'intermediate', 'advanced', 'expert']);
const inRange = (n, lo, hi) => n >= lo && n <= hi;

// loaded = { tree, nodes, duplicates }. opts.seed (optional) enables anchor-text coverage.
// Returns { errors: string[], warnings: string[] }.
export function validateTree(loaded, opts = {}) {
  const { tree, nodes, duplicates = [] } = loaded;
  const errors = [];
  const warnings = [];
  const err = (m) => errors.push(m);
  const warn = (m) => warnings.push(m);

  for (const id of duplicates) err(`duplicate id: ${id}`);
  if (!inRange(tree.domains.length, 8, 16)) warn(`domain count ${tree.domains.length} outside 8–16`);

  for (const [id] of nodes) if (!isValidId(id)) err(`malformed id: ${id}`);

  for (const domain of tree.domains) {
    if (idDepth(domain.id) !== 1) err(`domain id not depth 1: ${domain.id}`);
    const subs = domain._subdomains ?? [];
    if (!inRange(subs.length, 8, 13)) warn(`domain ${domain.id}: ${subs.length} subdomains (outside 8–13)`);

    for (const sub of subs) {
      if (parentId(sub.id) !== domain.id) err(`subdomain ${sub.id}: not under domain ${domain.id}`);
      const slugs = new Set();
      for (const s of sub.sources ?? []) {
        if (slugs.has(s.slug)) err(`subdomain ${sub.id}: duplicate source slug ${s.slug}`);
        slugs.add(s.slug);
      }
      const skills = sub.skills ?? [];
      if (!inRange(skills.length, 8, 13)) warn(`subdomain ${sub.id}: ${skills.length} skills (outside 8–13)`);
      for (const sk of skills) {
        if (!LEVELS.has(sk.level)) err(`skill ${sk.id}: invalid level "${sk.level}"`);
        if (parentId(sk.id) !== sub.id) err(`skill ${sk.id}: id not under subdomain ${sub.id}`);
        for (const slug of sk.readings ?? []) {
          if (!slugs.has(slug)) err(`skill ${sk.id}: reading "${slug}" not in subdomain sources`);
        }
        for (const pre of sk.prerequisites ?? []) {
          if (!nodes.has(pre)) err(`skill ${sk.id}: prerequisite "${pre}" does not resolve`);
        }
      }
    }
  }

  // Acyclicity over the prerequisite graph; subdomain pointers expand to their skills.
  const skillIds = [...nodes].filter(([, n]) => n.kind === 'skill').map(([id]) => id);
  const expand = (pre) => {
    const n = nodes.get(pre);
    if (!n) return [];
    if (n.kind === 'skill') return [pre];
    if (n.kind === 'subdomain') return (n.skills ?? []).map(s => s.id);
    return [];
  };
  const edges = new Map();
  for (const id of skillIds) {
    const outs = [];
    for (const pre of nodes.get(id).prerequisites ?? []) outs.push(...expand(pre));
    edges.set(id, outs);
  }
  const color = new Map(skillIds.map(id => [id, 0])); // 0 white, 1 gray, 2 black
  const stack = [];
  let cycle = null;
  const visit = (u) => {
    color.set(u, 1); stack.push(u);
    for (const v of edges.get(u) ?? []) {
      if (!color.has(v)) continue;
      if (color.get(v) === 1) { cycle = [...stack, v]; return true; }
      if (color.get(v) === 0 && visit(v)) return true;
    }
    stack.pop(); color.set(u, 2); return false;
  };
  for (const id of skillIds) { if (color.get(id) === 0 && visit(id)) break; }
  if (cycle) err(`prerequisite cycle: ${cycle.join(' -> ')}`);

  // Optional: every seeded anchor-text slug must appear in some subdomain's sources within its domain.
  if (opts.seed) {
    for (const d of opts.seed.domains ?? []) {
      const domain = tree.domains.find(x => x.id === d.id);
      if (!domain) continue;
      const present = new Set((domain._subdomains ?? []).flatMap(s => (s.sources ?? []).map(x => x.slug)));
      for (const a of d.anchorTexts ?? []) {
        if (!present.has(a.slug)) err(`domain ${d.id}: anchor text "${a.slug}" not found in any subdomain sources`);
      }
    }
  }

  return { errors, warnings };
}
