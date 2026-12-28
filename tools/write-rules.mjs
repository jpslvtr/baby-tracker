// Writes firestore.rules for a new copy of the app. Any accounts named share
// the family at the top level of the database:
//   npm run rules -- you@example.com partner@example.com
// Fails rather than replace existing rules. To change who is listed, edit
// firestore.rules itself.
import { writeFileSync } from 'node:fs';
import { firestoreRules } from './rules.mjs';

writeFileSync('firestore.rules', firestoreRules(process.argv.slice(2)), { flag: 'wx' });
