'use strict';

import { cursor } from 'uci';
import { popen } from 'fs';

// Never use global regulatory state or a different PHY as the country source.
export function driver_country(phy, rules) {
	if (!match(phy ?? '', /^phy[0-9]+$/)) return null;
	let active = false;
	for (let line in split(rules ?? '', '\n')) {
		if (index(line, 'phy#') == 0 || line == 'global')
			active = trim(line) == 'phy#' + substr(phy, 3) + ' (self-managed)';
		else if (active && index(line, 'country ') == 0)
			return match(line, /^country ([A-Z]{2}):/)?.[1] ?? null;
	}
	return null;
}

export function resolve_region(config, peers, fallback) {
	let code = null;
	for (let raw in [config.country_code, ...peers]) {
		if (!raw || raw == '00') continue;
		let cc = uc(raw);
		if (!match(cc, /^[A-Z]{2}$/)) return { error: 'INVALID_COUNTRY' };
		if (code && cc != code) return { error: 'COUNTRY_CONFLICT' };
		code = cc;
	}
	return { code: code ?? fallback, inherited: !code && !!fallback };
}

export function radio_region(config, phy) {
	let peers = [], fallback = null;
	if (config.band == '5g' && index(config.path ?? '', '0002:01:00.0') >= 0) {
		let c = cursor();
		c.foreach('wireless', 'wifi-device', function(d) {
			if (config.radio == null || config.radio < 0 || d.radio == null || +d.radio < 0 || +d.radio == +config.radio ||
			    d.path != config.path || d.band != '5g' || d.disabled == '1') return;
			push(peers, d.country ?? d.country_code);
		});
		if (!config.country_code || config.country_code == '00') {
			let fd = popen('iw reg get 2>/dev/null', 'r');
			if (fd) {
				fallback = driver_country(phy, fd.read('all'));
				fd.close();
			}
		}
	}
	return resolve_region(config, peers, fallback);
}
