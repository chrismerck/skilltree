import { TEMPLATES, SCHEMAS } from './authoring.js';

export function structureArgs(seed) {
  return { domains: seed.domains, templates: { pass1: TEMPLATES.pass1, audit: TEMPLATES.audit },
    schemas: { pass1: SCHEMAS.pass1, audit: SCHEMAS.audit } };
}

export function leavesArgs(skeleton) {
  return { skeleton, templates: { pass2: TEMPLATES.pass2, review: TEMPLATES.review, critic: TEMPLATES.critic },
    schemas: { pass2: SCHEMAS.pass2, review: SCHEMAS.review, critic: SCHEMAS.critic } };
}
