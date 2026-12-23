import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/main.dart';
import 'package:riffrush/screens/album_discovery.dart';
import 'package:riffrush/screens/artist_discovery.dart';
import 'package:riffrush/screens/playlists.dart';
import 'package:riffrush/screens/home.dart';
import 'package:riffrush/widgets/theme.dart';

void main() {
  testWidgets('small mobile home and search remain usable without an account', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RiffRushApp(state: state));
    await tester.pumpAndSettle();
    expect(find.text('RiffRush'), findsOneWidget);
    expect(find.text('搜歌手、专辑、歌单或歌名'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await state.setActiveGame('recoverable');
    await tester.pump();
    expect(find.text('继续上一局'), findsOneWidget);
    await state.setActiveGame(null);
    await tester.pump();
    expect(find.text('继续上一局'), findsNothing);
    await tester.tap(find.text('搜歌手、专辑、歌单或歌名'));
    await tester.pumpAndSettle();
    expect(find.text('搜索专场'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('歌手'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
  testWidgets('large text home does not overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: HomeScreen(state: state),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
  testWidgets(
    'discovery switches between sections and retains them across widths',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(await SharedPreferences.getInstance());
      tester.view.physicalSize = const Size(1320, 880);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: HomeScreen(state: state),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StudioCover), findsOneWidget);
      for (final label in ['创建房间', '加入房间', '开玩', '发现', '排行榜']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      for (final label in ['歌单', '歌手', '专辑', '我的歌单']) {
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      expect(find.byType(ArtistDiscoveryScreen), findsNothing);
      await tester.tap(find.text('歌手'));
      await tester.pumpAndSettle();
      final artistTab = tester.state(find.byType(ArtistDiscoveryScreen));

      await tester.tap(find.text('专辑'));
      await tester.pumpAndSettle();
      expect(find.byType(AlbumDiscoveryScreen), findsOneWidget);
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      final categories = ['歌单', '歌手', '专辑']
          .map((title) => tester.getCenter(find.text(title).hitTestable()).dy)
          .toSet();
      expect(categories, hasLength(1));
      await tester.tap(find.text('歌手'));
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(ArtistDiscoveryScreen)), same(artistTab));
      await tester.tap(find.text('我的歌单'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PlaylistScreen>(find.byType(PlaylistScreen)).personal,
        isTrue,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(ArtistDiscoveryScreen)), same(artistTab));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );
}
