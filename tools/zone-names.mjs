// Writes the time zone names that the iOS app searches. Run on a Mac, only
// when countries change their zones:
//   node tools/zone-names.mjs > app/lib/services/zone_names.dart
import { readFileSync } from 'node:fs';

const nameOf = id => new Intl.DateTimeFormat('en-US', { timeZone: id, timeZoneName: 'longGeneric' })
    .formatToParts().find(part => part.type === 'timeZoneName').value;
// Winter's and summer's difference from GMT.
const clockOf = id => [0, 6].map(month => new Intl.DateTimeFormat('en-US', { timeZone: id, timeZoneName: 'longOffset' })
    .formatToParts(new Date(Date.UTC(new Date().getFullYear() + 1, month, 15)))
    .find(part => part.type === 'timeZoneName').value).join();
const quote = text => (text.includes("'") ? `"${text}"` : `'${text}'`);
const list = ids => `[\n${ids.map(id => `    ${quote(id)},\n`).join('')}  ]`;
const add = (map, key, id) => map.set(key, [...(map.get(key) ?? []), id]);

const rows = readFileSync('/usr/share/zoneinfo/zone.tab', 'utf8').split('\n')
    .filter(line => line && !line.startsWith('#'))
    .map(line => line.split('\t'))
    // The first zone stands for all with its name, so the biggest user leads.
    .sort(([a], [b]) => (b === 'US') - (a === 'US'));

const byName = new Map([['Coordinated Universal Time', ['Etc/UTC']]]);
const byCountry = new Map();
for (const [country, , id] of rows) {
    const name = nameOf(id);
    // A few names cover places whose clocks differ, such as Lisbon and Casablanca.
    const isShared = byName.has(name) && clockOf(byName.get(name)[0]) !== clockOf(id);
    const city = id.split('/').at(-1).replaceAll('_', ' ');
    add(byName, name.startsWith('GMT') || isShared ? `${city} Time` : name, id);
    add(byCountry, country, id);
}

const entries = map => [...map].map(([key, ids]) => `  ${quote(key)}: ${list(ids)},\n`).join('');
process.stdout.write(`// Written by tools/zone-names.mjs. Do not edit by hand.

const zonesByName = <String, List<String>>{
${entries(byName)}};

/// Only countries with more than one zone, by their two-letter code.
const zonesByCountry = <String, List<String>>{
${entries([...byCountry].filter(([, ids]) => ids.length > 1))}};
`);
