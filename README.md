[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![last commit](https://img.shields.io/github/last-commit/envsa/ddev-config)](https://github.com/envsa/ddev-config/commits)
[![tests](https://github.com/envsa/ddev-config/actions/workflows/tests.yml/badge.svg)](https://github.com/envsa/ddev-config/actions/workflows/tests.yml)
[![release](https://img.shields.io/github/v/release/envsa/ddev-config)](https://github.com/envsa/ddev-config/releases/latest)

# envsa DDEV Config

## Overview

This add-on provides shared DDEV configuration for ENVSA Craft CMS projects.
It installs frontend tooling, routes Vite and Playwright through the project's hostname, configures Apache to resemble production,
and initializes Craft and the frontend after startup.

## Installation

Use DDEV v1.24.10 or later. Run these commands from the consuming project's root:

```sh
ddev add-on get envsa/ddev-config
ddev restart
ddev describe
```

Commit the installed project configuration under `.ddev/`. Keep populated SSH target files local. The add-on sets `disable_settings_management: true` so the project owns its CMS settings.

### Startup and database import

The post-start hook runs `ddev init-craft`. This host command checks
`ddev craft install/check`. If Craft is installed, it runs `ddev composer install`.
Otherwise it imports `seed.sql.gz` from the project root into the **local database**.
The post-import-db hook runs Composer install after database imports, including a seed import. Startup then runs `ddev pnpm install` and the project's `ddev pnpm build` script. Provide the seed file for first-time setup and a `build` script in the project.

When `DDEV_NONINTERACTIVE=true`, `init-craft` skips initialization, dependency
installation and the frontend build. This is how the integration tests start a
disposable project.

## pnpm and Vite

The add-on depends on `ddev/ddev-pnpm` for pnpm configuration. Pin the project's pnpm version in `package.json`, for example `"packageManager": "pnpm@10.3.0"`.
Run `ddev pnpm --version` from the host or `pnpm --version` in the web container to check the pin. `ddev pnpm store path` shows the package store under `/mnt/ddev-global-cache/pnpm/`.

Start Vite using the project's own script, for example `ddev pnpm dev`.
Configure the Vite server to listen on `0.0.0.0` and use the container's
`DDEV_VITE_PORT`. Once the server is running, open the Vite URL from `ddev describe`.

Example server config for vite.config.ts

```ts
{
    host: '0.0.0.0',
    port: process.env.DDEV_VITE_PORT,
    strictPort: true,
    origin: `${process.env.DDEV_PRIMARY_URL}:${process.env.DDEV_VITE_PORT}`,
    cors: {
        origin: process.env.DDEV_PRIMARY_URL
    },
    hmr: {
        host: process.env.DDEV_HOSTNAME,
        protocol: 'wss',
        clientPort: process.env.DDEV_VITE_PORT
    }
}
```

## Playwright

Install `@playwright/test` in the consuming project and commit its lockfile.
For a project with `package.json` at the root, add these entries to its `scripts`:

```json
{
    "e2e:install": ".ddev/envsa/scripts/playwright-browser-installer",
    "test:e2e:ui": "playwright test --ui-host=0.0.0.0 --ui-port=$DDEV_PLAYWRIGHT_PORT"
}
```

Configure the shared browser path once on the host, then restart the project so its web container receives the setting:

```sh
ddev config global --web-environment-add=PLAYWRIGHT_BROWSERS_PATH=/mnt/ddev-global-cache/playwright
ddev restart
ddev pnpm install
ddev pnpm e2e:install
```

The installer uses the project's installed Playwright CLI. It reads browser choices
from the Playwright config in the working directory and defaults to Chromium when
there is no config. Compatible projects reuse browser downloads in the DDEV global
cache. The installer disables browser garbage collection during installation so
other projects retain their revisions. Rerun `ddev pnpm e2e:install` after updating
Playwright or changing the configured browsers.

Run `ddev pnpm run test:e2e:ui` from the host, or `pnpm run test:e2e:ui` inside the
web container. Open the **Playwright HTTPS URL** shown by `ddev describe` in your host
browser. Keep the script running while using the UI and press Ctrl-C to stop it.

## Routed ports

The Compose configuration routes both schemes to one listener per tool. Each tool's
HTTPS port also sets its container listener. Set overrides in the consuming project's
`.ddev/.env`, then run `ddev restart` and check `ddev describe`.

| Tool          | Listener variable in web container | HTTPS override (default)            | HTTP override (default)            |
| ------------- | ---------------------------------- | ----------------------------------- | ---------------------------------- |
| Vite          | `DDEV_VITE_PORT`                   | `DDEV_VITE_HTTPS_PORT` (5173)       | `DDEV_VITE_HTTP_PORT` (5174)       |
| Playwright UI | `DDEV_PLAYWRIGHT_PORT`             | `DDEV_PLAYWRIGHT_HTTPS_PORT` (9323) | `DDEV_PLAYWRIGHT_HTTP_PORT` (9324) |

## Apache and Image Optimize

DDEV generates the Apache virtual hosts using the project's configured document root.
The add-on's `.ddev/apache/apache-envsa.conf` enables symlinks, disables directory
listings, enables server-side includes in HTML with `IncludesNOEXEC`, and sets
`X-Frame-Options: SAMEORIGIN`. Keep project-specific Craft and Blitz rewrites in the document root's `.htaccess`. On an older installation, if `.ddev/apache/apache-site.conf`
contains only the legacy placeholder comment, remove that placeholder and restart DDEV
to regenerate the site.

The web image build enables Apache's `include` module and installs `svgo` at
`/usr/bin/svgo`. DDEV's extra web packages provide Playwright system libraries and
the remaining Image Optimize executables: `jpegoptim`, `optipng`, `gifsicle`, and
`cwebp`. Install and configure the Craft Image Optimize plugin in the consuming project.

## SSH database targets

To define a target, copy `.ddev/targets/example` to a named file such as
`.ddev/targets/staging`. Set `sshUser`, `sshHost`, `sshPort`, and `sshPath`.
Use the remote Craft project directory containing the `craft` executable and omit
the trailing slash. The template is shell code sourced by the provider. The supplied
ignore rules exclude populated targets from Git.

The repository contains an SSH pull provider that authenticates through
`ddev auth ssh`, creates a remote Craft backup, and downloads it for local import.
The current add-on manifest installs the target template but omits the provider
itself. A fresh installation therefore needs separate provider setup before it can
use this workflow. [Provider source](providers/envsa.yaml) · [Install manifest](install.yaml)

## Testing

With Docker, DDEV, Bats, bats-assert, bats-file and bats-support installed, run the
local installation check from the add-on root. Configure the shared Playwright browser
path as described above first.

```sh
bats --filter 'install from directory' tests/test.bats
```

The test installs into a disposable project, exercises default and overridden ports,
checks Apache against the web fixture, launches configured Playwright browsers,
fetches the UI from the host, and checks pnpm version selection and store location.
Use `KEEP_FAILED_PROJECT=true` to retain a failing project for inspection.

## Resources

- [DDEV Add-ons: Creating, maintaining, testing](https://www.youtube.com/watch?v=TmXqQe48iqE) (part of the [DDEV Contributor Live Training](https://ddev.com/blog/contributor-training))
- [Advanced Add-On Techniques](https://ddev.com/blog/advanced-add-on-contributor-training/)
- [DDEV Add-on Maintenance Guide](https://ddev.com/blog/ddev-add-on-maintenance-guide/)
- [DDEV Documentation for Add-ons](https://ddev.readthedocs.io/en/stable/users/extend/additional-services/)
- [DDEV Add-on Registry](https://addons.ddev.com/)

**Contributed and maintained by [@rellafella](https://github.com/rellafella)**
