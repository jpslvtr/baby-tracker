// The access rules for the database. "Website" is the family at its top level,
// which began on a website that is gone. The iOS app still opens it.
export function firestoreRules(emails) {
    const list = emails.map(e => `'${e.toLowerCase()}'`).join(', ');
    return `rules_version = '2';

// Only these accounts, and people they invite in the app, can read or write
// the website family's data.
service cloud.firestore {
  match /databases/{database}/documents {
    function isAllowed() {
      return request.auth != null
        && request.auth.token.email_verified == true
        && request.auth.token.email.lower() in [${list}];
    }

    function hasAccess() {
      return isAllowed() || isGuest();
    }

    function isGuest() {
      return request.auth != null
        && exists(/databases/$(database)/documents/guests/$(request.auth.uid));
    }

    match /entries/{id} {
      allow read, write: if hasAccess();
    }
    match /vitaminD/{id} {
      allow read, write: if hasAccess();
    }
    match /meta/{id} {
      allow read, write: if hasAccess();
    }

    // Anyone who signs in can keep a family of their own, separate from the
    // website family and from every other one.
    function signedIn() {
      return request.auth != null;
    }

    function isMember(familyId) {
      return signedIn()
        && request.auth.uid in get(/databases/$(database)/documents/families/$(familyId)).data.memberIds;
    }

    function membersAfter() {
      return request.resource.data.memberIds.toSet();
    }

    function changesOnly(fields) {
      return request.resource.data.diff(resource.data).affectedKeys().hasOnly(fields);
    }

    // Joining deletes the invite in the same step, so it works once.
    function usesUp(code) {
      return !existsAfter(/databases/$(database)/documents/invites/$(code));
    }

    function joinsWithInvite(familyId) {
      let invite = get(/databases/$(database)/documents/invites/$(request.resource.data.joinCode)).data;
      return invite.familyId == familyId
        && invite.expiresAt > request.time
        && usesUp(request.resource.data.joinCode)
        && changesOnly(['memberIds', 'joinCode'])
        && membersAfter() == resource.data.memberIds.toSet().union([request.auth.uid].toSet());
    }

    function isInvited(code) {
      let invite = get(/databases/$(database)/documents/invites/$(code)).data;
      return invite.website == true && invite.expiresAt > request.time && usesUp(code);
    }

    // Whether this same step lets the person in with this invite.
    function isJoiningWith(code) {
      return resource.data.get('website', false) == true
        ? getAfter(/databases/$(database)/documents/guests/$(request.auth.uid)).data.joinCode == code
        : (getAfter(/databases/$(database)/documents/families/$(resource.data.familyId)).data.joinCode == code
          && request.auth.uid in getAfter(/databases/$(database)/documents/families/$(resource.data.familyId)).data.memberIds);
    }

    // People let in to the website family with a code from the app.
    match /guests/{userId} {
      allow create, update: if signedIn() && request.auth.uid == userId
        && request.resource.data.keys().hasOnly(['joinCode'])
        && (isInvited(request.resource.data.joinCode)
          // The phone can resend a change that already went through.
          || request.resource.data == resource.data);
      allow get, delete: if signedIn() && request.auth.uid == userId;
    }

    match /users/{userId} {
      allow read, write: if signedIn() && request.auth.uid == userId;
    }

    match /families/{familyId} {
      allow get: if signedIn() && request.auth.uid in resource.data.memberIds;
      allow create: if signedIn() && request.resource.data.memberIds == [request.auth.uid];
      allow update: if signedIn() && (
        (request.auth.uid in resource.data.memberIds && changesOnly(['settings']))
        || (request.auth.uid in resource.data.memberIds && changesOnly(['memberIds'])
          && membersAfter() == resource.data.memberIds.toSet().difference([request.auth.uid].toSet()))
        || joinsWithInvite(familyId)
        // The phone can resend a change that already went through.
        || request.resource.data == resource.data
      );
      allow delete: if signedIn() && (resource == null || resource.data.memberIds == [request.auth.uid]);

      match /{collection}/{document} {
        allow read, write: if collection in ['entries', 'vitaminD', 'meta'] && isMember(familyId);
      }
    }

    match /invites/{code} {
      allow get: if signedIn();
      allow list: if signedIn() && resource.data.createdBy == request.auth.uid;
      allow delete: if signedIn() && (
        // The phone can resend a change that already went through.
        resource == null
        || resource.data.createdBy == request.auth.uid
        || isJoiningWith(code)
      );
      // Only one kind of invite at a time, so that nobody can use a family of
      // their own to let people in to the website family.
      allow create: if (('website' in request.resource.data)
          ? request.resource.data.website == true
            && !('familyId' in request.resource.data)
            && hasAccess()
          : isMember(request.resource.data.familyId))
        && request.resource.data.createdBy == request.auth.uid
        && request.resource.data.expiresAt <= request.time + duration.value(8, 'd');
    }
  }
}
`;
}
