export const meta = {
  name: 'skill-tree-structure',
  description: 'Pass 1: expand each domain into curriculum-grounded subdomains, then Gate 1 structure audit',
  phases: [
    { title: 'Pass 1: subdomains' },
    { title: 'Gate 1: structure audit' }
  ]
}

const data = typeof args === 'string' ? JSON.parse(args) : args
const { domains, templates, schemas } = data
// Optional: regenerate only a subset of domains (by id), but keep ALL domains as
// boundary context. When set, skip the whole-tree Gate 1 audit (already have one).
const targets = Array.isArray(data.targets) ? data.targets : null
const toBuild = targets ? domains.filter(d => targets.includes(d.id)) : domains
const interpolate = (tpl, vars) =>
  Object.entries(vars).reduce((s, [k, v]) => s.split(`{{${k}}}`).join(v ?? ''), tpl)

const domainsList = domains.map(d => `- ${d.id} — ${d.name}: ${d.description}`).join('\n')
const fmtHints = d => (d.hints && d.hints.length) ? d.hints.join(' ') : '(none — use your judgment)'
const fmtAnchors = d => (d.anchorTexts && d.anchorTexts.length)
  ? d.anchorTexts.map(a => `${a.slug}: ${a.title}${a.authors ? ' — ' + a.authors : ''} (${a.type}${a.url ? ', ' + a.url : ''})`).join('; ')
  : '(none)'

phase('Pass 1: subdomains')
const skeleton = (await parallel(toBuild.map(d => () =>
  agent(interpolate(templates.pass1, {
    ALL_DOMAINS_LIST: domainsList,
    TARGET_DOMAIN_ID: d.id,
    TARGET_DOMAIN_NAME: d.name,
    TARGET_DOMAIN_DESCRIPTION: d.description,
    DOMAIN_HINTS: fmtHints(d),
    DOMAIN_ANCHOR_TEXTS: fmtAnchors(d),
    DOMAIN_INDEX_PATH: `${d.id}/index.json`
  }), { schema: schemas.pass1, label: `pass1:${d.id}`, phase: 'Pass 1: subdomains' })
))).filter(Boolean)

log(`Pass 1 produced ${skeleton.length}/${toBuild.length} domain breakdowns`)

let audit = []
if (!targets) {
  phase('Gate 1: structure audit')
  const skeletonDigest = skeleton.map(dom =>
    `# ${dom.id} (${dom.name})\n` +
    (dom.children || []).map(s => `  - ${s.id} — ${s.name}: ${s.description}` +
      (s.sources && s.sources.length ? `  [sources: ${s.sources.map(x => x.slug).join(', ')}]` : '')).join('\n')
  ).join('\n\n')

  audit = (await parallel([1, 2].map(i => () =>
    agent(interpolate(templates.audit, { SKELETON: skeletonDigest }),
      { schema: schemas.audit, label: `gate1:reviewer-${i}`, phase: 'Gate 1: structure audit' })
  ))).filter(Boolean)
}

return { skeleton, audit }
