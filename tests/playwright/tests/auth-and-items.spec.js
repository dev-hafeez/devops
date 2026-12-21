// UI flows for the task manager, selected ONLY via the shared data-testid
// contract: login-email, login-password, login-submit, item-title,
// item-description, add-item-submit, item-list, item-row, logout.
// Demo login: demo@example.com / demo1234  (frontend http://localhost:8080)
const { test, expect } = require('@playwright/test');

const EMAIL = process.env.DEMO_EMAIL || 'demo@example.com';
const PASSWORD = process.env.DEMO_PASSWORD || 'demo1234';

async function login(page, password = PASSWORD) {
  await page.goto('/');
  await page.getByTestId('login-email').fill(EMAIL);
  await page.getByTestId('login-password').fill(password);
  await page.getByTestId('login-submit').click();
}

test.describe.serial('auth and items', () => {
  test('wrong password shows an error and stays on login', async ({ page }) => {
    await login(page, 'wrong-password');
    // Error copy is app-defined; accept any obvious failure wording and
    // assert we did NOT reach the authenticated item list.
    await expect(page.locator('body')).toContainText(
      /invalid|incorrect|wrong|failed|error|unauthorized/i
    );
    await expect(page.getByTestId('login-submit')).toBeVisible();
  });

  test('demo user can log in and sees the item list', async ({ page }) => {
    await login(page);
    await expect(page.getByTestId('item-list')).toBeVisible();
    await expect(page.getByTestId('logout')).toBeVisible();
  });

  test('adding an item shows it in the list', async ({ page }) => {
    await login(page);
    await expect(page.getByTestId('item-list')).toBeVisible();

    const title = `Playwright task ${Date.now()}`;
    await page.getByTestId('item-title').fill(title);
    await page.getByTestId('item-description').fill('Created by Playwright UI test');
    await page.getByTestId('add-item-submit').click();

    await expect(
      page.getByTestId('item-row').filter({ hasText: title })
    ).toBeVisible();
  });

  test('item list is viewable after reload (persisted)', async ({ page }) => {
    await login(page);
    await expect(page.getByTestId('item-list')).toBeVisible();
    await page.reload();
    // Session may or may not survive reload depending on token storage;
    // if bounced to login, log in again — the assertion is that the list
    // (with at least the item from the previous test) is viewable.
    if (await page.getByTestId('login-submit').isVisible().catch(() => false)) {
      await login(page);
    }
    await expect(page.getByTestId('item-list')).toBeVisible();
    await expect(page.getByTestId('item-row').first()).toBeVisible();
  });

  test('logout returns to the login form', async ({ page }) => {
    await login(page);
    await expect(page.getByTestId('item-list')).toBeVisible();
    await page.getByTestId('logout').click();
    await expect(page.getByTestId('login-email')).toBeVisible();
    await expect(page.getByTestId('login-submit')).toBeVisible();
  });
});
