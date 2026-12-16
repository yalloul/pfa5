const assert = require('node:assert/strict');
const { chromium } = require('playwright');

const origin = process.env.JM3A_TEST_ORIGIN || 'http://localhost:8092';
const fs = require('node:fs');
const envPath = require('node:path').join(__dirname, '..', '.env');
const password = process.env.JM3A_TEST_PASSWORD ||
  (fs.existsSync(envPath) && fs.readFileSync(envPath, 'utf8').match(/^JM3A_TEST_PASSWORD=(.+)$/m)?.[1]);
if (!password) throw new Error('Définissez JM3A_TEST_PASSWORD dans .env ou dans votre terminal.');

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
    await textVisible(client, 'Se connecter');
    assert.doesNotMatch(await client.locator('body').ariaSnapshot(), /Comptes de démonstration|Nadia/);
    await client.getByRole('textbox').first().fill('nadia');
    await client.locator('input[type=password]').first().fill(password);
    await client.getByRole('button',{name:'Se connecter'}).click();
    await textVisible(client, 'Les prochains départs');
    await client.getByRole('button', {name: 'Voir le créneau'}).first().click();
    await client.getByRole('button', {name: 'Partager le créneau'}).waitFor({timeout: 25_000});
    const details = await client.locator('body').ariaSnapshot();
    assert.match(details,/Carrefour Market|Remise à/);

    const desktop = await browser.newContext({viewport: {width: 1300, height: 900}});
    const admin = await desktop.newPage();
    await admin.goto(origin + '/admin');
    await textVisible(admin, 'Se connecter');
    await admin.getByRole('textbox').first().fill('admin');
    await admin.locator('input[type=password]').first().fill(password);
    await admin.getByRole('button',{name:'Se connecter'}).click();
    await admin.getByRole('button', {name: 'Commerces'}).waitFor({timeout: 25_000});
    assert.equal(new URL(admin.url()).searchParams.has('code'), false);
    console.log('OK · parcours client sur viewport mobile et console d’administration via formulaire');
  } finally {
    await browser.close();
  }
}

chromeRecipe().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
