export const meta = {
  name: 'skill-tree-leaves',
  description: 'Pass 2: expand each subdomain into curriculum-grounded skills, Gate 2 review (+1 regen), Gate 3 completeness critic',
  phases: [
    { title: 'Pass 2 + Gate 2' },
    { title: 'Gate 3: completeness' }
  ]
}

const data = typeof args === 'string' ? JSON.parse(args) : args
const { skeleton, templates, schemas } = data
const interpolate = (tpl, vars) =>
  Object.entries(vars).reduce((s, [k, v]) => s.split(`{{${k}}}`).join(v ?? ''), tpl)

const domainsShort = skeleton.map(d => `${d.id} (${d.name})`).join(', ')
const subSlug = id => id.split('.').slice(1).join('.')
const siblingList = subs => subs.map(s => `- ${s.id} — ${s.name}: ${s.description}`).join('\n')
const sourcesBlock = sub => (sub.sources && sub.sources.length)
  ? sub.sources.map(s => `${s.slug} — ${s.title}${s.authors ? ' (' + s.authors + ')' : ''}, ${s.type}, ${s.url || ''}`).join('\n')
  : '(none drafted — compile them)'

const pass2Vars = (dom, sub, findings = '') => ({
  ALL_DOMAINS_SHORT: domainsShort,
  PARENT_DOMAIN_ID: dom.id,
  PARENT_DOMAIN_NAME: dom.name,
  PARENT_DOMAIN_DESCRIPTION: dom.description,
  SIBLING_SUBDOMAINS_LIST: siblingList(dom.children),
  TARGET_SUBDOMAIN_ID: sub.id,
  TARGET_SUBDOMAIN_NAME: sub.name,
  TARGET_SUBDOMAIN_DESCRIPTION: sub.description,
  SUBDOMAIN_SOURCES: sourcesBlock(sub),
  SUBDOMAIN_PATH: `${dom.id}/${subSlug(sub.id)}.json`,
  REVIEW_FINDINGS: findings
})

const reviewOf = (dom, sub, authored) =>
  agent(interpolate(templates.review, {
    SIBLING_SUBDOMAINS_LIST: dom.children.map(s => `- ${s.id} — ${s.name}`).join('\n'),
    TARGET_SUBDOMAIN_ID: sub.id,
    AUTHORED_JSON: JSON.stringify(authored)
  }), { schema: schemas.review, label: `gate2:${sub.id}`, phase: 'Pass 2 + Gate 2' })

// flatten subdomains, carrying parent domain context
const items = []
for (const dom of skeleton) for (const sub of dom.children) items.push({ dom, sub })

phase('Pass 2 + Gate 2')
const built = (await pipeline(items,
  ({ dom, sub }) => agent(interpolate(templates.pass2, pass2Vars(dom, sub)),
    { schema: schemas.pass2, label: `pass2:${sub.id}`, phase: 'Pass 2 + Gate 2' }),
  async (authored, { dom, sub }) => {
    if (!authored) return null
    let verdict = await reviewOf(dom, sub, authored)
    let regenerated = false
    if (verdict && verdict.verdict === 'revise') {
      regenerated = true
      const findings = 'ADDRESS THESE PRIOR REVIEW FINDINGS:\n' +
        (verdict.findings || []).map(f => `- [${f.severity}] ${f.topic}: ${f.message}`).join('\n')
      const redo = await agent(interpolate(templates.pass2, pass2Vars(dom, sub, findings)),
        { schema: schemas.pass2, label: `pass2-redo:${sub.id}`, phase: 'Pass 2 + Gate 2' })
      if (redo) { authored = redo; verdict = await reviewOf(dom, sub, redo) }
    }
    return { subId: sub.id, verdict: verdict ? verdict.verdict : 'unknown', regenerated,
      skillCount: (authored.skills || []).length }
  }
)).filter(Boolean)

log(`Pass 2 built ${built.length}/${items.length} subdomains; ${built.filter(b => b.regenerated).length} regenerated`)

phase('Gate 3: completeness')
const digest = built.map(b => `${b.subId}: ${b.skillCount} skills, review=${b.verdict}${b.regenerated ? ' (regen)' : ''}`).join('\n')
const critic = await agent(interpolate(templates.critic, { TREE_DIGEST: digest }),
  { schema: schemas.critic, label: 'gate3:critic', phase: 'Gate 3: completeness' })

return { built, critic }
