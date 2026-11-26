# envsa DDEV Config

## Upstream environments

**Target**:
A configured upstream environment that can be selected for a database or
environment-file transfer.

**Protected target**:
A target that may supply a database but may never receive a database transfer.
Production targets must be protected.
This protection is specific to databases; confirmed environment-file pushes are
permitted.

**Target environment file**:
A local copy of a target's environment file, named `.env.<target_name>`, that is
pulled from and pushed back to that same target.

**Environment-file baseline**:
The last confirmed remote version associated with a target environment file,
established by a successful pull or updated by a verified successful push.

## Shared frontend tooling

**pnpm root** is the directory that owns the lockfile and pnpm version pin for a standalone package or a workspace.
