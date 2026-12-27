import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/entry.dart';
import '../models/family_settings.dart';
import 'family_clock.dart';

/// A message that is safe to show as is.
class UserFacingError implements Exception {
  const UserFacingError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Where one family's data lives. The website keeps its single family at the
/// top level of the database; every other family has its own document.
class Family {
  Family.website(FirebaseFirestore db)
    : id = null,
      _settings = db.doc('meta/settings'),
      entries = db.collection('entries'),
      vitaminD = db.collection('vitaminD'),
      _marker = db.doc('meta/lastChange');

  Family.shared(FirebaseFirestore db, String familyId)
    : id = familyId,
      _settings = db.doc('families/$familyId'),
      entries = db.collection('families/$familyId/entries'),
      vitaminD = db.collection('families/$familyId/vitaminD'),
      _marker = db.doc('families/$familyId/meta/lastChange');

  /// Null for the website's family.
  final String? id;

  /// Where its data starts. Empty for the website's family.
  String get path => id == null ? '' : 'families/$id';
  final CollectionReference<Map<String, dynamic>> entries;
  final CollectionReference<Map<String, dynamic>> vitaminD;
  final DocumentReference<Map<String, dynamic>> _settings;
  final DocumentReference<Map<String, dynamic>> _marker;

  /// Its accounts are listed outside the app, and others can join by code.
  bool get isWebsite => id == null;
}

/// How long to wait for the server before saying that it does not answer.
const answerLimit = Duration(seconds: 20);

class FamilyStore {
  FamilyStore(this._db);

  final FirebaseFirestore _db;

  static const _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const _inviteLifetime = Duration(days: 7);

  /// A whole history takes longer than one answer.
  static const _exportLimit = Duration(seconds: 60);
  final _random = Random.secure();

  String _randomCode(int length) => [
    for (var i = 0; i < length; i++)
      _codeAlphabet[_random.nextInt(_codeAlphabet.length)],
  ].join();

  DocumentReference<Map<String, dynamic>> _userDoc(User user) =>
      _db.doc('users/${user.uid}');

  /// Exists for people who joined the website's family with a code.
  DocumentReference<Map<String, dynamic>> _guestDoc(User user) =>
      _db.doc('guests/${user.uid}');

  /// Null when this person has not created or joined a family yet.
  Future<Family?> familyOf(User user) async {
    // Asked together, to wait for the server once.
    final (userDoc, usesWebsite) = await (
      _userDoc(user).get(),
      _canReadWebsite(),
    ).wait.timeout(answerLimit);
    final familyId = userDoc.data()?['familyId'];
    if (familyId is String) return Family.shared(_db, familyId);
    return usesWebsite ? Family.website(_db) : null;
  }

  /// True only for the website's listed accounts and the people they invite.
  Future<bool> _canReadWebsite() async {
    try {
      await _db.doc('meta/lastChange').get();
      return true;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return false;
      rethrow;
    }
  }

  /// The family with this [Family.path].
  Family familyAt(String path) => path.isEmpty
      ? Family.website(_db)
      : Family.shared(_db, path.split('/').last);

  /// Null when the family has no settings yet. While offline, missing settings
  /// may only mean that this phone has not loaded them, so that sends nothing.
  Stream<FamilySettings?> watchSettings(Family family) => family._settings
      .snapshots(includeMetadataChanges: true)
      .where((doc) => doc.exists || !doc.metadata.isFromCache)
      .map((doc) {
        final settings = doc.data()?['settings'];
        return FamilySettings.tryParse(
          settings is Map ? Map<String, dynamic>.from(settings) : null,
        );
      });

  /// A write waits for as long as the phone is offline, and still goes through
  /// later, so this fails first when there is no connection.
  Future<void> _requireConnection(User user) =>
      _userDoc(user)
          .get(const GetOptions(source: Source.server))
          .timeout(answerLimit);

