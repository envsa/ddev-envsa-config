[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![last commit](https://img.shields.io/github/last-commit/envsa/ddev-config)](https://github.com/envsa/ddev-config/commits)
[![tests](https://github.com/envsa/ddev-config/actions/workflows/tests.yml/badge.svg)](https://github.com/envsa/ddev-config/actions/workflows/tests.yml)
[![release](https://img.shields.io/github/v/release/envsa/ddev-config)](https://github.com/envsa/ddev-config/releases/latest)

# envsa DDEV Config

## Overview

This DDEV add-on is designed for private use within envsa Craft CMS projects.
The goal is one drop-in add-on that provides the shared local development
configuration and tools these projects need.

## Installation

```sh
ddev add-on get envsa/ddev-config
ddev restart
```

After installation, make sure to commit the .ddev directory to version control.

## Current capabilities

- pnpm integration through the `ddev/ddev-pnpm` dependency.
- Shared Apache configuration for production-like local behavior.
- Playwright installation and UI commands, currently using custom Docker build
  files and KasmVNC.
- Exposed ports for Vite, Playwright, and KasmVNC. Vite currently uses container
  port 3000; configurable port handling remains to be reviewed.
- Image Optimize dependencies: `jpegoptim`, `optipng`, `gifsicle`, `webp`, and `svgo`.
- An SSH-based provider for pulling a Craft database from a configured target.
- Release versioning through `bumpp`.

## Planned direction

These are requirements for future work, not a claim that all workflows are
implemented. Each area will be scoped and discussed separately before implementation.

- **pnpm:** provide shared package manager integration as part of the single add-on.
- **Apache:** maintain shared configuration that reflects the production behavior
  envsa projects need locally.
- **Playwright:** simplify installation and browser updates, use the consuming
  project's `package.json` to determine the Playwright version, persist browser
  downloads across restarts, and reuse compatible downloads across DDEV projects.
  Expose the Playwright UI through a web port. Replace the existing VNC and custom
  Playwright Dockerfile approach; a remote desktop is unnecessary.
- **Upstream environments:** provide commands to pull a database from any
  environment, safely push and pull environment files, and transfer a production
  database to another non-production environment.
  **No database may ever be pushed to production.** Production is a permitted
  database source, never a database transfer destination. This must be enforced
  by the commands, not left to user convention.
- **Frontend tooling:** expose Vite ports and install dependencies required by
  the Craft Image Optimize plugin.
- **Releases:** evaluate alternatives to `bumpp` before choosing whether to
  retain or replace it.

### Questions to resolve during task planning

- Supported DDEV, Craft, Node, and host platform versions.
- Apache behaviors that must match production and project-specific overrides.
- Playwright package location in projects with frontend subdirectories or
  workspaces, browser selection, cache ownership, and update behavior.
- How environments are identified and production destinations are rejected.
- Backup, confirmation, secret handling, and recovery requirements for database
  and environment-file transfers, including which environment files are in scope.
- Vite port defaults and overrides, and the Image Optimize versions to support.
- Desired release workflow and criteria for evaluating versioning tools.

## Usage

| Command         | Description                                       |
| --------------- | ------------------------------------------------- |
| `ddev describe` | View service status and used ports for this addon |

## Apache

DDEV generates the virtual hosts from the project's configured docroot. The
add-on installs one Apache supplement, `.ddev/apache/apache-envsa.conf`.
Keep Craft and Blitz routing in your project's `.htaccess`.

### Upgrade from the two-file layout

If installation reports the legacy blank placeholder, remove only
`.ddev/apache/apache-site.conf`, rerun `ddev add-on get envsa/ddev-config`,
then run `ddev restart`. The installer checks for the exact released file
before replacing the old virtual hosts. Keep custom, unmarked site files.
DDEV will regenerate its site file on restart when the placeholder is gone.
Run `ddev exec apachectl -S` to see which file owns ports 80 and 443.

The add-on redirects HTTP to the equivalent HTTPS URL with status 301.
For TLS terminated by a proxy it checks the connection peer against Docker's
current address for `ddev-router`. To trust another proxy, add its exact
connection IP as `ENVSA_APACHE_TRUSTED_PROXY` in the project's DDEV
`web_environment` and restart. The trusted proxy must set the forwarded scheme
from its own connection.

The framing default is `X-Frame-Options: SAMEORIGIN`, including DDEV error
pages. To replace it, put `Header always set X-Frame-Options "DENY"` in
`.ddev/apache/zz-project-framing.conf` and restart. DDEV's generated
virtual hosts already configure `LimitRequestFieldSize 16380`. To reproduce
a different limit, take ownership of `.ddev/apache/apache-site.conf` by
removing its `#ddev-generated` marker, change the limit in both virtual
hosts, and restart. The project then maintains that file across DDEV updates.

Run `bats -f 'redirects HTTP|policy frames|Cookie field' tests/test.bats`
to exercise the redirect, directory slash, proxy opt-in, framing and
single-field limit in disposable projects.

Apache processes SSI in HTML returned by Craft and in directly served cached
HTML. The integration fixture enables Blitz SSI, routes a cache hit through
a project-owned rewrite, and requests the same file with two critical CSS
cookie states. Run `bats -f 'Craft HTML' tests/test.bats` to reproduce it.

Run `bats -f 'generated Apache site|upgrade preserves' tests/test.bats` to
check installation, both docroots, ownership and migration. These tests use
disposable DDEV projects and require Docker, Bats, bats-assert, bats-file
and bats-support.

## Resources

- [DDEV Add-ons: Creating, maintaining, testing](https://www.youtube.com/watch?v=TmXqQe48iqE) (part of the [DDEV Contributor Live Training](https://ddev.com/blog/contributor-training))
- [Advanced Add-On Techniques](https://ddev.com/blog/advanced-add-on-contributor-training/)
- [DDEV Add-on Maintenance Guide](https://ddev.com/blog/ddev-add-on-maintenance-guide/)
- [DDEV Documentation for Add-ons](https://ddev.readthedocs.io/en/stable/users/extend/additional-services/)
- [DDEV Add-on Registry](https://addons.ddev.com/)

**Contributed and maintained by [@rellafella](https://github.com/rellafella)**
