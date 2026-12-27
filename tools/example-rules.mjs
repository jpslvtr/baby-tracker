// Writes access rules for the example family, for tests on GitHub. Fails rather
// than replace a family's own.
import { writeFileSync } from 'node:fs';
import { firestoreRules } from './rules.mjs';

writeFileSync('firestore.rules', firestoreRules(['owner@example.com'], true), { flag: 'wx' });
