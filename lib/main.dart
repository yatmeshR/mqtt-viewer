import 'package:flutter/material.dart';

import 'app.dart';
import 'providers/connection_controller.dart';
import 'providers/messages_controller.dart';
import 'providers/profiles_controller.dart';
import 'providers/settings_controller.dart';
import 'services/mqtt_service.dart';
import 'services/profile_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final service = MqttClientService();
  final messages = MessagesController(service.messages);
  final connection = ConnectionController(
    service,
    onSessionStart: messages.reset, // a new connection starts a clean log
  );
  final profiles = ProfilesController(SecureProfileRepository());
  final settings = SettingsController();

  // Load before the first frame so the saved theme doesn't flash.
  await Future.wait([settings.load(), profiles.load()]);

  runApp(
    MqttViewerApp(
      settings: settings,
      profiles: profiles,
      connection: connection,
      messages: messages,
    ),
  );
}
