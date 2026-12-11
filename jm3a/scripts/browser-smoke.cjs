const assert = require('node:assert/strict');
const { chromium } = require('playwright');

const origin = process.env.JM3A_TEST_ORIGIN || 'http://localhost:8092';
const password = process.env.JM3A_TEST_PASSWORD || 'Jm3a-Demo-2026';

async function textVisible(page, expected) {
  await page.waitForFunction(text => document.body.innerText.includes(text), expected, {timeout: 25_000});
}

async function chromeRecipe() {
  const browser = await chromium.launch({headless: true, channel: process.env.JM3A_BROWSER_CHANNEL || undefined,
    args: ['--use-angle=swiftshader']});
  try {
    const phone = await browser.newContext({
      viewport: {width: 405, height: 875}, deviceScaleFactor: 1, isMobile: true, hasTouch: true,
    });
    const client = await phone.newPage();
    await client.goto(origin);
    await textVisible(client, 'Comptes de démonstration');
    await client.locator('[aria-label="Nadia"]').first().click();
    await textVisible(client, 'Les prochains départs');
    await client.getByRole('button', {name: 'Voir le créneau'}).first().click();
    await client.getByRole('button', {name: 'Partager le créneau'}).waitFor({timeout: 25_000});
    const details = await client.locator('body').ariaSnapshot();
    assert.match(details,/Épicerie Amal|Remise à/);

    const desktop = await browser.newContext({viewport: {width: 1300, height: 900}});
    const admin = await desktop.newPage();
    await admin.goto(origin + '/admin');
    await textVisible(admin, 'Connexion sécurisée Keycloak');
    await admin.getByText('Connexion sécurisée Keycloak', {exact: true}).click();
    await admin.locator('#username').fill('admin', {timeout: 20_000});
    await admin.locator('#password').fill(password);
    await admin.locator('#kc-login').click();
    await admin.waitForURL(origin + '/admin', {timeout: 25_000});
    await admin.getByRole('button', {name: 'Commerces'}).waitFor({timeout: 25_000});
    assert.equal(new URL(admin.url()).searchParams.has('code'), false);
    console.log('OK · parcours client sur viewport mobile et console d’administration via OIDC/PKCE');
  } finally {
    await browser.close();
  }
}

chromeRecipe().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
