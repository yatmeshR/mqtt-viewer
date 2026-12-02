# MQTT Viewer

A Flutter app that connects to an MQTT broker and shows what is happening on it, live: messages, a topic tree, numeric charts, and a publish form. It runs on Android, iOS, Windows, macOS and the web from one codebase.

<p align="center"><img src="assets/logo/logo.png" width="96" alt="MQTT Viewer logo"></p>

## Screenshots

<p align="center">
  <img src="docs/screenshots/01-connect.jpg" width="19%" alt="Connection screen">
  <img src="docs/screenshots/02-messages.jpg" width="19%" alt="Live message list">
  <img src="docs/screenshots/03-topics.jpg" width="19%" alt="Topic tree filtered by search">
  <img src="docs/screenshots/04-chart.jpg" width="19%" alt="Live chart of a numeric topic">
  <img src="docs/screenshots/05-dark.jpg" width="19%" alt="Dark theme with JSON, text and hex payloads">
</p>

<p align="center"><sub>Connect · live messages · topic tree with search · numeric chart · dark theme (JSON, text and hex payloads).
Captured from the web build with sample data.</sub></p>

## Features

**Connect**
- Host, port, username, password (hidden, with show/hide), client ID (auto-generated, editable).
- Toggles for TLS and WebSocket (with a configurable path, default `/mqtt`).
- Optional "Allow untrusted certificate" for self-signed brokers (off by default, desktop and mobile only).
- Several saved connections. Host, port, username and the other non-secret settings are stored in `shared_preferences`; **the password is stored only in `flutter_secure_storage`**.
- Clear error messages: wrong credentials, not authorized, host unreachable, TLS failure, timeout, WebSocket failure.
- The password is never logged, never written to preferences, and never included in error text.

**Watch**
- **Several brokers at once.** Each connection is its own session (its own client, message log, topic tree, subscriptions, pause and filter state). A switcher under the title bar shows every open connection with a status dot; tap "+" to add another, or the "x" on a chip to disconnect just that one. Up to 5 can be open at once. If a second connection reuses a client ID, the app gives it a fresh one so the two do not kick each other off the broker.
- Connection status (connected, reconnecting, disconnected) with automatic reconnect and resubscribe.
- Live message list, newest first, capped at the last 1000: topic, payload, QoS, retained flag, timestamp.
- Topic tree showing the latest value of every topic, updating live.
- Search by topic or payload text, across both the list and the tree.
- Pause / resume (messages received while paused are held and applied on resume), clear, and copy payload.
- JSON is pretty-printed; payloads that are not text are shown as a hex dump.
- Tap a numeric topic to see a live line chart of its recent values.
- Subscribe to extra topic filters and unsubscribe at runtime.

**Publish**
- Topic, payload, QoS 0/1/2 and retain.

**Also**
- Light and dark themes (follows the system by default).
- Responsive layout, capped at 1200 px on wide screens.

## Run it

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable, Dart 3.11 or newer).

```sh
flutter pub get
flutter run -d windows     # Windows desktop
flutter run -d macos       # macOS desktop (on a Mac)
flutter run -d chrome      # web
flutter run -d <device>    # an Android or iOS device or emulator; list them with `flutter devices`
```

Build release artefacts:

```sh
flutter build apk --release       # Android APK
flutter build appbundle           # Android App Bundle
flutter build ios                 # iOS (on a Mac, needs signing)
flutter build windows
flutter build macos
flutter build web
```

### Build notes

- **Windows long paths:** Windows and Android builds fail if the project path is longer than about 260 characters. Keep the project in a short folder such as `C:\dev\mqtt_viewer`.
- **Android and Java:** the Gradle wrapper is set to 9.1.0 with Android Gradle Plugin 8.13, which supports the Java 25 bundled with recent Android Studio. Older JDKs also work.
- **The release APK is signed with the debug key.** Configure your own signing before publishing to a store.
- **iOS and macOS:** the iOS app declares a local-network usage description so it can reach brokers on your LAN. The macOS app has the outgoing-network entitlement and uses the classic keychain for passwords.

## Connecting to a broker

| Field | Notes |
|---|---|
| Host | Just the name or IP (for example `192.168.1.10`), without `mqtt://` or `ws://`. |
| Port | `1883` plain, `8883` TLS. The port changes automatically when you toggle TLS if it is still a default. |
| Username / password | Optional. A password without a username is ignored (MQTT 3.1.1 does not allow it). |
| Client ID | Must be unique per connected client, or the broker disconnects the older one. |
| Topic filter | Comma-separated, for example `sensors/#, alerts/+`. Default `#`. |

Tips:
- If a TLS port times out, you probably left TLS off. If a plain port fails the TLS handshake, turn TLS off.
- **Not authorized** means the broker was reached and refused the login: check the username and password, the user's permissions, and any client-ID rules.
- Many brokers refuse `#` for ordinary users. Use the topic your user is allowed to read.
- Subscribing to `#` on a very busy public broker can overwhelm the client library (see Known limitations).

### Web

Browsers cannot open raw TCP sockets, so the web build always uses **WebSocket**. A page served over HTTPS can only use secure WebSockets, so turn TLS on there. Passwords on web are kept in the browser's storage, which is less protected than a native keychain.

## Known limitations

- **MQTT 3.1.1 only.** The underlying `mqtt_client` package does not support MQTT 5.
- **Retained-message floods.** Subscribing to `#` on a broker with thousands of retained topics (for example a public test broker) can make the client library stall after the initial burst, which then triggers a reconnect. Use a narrower topic filter.
- **Fonts are downloaded on first use** (Ubuntu and JetBrains Mono through `google_fonts`). Offline, the app falls back to system fonts.
- The dark palette is derived from the light one; the design system defines only light.

## Project layout

```
lib/
  models/       ConnectionProfile, payload decoding, message record, topic tree, topic validation
  services/     mqtt_service.dart (client wrapper), connection_error.dart, profile_repository.dart,
                platform client factories (dart:io on native, WebSocket on web)
  providers/    SessionsController (the open connections), ConnectionController and MessagesController
                (one pair per session), ProfilesController, SettingsController
  screens/      connection_screen.dart, viewer_screen.dart
  widgets/      message tile, topic tree view, chart and detail sheets, publish tab, shared UI
  theme/        design tokens and ThemeData
assets/logo/    logo (SVG and PNG) used for the app icon
test/           unit, widget and live-broker tests
```

State management uses [Provider](https://pub.dev/packages/provider). Screens depend on the `MqttService` interface rather than on `mqtt_client` directly, which is what the tests fake.

## Tests

```sh
flutter analyze
flutter test
```

The suite covers payload parsing (text, numbers, JSON, binary and hex), the topic tree, topic validation, connection-error classification, the messages controller (cap, pause, filter) and the main user flows.

There are also **live tests** against a real broker. They need internet access and are skipped unless you opt in:

```powershell
$env:MQTT_LIVE_TESTS = '1'; flutter test test/live_broker_test.dart
```

```sh
MQTT_LIVE_TESTS=1 flutter test test/live_broker_test.dart
```

They use the public `test.mosquitto.org` broker by default (override with `MQTT_LIVE_HOST`) and cover plain TCP, WebSocket, TLS, credentials, DNS and refused-connection errors, and auto-reconnect through a local proxy that drops the connection.

## Changing the app icon

Edit `assets/logo/logo.svg`, `logo_icon.svg` and `logo_foreground.svg`, render them to PNG, then run:

```sh
dart run flutter_launcher_icons
```
