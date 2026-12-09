import 'package:anibee/screens/home_screen.dart';
import 'package:anibee/services/anilist_service.dart';
import 'package:anibee/settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('genre artwork opens the matching catalogue offline', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (_) async => null,
    );
    final store = await SettingsStore.load();
    final requests = <String>[];
    final anilist = AniListService(
      client: MockClient((req) async {
        requests.add(req.body);
        return http.Response('{"data":{"Page":{"media":[]}}}', 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeScreen(
            store: store,
            anilist: anilist,
            onOpenAnime: (_) {},
            onWatchNow: (_) {},
          ),
        ),
      ),
    );
    final list = find.byType(ListView).first;
    final genre = find.text('Action');
    await tester.scrollUntilVisible(
      genre,
      400,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
    await tester.tap(genre.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.widgetWithText(AppBar, 'Action'), findsOneWidget);
    expect(requests.any((body) => body.contains('Action')), isTrue);
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    expect(
      manifest.listAssets().where((key) => key.startsWith('assets/genres/')),
      hasLength(10),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
