'use strict';
import { readfile, lstat } from 'fs';

// Read only the files the installed Zapret2 LuCI page owns. Keep lists live:
// the engine rereads them when they change. Legacy host exclusions may also
// contain CIDRs, which cannot be used as hostnames.
const dir = '/opt/zapret2/ipset/';
const mixed = [];
function bad(name) {
    warn('Проверьте список Zapret2 ' + name + '. Домены и IP-адреса указывайте отдельно, по одному в строке.');
    exit(1);
}
function readlist(name, kind) {
    const file = dir + name;
    if (lstat(file)?.type != 'file') bad(name);
    const text = readfile(file);
    if (text == null) bad(name);
    let count = 0;
    for (let raw in split(text, '\n')) {
        let token = trim(split(raw, '#')[0]);
        if (!length(token)) continue;
        let parts = split(token, '/');
        let addr = iptoarr(parts[0]);
        if (addr != null) {
            if (kind == 'hosts' || length(parts) > 2 ||
                !match(token, /^[0-9a-fA-F:.]+(\/[0-9]+)?$/) ||
                (length(parts) == 2 && (int(parts[1], 10) > 8 * length(addr) ||
                 (kind == 'ip' && int(parts[1], 10) == 0)))) bad(name);
            if (kind == 'mixed') push(mixed, token);
        }
        else {
            if (kind == 'ip' || kind == 'deny' || length(token) > 253 ||
                (kind == 'hosts' && !match(token, /\.[A-Za-z][A-Za-z0-9-]*$/))) bad(name);
            for (let part in split(token, '.'))
                if (!match(part, /^[a-zA-Z0-9-]+$/) || length(part) > 63 ||
                    match(part, /^-|-$/)) bad(name);
        }
        count++;
    }
    return count;
}
const domains = readlist('zapret-hosts-user.txt', 'hosts');
const ips = readlist('zapret-ip-user.txt', 'ip');
readlist('zapret-hosts-user-exclude.txt', 'mixed');
readlist('zapret-ip-exclude.txt', 'deny');
readlist('zapret-ip-user-exclude.txt', 'deny');
if (!domains && !ips) {
    warn('Добавьте хотя бы один домен или IP-адрес в списки Zapret2.');
    exit(1);
}
const text = readfile('/usr/share/zapret-manager-beam/data/flowseal2.txt');
for (let line in split(trim(text), '\n')) {
    const fields = split(line, '|');
    if (length(fields) != 4) exit(1);
    const start = index(fields[3], '--filter-tcp=');
    if (start < 0) exit(1);
    const blobs = substr(fields[3], 0, start);
    const groups = split(substr(fields[3], start), ' --new ');
    if (length(groups) != 4) exit(1);
    let selected = [], udp = [];
    for (let group in groups) {
        const byIP = index(group, '--ipset=' + dir + 'zapret-ip-user.txt') >= 0;
        const byHost = index(group, '--hostlist=' + dir + 'zapret-hosts-user.txt') >= 0;
        if (byIP == byHost) exit(1);
        if ((byIP && !ips) || (byHost && !domains)) continue;
        const m = match(group, /^--filter-udp=([0-9,-]+) /);
        if (m) push(udp, m[1]);
        if (length(mixed))
            group = replace(group, '--ipset-exclude-ip=0.0.0.0/32',
                            '--ipset-exclude-ip=0.0.0.0/32,' + join(',', mixed));
        push(selected, group);
    }
    print(fields[0], '|', domains ? fields[1] : '-', '|', join(',', udp),
          '|', blobs, join(' --new ', selected), '\n');
}
