// Checks who the generated access rules let in. Run with npm run test:rules.
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
    arrayRemove, arrayUnion, collection, deleteDoc, doc, getDoc, getDocs, query,
    setDoc, setLogLevel, Timestamp, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { firestoreRules } from './rules.mjs';

setLogLevel('silent');

let env;
const daysFromNow = days => Timestamp.fromMillis(Date.now() + days * 86_400_000);
const signedIn = uid => env.authenticatedContext(uid).firestore();
const owner = () => env.authenticatedContext('owner', { email: 'owner@example.com', email_verified: true }).firestore();

function join(db, uid, code) {
    const batch = writeBatch(db);
    batch.update(doc(db, 'families/f1'), { memberIds: arrayUnion(uid), joinCode: code });
    batch.set(doc(db, `users/${uid}`), { familyId: 'f1' });
    batch.delete(doc(db, `invites/${code}`));
    return batch.commit();
}

function joinWebsite(db, uid, code) {
    const batch = writeBatch(db);
    batch.set(doc(db, `guests/${uid}`), { joinCode: code });
    batch.delete(doc(db, `invites/${code}`));
    return batch.commit();
}

before(async () => {
    env = await initializeTestEnvironment({
        projectId: 'demo-burp-log',
        firestore: { rules: firestoreRules(['owner@example.com'], true) },
    });
});
after(() => env.cleanup());

// Ann has family f1. The website's data sits at the top level.
beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async context => {
        const db = context.firestore();
        await setDoc(doc(db, 'entries/old'), { type: 'Diaper' });
        await setDoc(doc(db, 'meta/lastChange'), { nonce: 'a' });
        await setDoc(doc(db, 'families/f1'), { memberIds: ['ann'], settings: {} });
        await setDoc(doc(db, 'families/f1/entries/e1'), { type: 'Diaper' });
        await setDoc(doc(db, 'invites/GOODCODE'), { familyId: 'f1', createdBy: 'ann', expiresAt: daysFromNow(1) });
        await setDoc(doc(db, 'invites/OLDCODE1'), { familyId: 'f1', createdBy: 'ann', expiresAt: daysFromNow(-1) });
        await setDoc(doc(db, 'invites/WEBSITE1'), { website: true, createdBy: 'owner', expiresAt: daysFromNow(1) });
        await setDoc(doc(db, 'invites/WEBSITE0'), { website: true, createdBy: 'owner', expiresAt: daysFromNow(-1) });
        await setDoc(doc(db, 'invites/OTHERFAM'), { familyId: 'f2', createdBy: 'zed', expiresAt: daysFromNow(1) });
    });
});

test('a listed account can use the website data', async () => {
    const db = owner();
    await assertSucceeds(getDocs(collection(db, 'entries')));
    await assertSucceeds(setDoc(doc(db, 'entries/new'), { type: 'Pump' }));
    await assertSucceeds(setDoc(doc(db, 'meta/settings'), { settings: {} }));
    await assertSucceeds(setDoc(doc(db, 'vitaminD/2026-01-01'), { given: true }));
});

test('a listed account cannot read app families', async () => {
    const db = owner();
    await assertFails(getDoc(doc(db, 'families/f1')));
    await assertFails(getDocs(collection(db, 'families/f1/entries')));
});

test('nobody else can touch the website data', async () => {
    const unverified = env.authenticatedContext('x', { email: 'owner@example.com', email_verified: false }).firestore();
    for (const db of [signedIn('ann'), unverified, env.unauthenticatedContext().firestore()]) {
        await assertFails(getDoc(doc(db, 'entries/old')));
        await assertFails(getDoc(doc(db, 'meta/lastChange')));
        await assertFails(setDoc(doc(db, 'entries/x'), {}));
    }
});

test('a current website invite lets one person use the website data', async () => {
    const db = signedIn('bob');
    const guest = doc(db, 'guests/bob');
    for (const code of ['WEBSITE0', 'GOODCODE', 'NOSUCHXX']) await assertFails(joinWebsite(db, 'bob', code));
    await assertFails(setDoc(guest, {}));
    await assertFails(setDoc(guest, { joinCode: 'WEBSITE1' }));
    await assertFails(joinWebsite(db, 'zed', 'WEBSITE1'));
    await assertFails(deleteDoc(doc(db, 'invites/WEBSITE1')));
    await assertFails(getDocs(collection(db, 'entries')));
    await assertSucceeds(joinWebsite(db, 'bob', 'WEBSITE1'));
    await assertSucceeds(joinWebsite(db, 'bob', 'WEBSITE1'));
    await assertFails(joinWebsite(signedIn('cat'), 'cat', 'WEBSITE1'));
    await assertSucceeds(getDoc(guest));
    await assertSucceeds(getDocs(collection(db, 'entries')));
    await assertSucceeds(setDoc(doc(db, 'entries/new'), { type: 'Pump' }));
    await assertFails(getDoc(doc(db, 'families/f1')));
    await assertFails(getDocs(collection(db, 'guests')));
    await assertSucceeds(deleteDoc(guest));
    await assertFails(getDocs(collection(db, 'entries')));
});

test('a website invite does not open other families', async () => {
    await assertFails(join(signedIn('bob'), 'bob', 'WEBSITE1'));
});

test('only people with website access can invite others to it', async () => {
    const invite = (createdBy, days) => ({ website: true, createdBy, expiresAt: daysFromNow(days) });
    await assertSucceeds(setDoc(doc(owner(), 'invites/NEWCODE1'), invite('owner', 7)));
    await assertFails(setDoc(doc(owner(), 'invites/NEWCODE2'), invite('owner', 30)));
    const ann = signedIn('ann');
    await assertFails(setDoc(doc(ann, 'invites/NEWCODE3'), invite('ann', 7)));
    await assertFails(setDoc(doc(ann, 'invites/NEWCODE4'), { ...invite('ann', 7), familyId: 'f1' }));
    await assertFails(setDoc(doc(ann, 'invites/GOODCODE'), { website: true }, { merge: true }));
});

