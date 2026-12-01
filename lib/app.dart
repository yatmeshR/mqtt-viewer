import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/connection_controller.dart';
import 'providers/messages_controller.dart';
import 'providers/profiles_controller.dart';
import 'providers/settings_controller.dart';
import 'screens/connection_screen.dart';
import 'theme/nms_theme.dart';

/// The root widget. Controllers are created by the caller (see `main.dart`)
/// so tests can substitute fakes.
class MqttViewerApp extends StatelessWidget {
  const MqttViewerApp({
    super.key,
    required this.settings,
    required this.profiles,
    required this.connection,
    required this.messages,
    this.webFonts = true,
  });

  final SettingsController settings;
  final ProfilesController profiles;
  final ConnectionController connection;
  final MessagesController messages;

  /// Set false in tests: fonts are fetched over the network on first use.
  final bool webFonts;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<ProfilesController>.value(value: profiles),
        ChangeNotifierProvider<ConnectionController>.value(value: connection),
        ChangeNotifierProvider<MessagesController>.value(value: messages),
      ],
      child: Consumer<SettingsController>(
        builder: (context, settings, _) => MaterialApp(
          title: 'MQTT Viewer',
          debugShowCheckedModeBanner: false,
          theme: NmsThemeData.light(webFonts: webFonts),
          darkTheme: NmsThemeData.dark(webFonts: webFonts),
          themeMode: settings.themeMode,
          home: const ConnectionScreen(),
        ),
      ),
    );
  }
}
