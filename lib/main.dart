import 'package:flutter/material.dart';

import 'app.dart';
import 'providers/profiles_controller.dart';
import 'providers/sessions_controller.dart';
import 'providers/settings_controller.dart';
import 'services/profile_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Every connection is its own session; the controller creates their
  // clients on demand.
  final sessions = SessionsController();
  final profiles = ProfilesController(SecureProfileRepository());
  final settings = SettingsController();

  // Load before the first frame so the saved theme doesn't flash.
  await Future.wait([settings.load(), profiles.load()]);

  runApp(
    MqttViewerApp(settings: settings, profiles: profiles, sessions: sessions),
  );
}
