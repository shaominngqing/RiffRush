import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/app_state.dart';
import 'screens/home.dart';
import 'widgets/theme.dart';
import 'package:flutter/services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    final font = FontLoader('RiffPreviewCJK')
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Preview.woff2'));
    await font.load();
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'Noto Sans SC',
      ], await rootBundle.loadString('assets/fonts/OFL-NotoSansSC.txt'));
    });
  }
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Bricolage Grotesque',
    ], await rootBundle.loadString('assets/fonts/OFL-BricolageGrotesque.txt'));
  });
  SharedPreferences.setPrefix('flutter.riffrush.player.');
  final preferences = await SharedPreferences.getInstance();
  runApp(RiffRushApp(state: AppState(preferences)));
}

class RiffRushApp extends StatelessWidget {
  final AppState state;
  const RiffRushApp({super.key, required this.state});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RiffRush',
    debugShowCheckedModeBanner: false,
    theme: riffTheme(),
    home: LaunchGate(child: HomeScreen(state: state)),
  );
}
