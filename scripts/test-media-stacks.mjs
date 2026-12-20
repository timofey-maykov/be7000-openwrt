import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const src = readFileSync(new URL('../overlay-files/www/luci-static/resources/view/be7000-docker/stacks.js', import.meta.url), 'utf8');
let modal;
const E = (tag, attrs, children = []) => ({
	tag, attrs, children: Array.isArray(children) ? children : [children],
	appendChild(child) { this.children.push(child); },
	focus() {}
});
const page = runInNewContext(`
	String.prototype.format = function(...args) { return this.replace(/%s/g, () => args.shift()); };
	(function(){${src}})()
`, {
	E, _: s => s, view: { extend: v => v },
	rpc: { declare: () => () => assert.fail('Unexpected RPC before confirmation') },
	ui: { showModal(title, children) { modal = E('dialog', { title }, children); } }
});
function find(node, test) {
	if (!node?.children || test(node)) return node?.children ? node : undefined;
	for (const child of node.children) {
		const match = find(child, test);
		if (match) return match;
	}
}
const byText = text => n => n.children.includes(text);
const byTag = tag => n => n.tag === tag;
const render = stacks => page.render([{ data: { installed: true, daemon_ok: true } }, { data: stacks }, {}]);
const row = (tree, title) => find(tree, n => n.tag === 'tr' && find(n, byText(title)));
for (const [name, title] of [['plex', 'Plex Media Server'], ['jellyfin', 'Jellyfin']]) {
	const existing = row(render([{ name }]), title);
	assert.ok(find(existing, byText('Уже в разделе «Мои стеки»')));
	assert.equal(find(existing, byTag('button')), undefined);
	find(row(render([]), title), byText('Выбрать папку')).attrs.click();
	const folder = find(modal, byTag('input'));
	const proceed = find(modal, byText('Проверить конфигурацию'));
	for (const path of ['', '/', '/etc', '/mnt/', '/mnt/../etc', '/mnt/usb/$HOME', '/mnt/a\nb']) {
		folder.value = path;
		proceed.attrs.click();
		assert.ok(find(modal, n => n.attrs.role === 'alert').textContent);
	}
	folder.value = '/mnt/USB/Мои фильмы/';
	proceed.attrs.click();
	const body = find(modal, byTag('textarea')).children[0];
	assert.ok(body.includes('image: lscr.io/linuxserver/' + name + ':latest'));
	assert.ok(body.includes('/overlay/beam-media/' + name + ':/config'));
	assert.ok(body.includes('source: "/mnt/USB/Мои фильмы"'));
	assert.match(body, /target: \/library\s+read_only: true\s+bind:\s+create_host_path: false/);
	assert.equal(body.includes('VERSION: docker'), name === 'plex');
	assert.ok(find(modal, byText('Сохранить и запустить')));
}
console.log('Media stack dialogs OK');
