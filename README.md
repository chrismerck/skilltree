# Skill Tree

A 3-level JSON skill tree (domain → subdomain → skill). See `docs/plans/2026-06-04-skill-tree-design.md`.

## Commands
- `npm test` — run the unit tests
- `npm run seed` — write root `index.json` + the 13 domain `index.json` stubs from `seed/domains.json`
- `npm run validate` — load and validate the whole tree
- `npm run build-args -- <structure|leaves>` — print the Workflow `args` JSON for an authoring run
- `npm run explorer` — bundle the whole tree into a self-contained `explorer.html` (open it directly in a browser)

## Build (authoring)
1. `npm run seed`
2. Run `workflows/build-structure.mjs` via the Workflow tool with `args` from `build-args structure`; save its `skeleton` to `build/skeleton.json`.
3. Review `build/skeleton.json`; `npm run validate` (structure-only).
4. Run `workflows/build-leaves.mjs` with `args` from `build-args leaves`.
5. `npm run validate`.
