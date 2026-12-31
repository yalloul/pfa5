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

async function enterCredentials(page, user) {
  for (const [name, value] of [['Identifiant', user], ['Mot de passe', password]]) {
    const field = page.getByRole('textbox', {name});
    await field.click();
    await page.waitForTimeout(350); // Flutter transitions from semantics to native editing.
    await field.fill(value);
    await page.waitForTimeout(300);
  }
}

async function chromeRecipe() {
  const browser = await chromium.launch({headless: true, channel: process.env.JM3A_BROWSER_CHANNEL || undefined,
    args: ['--use-angle=swiftshader']});
  try {
    const phone = await browser.newContext({
      viewport: {width: 405, height: 875}, deviceScaleFactor: 1, isMobile: true, hasTouch: true,
    });
    await phone.grantPermissions(['geolocation'], {origin});
    await phone.setGeolocation({latitude:34.055,longitude:-6.789,accuracy:10});
    await phone.route('https://nominatim.openstreetmap.org/**', route =>
      route.fulfill({json:{address:{suburb:'Tabriquet test'}}, headers:{'access-control-allow-origin':'*'}}));
    const client = await phone.newPage();
    await client.goto(origin);
    await textVisible(client, 'Se connecter');
    assert.doesNotMatch(await client.locator('body').ariaSnapshot(), /Comptes de démonstration|Nadia/);
    await enterCredentials(client, 'nadia');
    await client.getByRole('button',{name:'Se connecter'}).click();
    await textVisible(client, 'Les prochains départs');
    await client.getByText(/Détecter mon quartier/).first().click();
    await client.getByRole('button', {name:'Localiser',exact:true}).click();
    await client.getByRole('button', {name: /Tabriquet test/}).waitFor({timeout: 10000});
    await client.getByRole('button', {name: 'Voir le créneau'}).first().click();
    await client.getByRole('button', {name: 'Partager le créneau'}).waitFor({timeout: 25_000});
    const details = await client.locator('body').ariaSnapshot();
    assert.match(details,/Carrefour Market|Remise à/);

    const desktop = await browser.newContext({viewport: {width: 1300, height: 900}});
    const admin = await desktop.newPage();
    await admin.goto(origin + '/admin');
    await textVisible(admin, 'Se connecter');
    await enterCredentials(admin, 'admin');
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
