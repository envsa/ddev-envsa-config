/**
 * Resolves the executable paths for the supplied Playwright browser engines
 * using the fixture project's installed Playwright version.
 *
 * Used by Bats to verify that browser binaries are installed in the DDEV
 * global cache and are not replaced during subsequent installation attempts.
 *
 * Usage:
 *   node playwright-executables.mjs chromium
 *   node playwright-executables.mjs chromium firefox webkit
 *
 * Browser revisions and executable paths are resolved dynamically by
 * Playwright, so this file should not require changes when upgrading
 * Playwright. Update only if supported browser engines or the executable
 * resolution API change.
 *
 * Keep this helper independent of the add-on's browser resolution logic
 * so that our tests do not rely on the implementation they are testing.
 */
import { chromium, firefox, webkit } from '@playwright/test';

const browsers = { chromium, firefox, webkit };
const names = process.argv.slice(2);

for (const name of names) {
    if (!Object.hasOwn(browsers, name)) {
        throw new Error(`Unsupported browser: ${name}`);
    }
    console.log(browsers[name].executablePath());
}