  Future<Family> createFamily(User user, FamilySettings settings) async {
    await _requireConnection(user);
    final family = Family.shared(_db, _db.collection('families').doc().id);
    final batch = _db.batch()
      ..set(family._settings, {
        'memberIds': [user.uid],
        'settings': settings.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(_userDoc(user), {'familyId': family.id});
    await batch.commit().timeout(answerLimit);
    return family;
  }

  /// Sends only what differs from [saved], so that it does not undo what
  /// someone else changed in the meantime.
  Future<void> saveSettings(
    Family family,
    FamilySettings settings, {
    FamilySettings? saved,
  }) {
    final before = saved?.toMap();
    return family._settings.set({
      'settings': {
        for (final MapEntry(:key, :value) in settings.toMap().entries)
          if (before == null || jsonEncode(before[key]) != jsonEncode(value))
            key: value,
      },
    }, SetOptions(merge: true));
  }

  /// Whether any bottle names this formula brand.
  Future<bool> isBrandUsed(Family family, String brand) async {
    Future<bool> finds(Query<Map<String, dynamic>> query) async =>
        (await query
                .limit(1)
                .get(const GetOptions(source: Source.server))
                .timeout(answerLimit))
            .docs
            .isNotEmpty;
    final (byField, byNote) = await (
      finds(family.entries.where('formulaType', isEqualTo: brand)),
      // Older bottles only name the brand in the first line of the notes.
      finds(
        family.entries
            .where('notes', isGreaterThanOrEqualTo: brand)
            .where('notes', isLessThan: '$brand\n\uf8ff'),
      ),
    ).wait;
    return byField || byNote;
  }

  /// False once the phone has lost its connection.
  Stream<bool> watchIsCurrent(Family family) => family._settings
      .snapshots(includeMetadataChanges: true)
      .map((doc) => !doc.metadata.isFromCache)
      .distinct();

  /// Whether this person joined the website's family with a code.
  Stream<bool> watchIsGuest(User user) =>
      _guestDoc(user).snapshots().map((doc) => doc.exists);

  Future<String> createInvite(User user, Family family) async {
    final code = _randomCode(8);
    await _db.doc('invites/$code').set({
      if (family.isWebsite) 'website': true else 'familyId': family.id,
      'createdBy': user.uid,
      'expiresAt': Timestamp.fromDate(DateTime.now().add(_inviteLifetime)),
    });
    return code;
  }

  Future<Family> joinFamily(User user, String typedCode) async {
    const invalid = UserFacingError(
      'That code is not valid, was already used or has expired. '
      'Ask for a new one.',
    );
    final code = typedCode.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (code.length != 8) throw invalid;

    final inviteDoc = _db.doc('invites/$code');
    final invite =
        (await inviteDoc
                .get(const GetOptions(source: Source.server))
                .timeout(answerLimit))
            .data();
    final familyId = invite?['familyId'];
    // Each code lets one person in, so it goes away in the same step.
    final batch = _db.batch()..delete(inviteDoc);
    final Family family;
    if (invite?['website'] == true) {
      family = Family.website(_db);
      batch.set(_guestDoc(user), {'joinCode': code});
    } else if (familyId is String) {
      family = Family.shared(_db, familyId);
      batch
        ..update(family._settings, {
          'memberIds': FieldValue.arrayUnion([user.uid]),
          'joinCode': code,
        })
        ..set(_userDoc(user), {'familyId': familyId});
    } else {
      throw invalid;
    }
    try {
      await batch.commit().timeout(answerLimit);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        throw invalid;
      }
      rethrow;
    }
    return family;
  }

  /// Removes this person. The last member to leave deletes the family's data.
  Future<void> leaveFamily(User user, Family family) async {
    if (family.isWebsite) return _stopBeingGuest(user);
    final members =
        (await family._settings
                .get(const GetOptions(source: Source.server))
                .timeout(answerLimit))
            .data()?['memberIds'];
    final isLast = members is List && members.length <= 1;
    // Both changes land together, so nobody is left half in a family.
    final leave = _db.batch()..delete(_userDoc(user));
    if (isLast) {
      await _deleteAll(family.entries);
      await _deleteAll(family.vitaminD);
      await family._marker.delete().timeout(answerLimit);
      await _deleteAll(
        _db.collection('invites').where('createdBy', isEqualTo: user.uid),
      );
      leave.delete(family._settings);
    } else {
      leave.update(family._settings, {
        'memberIds': FieldValue.arrayRemove([user.uid]),
      });
    }
    await leave.commit().timeout(answerLimit);
  }

  Future<void> _stopBeingGuest(User user) async {
    try {
      await _guestDoc(user).delete().timeout(answerLimit);
    } on FirebaseException catch (error) {
      // Without app sign-ups there are no guests, and the rules refuse this.
      if (error.code != 'permission-denied') rethrow;
    }
  }

  Future<void> _deleteAll(Query<Map<String, dynamic>> query) async {
    while (true) {
      final page = await query
          .limit(400)
          .get(const GetOptions(source: Source.server))
          .timeout(answerLimit);
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in page.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit().timeout(answerLimit);
    }
  }

  static List<Entry> _parse(QuerySnapshot<Map<String, dynamic>> snapshot) => [
    for (final doc in snapshot.docs) ?Entry.tryParse(doc.id, doc.data()),
  ];

  static Query<Map<String, dynamic>> _between(
    Family family,
    DateTime from,
    DateTime to,
  ) => family.entries
      .where('startTime', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
      .where('startTime', isLessThan: Timestamp.fromDate(to))
      .orderBy('startTime', descending: true);

  Stream<List<Entry>> watchBetween(Family family, DateTime from, DateTime to) =>
      _between(family, from, to).snapshots().map(_parse);

  /// Fails while offline, because the phone may not have every entry.
  Future<List<Entry>> allBetween(
    Family family,
    DateTime from,
    DateTime to,
  ) async => _parse(
    await _between(
      family,
      from,
      to,
    ).get(const GetOptions(source: Source.server)).timeout(_exportLimit),
  );

  /// What was logged lately, which is much quicker to find than the latest
  /// entries of one type.
  Stream<List<Entry>> watchRecent(Family family, FamilyClock clock) {
    final (:from, :to) = clock.recentDays;
    return watchBetween(family, from, to);
  }

  /// Newest first. [type] is the stored type name.
  Stream<List<Entry>> watchLatest(
    Family family,
    String type,
    int count, {
    DateTime? before,
  }) => family.entries
      .where('type', isEqualTo: type)
      .where(
        'startTime',
        isLessThan: before == null ? null : Timestamp.fromDate(before),
      )
      .orderBy('startTime', descending: true)
      .limit(count)
      .snapshots()
      .map(_parse);

  static Query<Map<String, dynamic>> _vitaminDBetween(
    Family family,
    CalendarDay from,
    CalendarDay to,
  ) => family.vitaminD
      .where(FieldPath.documentId, isGreaterThanOrEqualTo: '$from')
      .where(FieldPath.documentId, isLessThanOrEqualTo: '$to');

  static Set<CalendarDay> _parseDays(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) => {
    for (final doc in snapshot.docs)
      if (doc.data()['given'] == true) ?CalendarDay.tryParse(doc.id),
  };

  /// The days it was given, counting both [from] and [to].
  Stream<Set<CalendarDay>> watchVitaminD(
    Family family,
    CalendarDay from,
    CalendarDay to,
  ) => _vitaminDBetween(family, from, to).snapshots().map(_parseDays);

  /// Fails while offline, like [allBetween].
  Future<Set<CalendarDay>> allVitaminD(
    Family family,
    CalendarDay from,
    CalendarDay to,
  ) async => _parseDays(
    await _vitaminDBetween(
      family,
      from,
      to,
    ).get(const GetOptions(source: Source.server)).timeout(_exportLimit),
  );

  Future<void> setVitaminD(Family family, CalendarDay day, bool given) =>
      _write(
        family,
        (batch) => batch.set(family.vitaminD.doc('$day'), {
          'given': given,
          'date': Timestamp.now(),
        }),
      );

  /// Completes once the server has the entry. Offline, the entry still shows
  /// right away and uploads later, so callers should not block on this.
  Future<void> save(Family family, Entry entry) => _write(family, (batch) {
    if (entry.id.isEmpty) {
      batch.set(family.entries.doc(), entry.toMap());
    } else {
      batch.update(family.entries.doc(entry.id), entry.toMap());
    }
  });

  Future<void> delete(Family family, Entry entry) =>
      _write(family, (batch) => batch.delete(family.entries.doc(entry.id)));

  /// The website refreshes when it sees the marker change.
  Future<void> _write(Family family, void Function(WriteBatch) change) {
    final batch = _db.batch();
    change(batch);
    batch.set(family._marker, {
      'at': FieldValue.serverTimestamp(),
      'by': 'ios',
      'nonce': _randomCode(12),
    });
    return batch.commit();
  }
}
