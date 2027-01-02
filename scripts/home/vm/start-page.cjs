// Run only against the disposable Beam Home QEMU web fixture with setup completed.
const assert = require('node:assert/strict');
const path = require('node:path');
const { chromium } = require('playwright');
const port = Number(process.env.VM_PORT || 19394);
assert.ok(Number.isInteger(port) && port > 0 && port <= 65535);
const url = 'http://127.0.0.1:' + port;
const root = '/cgi-bin/luci/';
const system = root + 'admin/system/system';
const routes = {
	overview: [root, 'status/index'],
	vantage: [root + 'admin/dashboard', 'vantage/overview'],
	home: [root + 'admin/status/beam-home', 'beam-home']
};
const form = { luci_username: 'root', luci_password: '' };
let sid = '0'.repeat(32);

async function rpc(object, method, data) {
	const res = await fetch(url + '/ubus', {
		method: 'POST', redirect: 'error', headers: { 'Content-Type': 'application/json' },
		body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'call', params: [sid, object, method, data] })
	});
	const body = await res.json();
	assert.equal(body.result?.[0], 0, object + '.' + method);
	return body.result[1];
}

async function get(section) {
	return (await rpc('uci', 'get', { config: 'luci', section })).values;
}

async function verify(key) {
	const [target, view] = routes[key];
	for (const loggedIn of [false, true]) {
		const headers = loggedIn ? { cookie: 'sysauth_http=' + sid } : {};
		const request = route => fetch(url + route, { headers, redirect: 'manual' });
		let res = await request(root);
		assert.equal(res.headers.get('location') || root, target);
		if (target !== root) res = await request(target);
		if (!loggedIn) {
			assert.equal(res.status, 403, 'expected the login form');
			continue;
		}
		assert.equal(res.status, 200);
		assert.ok((await res.text()).includes("instantiateView('" + view + "')"), view);
		const direct = await request(root + 'admin/status/overview');
		assert.equal(direct.status, 200, 'direct Overview link');
	}
}

async function check(browser, name, mediaurlbase, width, options) {
	const ctx = await browser.newContext({
		viewport: { width, height: width === 390 ? 844 : 960 },
		isMobile: width === 390, hasTouch: width === 390, reducedMotion: 'reduce', locale: 'ru-RU'
	});
	const login = await ctx.request.post(url + system, { form, maxRedirects: 0 });
	assert.equal(login.status(), 302);
	sid = (await ctx.cookies()).find(c => c.name === 'sysauth_http').value;
	const page = await ctx.newPage();
	page.setDefaultTimeout(12000);
	const errors = [];
	page.on('pageerror', e => errors.push(e.message));
	const select = page.locator('select[id$=_beam_start]');
	// Footstrap replaces its native select with a visible LuCI dropdown.
	const widget = page.locator('select[id$=_beam_start]:visible, select[id$=_beam_start]+.cbi-dropdown:visible').first();
	const tab = page.locator('li[data-tab=language] a').first();
	const order = [...options.slice(1), 'overview'];
	let current = 'overview';
	for (const next of order) {
		await page.goto(url + system, { waitUntil: 'domcontentloaded' });
		await select.waitFor({ state: 'attached' });
		if (await page.locator('div[data-tab=language][data-tab-active=true]').count() === 0) {
			if (await tab.isVisible()) await tab.click();
			else await tab.evaluate(e => e.click());
		}
		await widget.waitFor();
		assert.deepEqual(await select.locator('option').evaluateAll(o => o.map(x => x.value)), options);
		assert.equal(await select.inputValue(), current);
		assert.ok((await page.locator('body').innerText()).includes('Стартовая страница'));
		assert.equal(await page.locator('select[id$=_mediaurlbase]').inputValue(), mediaurlbase);
		await widget.evaluate(e => e.scrollIntoView({ block: 'center', behavior: 'instant' }));
		await page.waitForTimeout(350);
		const box = await widget.boundingBox();
		assert.ok(box.x >= 0 && box.x + box.width <= width + 2, name + ' field overflow');
		await widget.click({ trial: true });
		if (current === 'overview' && process.env.HOME_SHOTS)
			await page.screenshot({ path: path.join(process.env.HOME_SHOTS, name + '-' + width + '.png') });
		if (await select.isVisible()) await select.selectOption(next);
		else {
			await widget.click();
			await widget.locator('li[data-value="' + next + '"]:visible').first().click();
		}
		if (process.env.APPLY === '1') {
			await page.locator('.cbi-page-actions .cbi-button-apply li[data-value="0"]').first().click();
			await page.waitForTimeout(6800);
		} else {
			await page.locator('.cbi-page-actions .cbi-button-save').first().click();
		}
		for (let i = 0; i < 40 && (await get('main')).beam_start !== next; i++)
			await page.waitForTimeout(250);
		const main = await get('main');
		assert.equal(main.beam_start, next);
		assert.equal(main.lang, 'ru');
		assert.equal(main.mediaurlbase, mediaurlbase);
		if (process.env.APPLY !== '1') await rpc('uci', 'apply', { rollback: false });
		await verify(next);
		console.log('PASS', name, width, next);
		current = next;
	}
	assert.deepEqual(errors, []);
	await ctx.close();
}

async function main() {
	const marker = await fetch(url + '/beam-home-ram-test', { redirect: 'error' });
	assert.equal((await marker.text()).trim(), 'beam-home-disposable-v1');
	sid = (await rpc('session', 'login', { username: 'root', password: '' })).ubus_rpc_session;
	const themes = await get('themes');
	const names = Object.keys(themes).filter(k => !k.startsWith('.') && (!process.argv[2] || process.argv[2] === k));
	assert.ok(names.length);
	const { vantage } = await rpc('beam-home', 'startPage', {});
	const options = vantage ? Object.keys(routes) : ['overview', 'home'];
	const browser = await chromium.launch(process.env.CHROME ? { channel: 'chrome' } : {});
	try {
		for (const name of names) {
			const values = { mediaurlbase: themes[name], beam_start: 'overview', lang: 'ru' };
			const main = await get('main');
			if (Object.keys(values).some(key => main[key] !== values[key])) {
				await rpc('uci', 'set', { config: 'luci', section: 'main', values });
				await rpc('uci', 'apply', { rollback: false });
			}
			for (const width of [1366, 390]) await check(browser, name, themes[name], width, options);
		}
	} finally {
		await browser.close();
	}
}
main().catch(error => { console.error(error); process.exitCode = 1; });
