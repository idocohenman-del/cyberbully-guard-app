// Round 16: the saved family copy used for the Children tab's start-up paint.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cyberbully_guard/services/family_snapshot.dart';
import 'package:cyberbully_guard/services/offline_cache.dart';
import 'package:cyberbully_guard/services/session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'token': 't', 'role': 'guardian', 'user_id': 'g1'});
    await Session.load();
  });

  test('no saved copy: nothing to paint', () async {
    expect(await FamilySnapshot.cached(), isNull);
    expect(FamilySnapshot.updating.value, isFalse);
  });

  test('saved copy comes back marked as cached', () async {
    const snap = FamilySnapshot(
      inviteCode: 'AB12CD34',
      children: [
        {'id': 'c1', 'first_name': 'Noa', 'last_name': 'L', 'protection': 'on'},
      ],
      registered: [
        {'id': 'r1', 'first_name': 'Noa', 'linked': true},
      ],
    );
    await OfflineCache.saveFamily(snap.toJson());
    final back = await FamilySnapshot.cached();
    expect(back, isNotNull);
    expect(back!.fromCache, isTrue);
    expect(back.inviteCode, 'AB12CD34');
    expect(back.children.single['first_name'], 'Noa');
    expect(back.registered.single['linked'], isTrue);
  });

  test('another account never sees this copy', () async {
    await OfflineCache.saveFamily(const FamilySnapshot(
      inviteCode: 'AB12CD34',
      children: [],
      registered: [],
    ).toJson());
    expect(await FamilySnapshot.cached(), isNotNull); // g1 has it
    // Same phone storage, another signed-in account: the copy is keyed per account.
    await (await SharedPreferences.getInstance()).setString('user_id', 'g2');
    await Session.load();
    expect(await FamilySnapshot.cached(), isNull);
  });
}
