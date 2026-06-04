// Id helpers. Ids are dotted, lowercase, kebab-case slugs; segments are the tree path.
const SLUG_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export function isValidSlug(slug) {
  return typeof slug === 'string' && SLUG_RE.test(slug);
}

export function isValidId(id) {
  return typeof id === 'string' && id.length > 0 && id.split('.').every(isValidSlug);
}

export function idDepth(id) {
  return id.split('.').length; // 1=domain, 2=subdomain, 3=skill
}

export function parentId(id) {
  const parts = id.split('.');
  return parts.length <= 1 ? null : parts.slice(0, -1).join('.');
}

export function idToPath(id) {
  const parts = id.split('.');
  if (parts.length === 1) return `${parts[0]}/index.json`;
  if (parts.length === 2) return `${parts[0]}/${parts[1]}.json`;
  throw new Error(`skills are stored inline; no file path for id "${id}"`);
}
