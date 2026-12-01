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

## Resources

- [DDEV Add-ons: Creating, maintaining, testing](https://www.youtube.com/watch?v=TmXqQe48iqE) (part of the [DDEV Contributor Live Training](https://ddev.com/blog/contributor-training))
- [Advanced Add-On Techniques](https://ddev.com/blog/advanced-add-on-contributor-training/)
- [DDEV Add-on Maintenance Guide](https://ddev.com/blog/ddev-add-on-maintenance-guide/)
- [DDEV Documentation for Add-ons](https://ddev.readthedocs.io/en/stable/users/extend/additional-services/)
- [DDEV Add-on Registry](https://addons.ddev.com/)

**Contributed and maintained by [@rellafella](https://github.com/rellafella)**

### Verify the candidate Apache layout

Run `bats -f 'generated Apache site' tests/test.bats` with Docker, DDEV,
Bats, bats-support, bats-file and bats-assert installed. Each disposable
apache-fpm project loads the candidate supplement with DDEV's generated
site. The checks request a static file and a project-owned htaccess route
under both `web` and `backend-craft/web`, then repeat after restart.
The candidate is staged by the tests until the installation cutover.
