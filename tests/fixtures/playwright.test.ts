import { expect, test } from '@playwright/test';

test('DDEV fixture is accessible', async ({ page }) => {
    await page.goto('/');

    await expect(page).toHaveTitle('ENVSA DDEV Test Fixture');
});
