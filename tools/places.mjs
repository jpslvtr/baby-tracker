// Writes the places that the iOS app's time zone search finds. Run on a Mac,
// when places or their zones change:
//   mkdir geonames && cd geonames
//   for f in dump/{cities5000,cities500}.zip dump/{admin1CodesASCII,countryInfo}.txt zip/US.zip; do
//     curl -O https://download.geonames.org/export/$f; done
//   cd .. && node tools/places.mjs geonames > app/assets/places.txt
//
// The first line is JSON: every zone, and every ending such as ", CA, United
// States" with the words that match it. Each line after that is a place, the
// biggest first: name, other spellings, zones and ending.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const folder = process.argv[2];
const rowsOf = text => text.split('\n').filter(line => line && !line.startsWith('#')).map(line => line.split('\t'));
const read = name => rowsOf(readFileSync(join(folder, name), 'utf8'));
const unzip = (zip, name) => rowsOf(execFileSync('unzip', ['-p', join(folder, zip), name], { maxBuffer: 2 ** 28 }).toString());

// As people type it: no accents or periods, and spaces for hyphens.
const plain = text => text.normalize('NFD').replace(/[\u0300-\u036f.]/g, '').replaceAll('-', ' ');
const indexIn = list => {
    const positions = new Map();
    return (key, value = key) => {
        if (!positions.has(key)) positions.set(key, list.push(value) - 1);
        return positions.get(key);
    };
};
const zones = [];
const zoneIndex = indexIn(zones);
const endings = [];
const endingIndex = indexIn(endings);

const countries = new Map(read('countryInfo.txt').map(row => [row[0], { iso3: row[1], name: row[4], people: +row[7] }]));
const nicknames = { US: ['US', 'USA', 'America'], GB: ['UK', 'Britain'], AE: ['UAE'], KR: ['Korea'], CI: ["Cote d'Ivoire"], CZ: ['Czech Republic'], MM: ['Burma'], NL: ['Holland'] };
const canada = { '01': 'AB', '02': 'BC', '03': 'MB', '04': 'NB', '05': 'NL', '07': 'NS', '08': 'ON', '09': 'PE', 10: 'QC', 11: 'SK', 12: 'YT', 13: 'NT', 14: 'NU' };
// Elsewhere, people name a city and its country.
const withRegions = new Set(['US', 'CA', 'GB', 'AU', 'MX', 'BR', 'IN']);
const regions = new Map(read('admin1CodesASCII.txt')
    .map(([key, name]) => [key, name, ...key.split('.')])
    .filter(([, , country]) => withRegions.has(country))
    .map(([key, name, country, code]) => [key, { name, country, short: country === 'US' ? code : country === 'CA' ? canada[code] : undefined }]));

function endingOf(country, region) {
    const { name, iso3 } = countries.get(country);
    const parts = region ? [region.short ?? region.name, name] : [name];
    const words = [...parts, region?.name, country, iso3, ...(nicknames[country] ?? [])];
    const label = parts.map(part => `, ${part}`).join('');
    return endingIndex(label, [label, plain([...new Set(words.filter(Boolean))].join(' ')).toLowerCase()]);
}

const places = new Map();
function add(name, others, ids, ending, people) {
    const label = name + ending;
    if (places.has(label)) return;
    const spellings = [...new Set([plain(name), ...others])].filter(other => other && other !== name);
    // A bar comes before each, except the name as people type it.
    const spelled = spellings.map(other => (other === plain(name) ? other : `|${other}`)).join('');
    const line = [name, spelled, ids.map(id => zoneIndex(id)).join(), ending].join('\t');
    // The app looks a match up in a lowercase copy by its position.
    if (line.toLowerCase().length !== line.length) throw new Error(`Lowercase changes the length of ${name}`);
    places.set(label, { line, people });
}

const isTown = row => !['PPLH', 'PPLQ', 'PPLW'].includes(row[7]);
const cities = unzip('cities5000.zip', 'cities5000.txt').filter(isTown).sort((a, b) => b[14] - a[14]);

const zonesByCountry = Map.groupBy(rowsOf(readFileSync('/usr/share/zoneinfo/zone.tab', 'utf8')), ([country]) => country);
const nowhere = endingIndex('', ['', '']);
for (const [code, rows] of zonesByCountry) {
    const { name, people } = countries.get(code);
    add(name, nicknames[code] ?? [], rows.map(row => row[2]), nowhere, people);
}

// Jakarta's "New York van Java" should not come up for New York.
const bigNames = new Set(cities.filter(row => row[14] > 100_000).map(row => row[2]).concat('New York'));
const isNickname = (other, ascii) => other.split(' ')
    .some((_, i, words) => i > 0 && words.slice(0, i).join(' ') !== ascii && bigNames.has(words.slice(0, i).join(' ')));

for (const row of cities) {
    const [, name, ascii, others, , , , , country, , region] = row;
    const people = +row[14];
    const known = people > 300_000 ? others.split(',').filter(other => /^[A-Za-z .'-]{2,24}$/.test(other) && !isNickname(other, ascii)) : [];
    const state = regions.get(`${country}.${region}`);
    const ending = endingOf(country, state?.name === name ? undefined : state);
    add(name.replaceAll('İ', 'I'), [ascii, ...known], [row[17]], ending, people);
}

for (const [key, towns] of Map.groupBy(cities, row => `${row[8]}.${row[10]}`)) {
    const region = regions.get(key);
    if (!region) continue;
    const people = towns.reduce((sum, row) => sum + +row[14], 0);
    // An eighth keeps a city above the state that shares its name.
    add(region.name, [region.short], [...new Set(towns.map(row => row[17]))], endingOf(region.country), people / 8);
}

// The zip code list has no zones, so each takes its nearest town's.
const townsByState = Map.groupBy(unzip('cities500.zip', 'cities500.txt').filter(row => row[8] === 'US'), row => row[10]);
const nearestZone = (state, lat, lon) => {
    const scale = Math.cos(lat * Math.PI / 180);
    let best, least = Infinity;
    for (const row of townsByState.get(state)) {
        const distance = (row[4] - lat) ** 2 + ((row[5] - lon) * scale) ** 2;
        if (distance < least) [best, least] = [row[17], distance];
    }
    return best;
};
const zips = unzip('zip/US.zip', 'US.txt').filter(row => townsByState.has(row[4]))
    .map(row => ({ code: row[1], town: row[2], ending: endingOf('US', regions.get(`US.${row[4]}`)), zone: nearestZone(row[4], +row[9], +row[10]) }));
for (const { town, ending, zone } of zips) {
    // Such as New York, which is already listed as New York City.
    if (!places.has(`${town} City${ending}`)) add(town, [], [zone], ending, 0);
}
for (const { code, town, ending, zone } of zips) add(`${code}, ${town}`, [], [zone], ending, -1);

const lines = [...places.values()].sort((a, b) => b.people - a.people).map(place => place.line);
process.stdout.write(`${JSON.stringify({ zones, endings })}\n${lines.join('\n')}\n`);
