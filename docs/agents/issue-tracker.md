# Issue tracker: GitHub

Issues and specs live in GitHub Issues for `envsa/ddev-envsa-config`.
Use the `gh` CLI from this repository.

## Conventions

- Create: `gh issue create --title "..." --body-file <file>`.
  Use a temporary file for multiline bodies.
- Read: `gh issue view <number> --json number,title,body,labels,comments`.
- List: `gh issue list --state open --json number,title,body,labels,comments`.
  Apply label and state filters as needed.
- Comment: `gh issue comment <number> --body-file <file>`.
- Apply or remove labels: `gh issue edit <number> --add-label "..."` or
  `--remove-label "..."`.
- Close: post the explanation as a comment, then run
  `gh issue close <number>`. Post comments separately on already-closed issues.
- Sub-issues: use native GitHub sub-issues when supported.
  Otherwise, put `Part of #<parent>` at the top of the child body and
  link the child in a task list in the parent.
- Blocking: use native GitHub issue dependencies when supported.
  Otherwise, put `Blocked by: #<number>` at the top of the child body.
  An issue is unblocked when every blocker is closed.

Before the first issue creation in a session, verify the target with
`gh repo view --json nameWithOwner`. File issues only in this repository;
if the target differs, confirm it with the user.

## Pull requests as a triage surface

**PRs as a request surface: no.**

## Skill instructions

When a skill says "publish to the issue tracker", create a GitHub issue.
When it says "fetch the relevant ticket", read the GitHub issue.

## Wayfinding operations

- Map: one issue labelled `wayfinder:map`, containing Notes,
  Decisions-so-far, and Fog.
- Child tickets: sub-issues of the map, labelled `wayfinder:<type>`,
  where type is research, prototype, grilling, or task.
  Use parent task lists and `Part of #<map>` if sub-issues are unavailable.
- Frontier: consider open children in map order. Skip issues with
  open blockers or an assignee.
- Claim: `gh issue edit <number> --add-assignee @me`.
- Resolve: comment with the answer, close the ticket, and append
  a summary and link to the map's Decisions-so-far.
