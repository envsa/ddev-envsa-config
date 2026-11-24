# Domain docs

This repository uses a single-context layout.

## Before exploring

Read the root `GLOSSARY.md` and any ADRs in `docs/adr/` relevant
to the area being explored.

If these files do not exist, proceed silently. Do not flag their
absence or suggest creating them upfront. The domain-modeling
skill creates them when terms or decisions are resolved.

## Layout

- `GLOSSARY.md`: shared domain vocabulary.
- `docs/adr/`: architectural decision records.

## Use the glossary's vocabulary

Use the glossary's terms in issue titles, proposals, hypotheses,
and test names. Avoid synonyms it explicitly excludes.

If a needed concept is missing, reconsider whether it belongs
or note the gap for domain-modeling.

## Flag ADR conflicts

Explicitly surface any proposal that contradicts an existing ADR,
identify the ADR, and explain why reopening the decision is warranted.
