import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_list.dart';
import 'host_store.dart';
import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'platform/session_keep_alive.dart';
import 'settings_store.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final settings = SettingsController();
  await settings.load();
  runApp(MainApp(settingsController: settings));
}

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    this.store,
    this.settingsController,
    this.keyVault,
    this.keepAliveBridge,
  });

  final HostStore? store;
  final SettingsController? settingsController;
  final KeyVault? keyVault;
  final SessionKeepAliveBridge? keepAliveBridge;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  late final HostStore _store = widget.store ?? HostStore();
  late final KeyVault _keyVault = widget.keyVault ?? KeyVault();
  late final SettingsController _settings =
      widget.settingsController ?? SettingsController();
  late final bool _ownsSettings = widget.settingsController == null;

  @override
  void initState() {
    super.initState();
    if (_ownsSettings) {
      unawaited(_settings.load());
    }
  }

  @override
  void dispose() {
    if (_ownsSettings) {
      _settings.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final settings = _settings.settings;
        final colorway = settings.colorway;
        return MaterialApp(
          title: 'TermX',
          debugShowCheckedModeBanner: false,
          locale: settings.language.locale,
          supportedLocales: TermxL10n.supportedLocales,
          localizationsDelegates: TermxL10n.localizationsDelegates,
          localeListResolutionCallback: (locales, supported) {
            if (locales != null) {
              for (final loc in locales) {
                if (loc.languageCode == 'zh') return const Locale('zh');
                if (loc.languageCode == 'en') return const Locale('en');
              }
            }
            return const Locale('en');
          },
          theme: TermxTheme.light(colorway),
          darkTheme: TermxTheme.dark(colorway),
          themeMode: settings.themeMode,
          themeAnimationDuration: TermxMotion.of(context, TermxMotion.fast),
          builder: (context, child) {
            final brightness = Theme.of(context).brightness;
            return TermxHapticsScope(
              enabled: settings.hapticFeedback,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: TermxTheme.overlayStyleFor(brightness, colorway),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: HostList(
            store: _store,
            settingsController: _settings,
            keyVault: _keyVault,
            keepAliveBridge: widget.keepAliveBridge,
          ),
        );
      },
    );
  }
}