test('without app sign-ups, only listed accounts have access', async () => {
    const strict = await initializeTestEnvironment({
        projectId: 'demo-burp-log-strict',
        firestore: { rules: firestoreRules(['owner@example.com'], false) },
    });
    const listed = strict.authenticatedContext('owner', { email: 'owner@example.com', email_verified: true }).firestore();
    const other = strict.authenticatedContext('bob').firestore();
    await assertSucceeds(getDocs(collection(listed, 'entries')));
    await assertFails(getDocs(collection(other, 'entries')));
    await assertFails(setDoc(doc(other, 'guests/bob'), { joinCode: 'WEBSITE1' }));
    await strict.cleanup();
});

test('anyone signed in can start a family of their own', async () => {
    const db = signedIn('bob');
    const batch = writeBatch(db);
    batch.set(doc(db, 'families/f9'), { memberIds: ['bob'], settings: {} });
    batch.set(doc(db, 'users/bob'), { familyId: 'f9' });
    await assertSucceeds(batch.commit());
    await assertSucceeds(setDoc(doc(db, 'families/f9/entries/a'), { type: 'Pump' }));
    await assertFails(setDoc(doc(db, 'families/f8'), { memberIds: ['bob', 'ann'] }));
});

test('people outside a family are locked out', async () => {
    const db = signedIn('bob');
    await assertSucceeds(setDoc(doc(db, 'users/bob'), { familyId: 'f1' }));
    await assertFails(getDoc(doc(db, 'families/f1')));
    await assertFails(getDocs(collection(db, 'families')));
    await assertFails(getDocs(collection(db, 'families/f1/entries')));
    await assertFails(setDoc(doc(db, 'families/f1/entries/x'), {}));
    await assertFails(updateDoc(doc(db, 'families/f1'), { memberIds: arrayUnion('bob') }));
});

test('a member can change settings and entries, and cannot add people', async () => {
    const db = signedIn('ann');
    await assertSucceeds(setDoc(doc(db, 'families/f1'), { settings: { unit: 'ml' } }, { merge: true }));
    await assertSucceeds(deleteDoc(doc(db, 'families/f1/entries/e1')));
    await assertFails(updateDoc(doc(db, 'families/f1'), { memberIds: arrayUnion('zed') }));
    await assertFails(setDoc(doc(db, 'families/f1/secrets/x'), {}));
});

test('a current invite for the family lets one person in', async () => {
    const db = signedIn('bob');
    for (const code of ['OLDCODE1', 'OTHERFAM', 'NOSUCHXX']) await assertFails(join(db, 'bob', code));
    const family = doc(db, 'families/f1');
    await assertFails(updateDoc(family, { memberIds: arrayUnion('bob', 'zed'), joinCode: 'GOODCODE' }));
    await assertFails(updateDoc(family, { memberIds: ['bob'], joinCode: 'GOODCODE' }));
    await assertFails(updateDoc(family, { memberIds: arrayUnion('bob'), joinCode: 'GOODCODE', settings: { x: 1 } }));
    await assertFails(updateDoc(family, { memberIds: arrayUnion('bob'), joinCode: 'GOODCODE' }));
    await assertFails(deleteDoc(doc(db, 'invites/GOODCODE')));
    await assertSucceeds(join(db, 'bob', 'GOODCODE'));
    await assertSucceeds(join(db, 'bob', 'GOODCODE'));
    await assertFails(join(signedIn('cat'), 'cat', 'GOODCODE'));
    await assertSucceeds(getDocs(collection(db, 'families/f1/entries')));
});

test('only members can invite, for at most a week', async () => {
    const invite = (createdBy, days) => ({ familyId: 'f1', createdBy, expiresAt: daysFromNow(days) });
    await assertSucceeds(setDoc(doc(signedIn('ann'), 'invites/NEWCODE1'), invite('ann', 7)));
    await assertFails(setDoc(doc(signedIn('ann'), 'invites/NEWCODE2'), invite('ann', 30)));
    await assertFails(setDoc(doc(signedIn('bob'), 'invites/NEWCODE3'), invite('bob', 7)));
    await assertFails(getDocs(collection(signedIn('bob'), 'invites')));
    await assertSucceeds(getDocs(query(collection(signedIn('ann'), 'invites'), where('createdBy', '==', 'ann'))));
});

test('a member can leave, the last one can delete the family, and both can repeat', async () => {
    const ann = signedIn('ann');
    const bob = signedIn('bob');
    await join(bob, 'bob', 'GOODCODE');
    await assertFails(deleteDoc(doc(bob, 'families/f1')));
    await assertFails(updateDoc(doc(bob, 'families/f1'), { memberIds: arrayRemove('ann') }));
    await assertSucceeds(updateDoc(doc(bob, 'families/f1'), { memberIds: arrayRemove('bob') }));
    await assertFails(getDocs(collection(bob, 'families/f1/entries')));
    await assertSucceeds(updateDoc(doc(bob, 'families/f1'), { memberIds: arrayRemove('bob') }));
    await assertSucceeds(deleteDoc(doc(ann, 'families/f1/entries/e1')));
    await assertSucceeds(deleteDoc(doc(ann, 'invites/GOODCODE')));
    await assertSucceeds(deleteDoc(doc(ann, 'families/f1')));
    await assertSucceeds(deleteDoc(doc(ann, 'families/f1')));
});
