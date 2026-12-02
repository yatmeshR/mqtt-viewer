import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/connection_profile.dart';
import '../models/topic_utils.dart';
import '../providers/profiles_controller.dart';
import '../providers/sessions_controller.dart';
import '../providers/settings_controller.dart';
import '../services/connection_error.dart';
import '../services/profile_repository.dart';
import '../theme/nms_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/nms_widgets.dart';
import '../widgets/status_chip.dart';
import 'viewer_screen.dart';

/// Broker details, saved profiles and the Connect button.
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _host = TextEditingController();
  final _port = TextEditingController(text: '${ConnectionProfile.defaultPort}');
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _clientId = TextEditingController(
    text: ConnectionProfile.generateClientId(),
  );
  final _wsPath = TextEditingController(
    text: ConnectionProfile.defaultWebSocketPath,
  );
  final _topicFilter = TextEditingController(
    text: ConnectionProfile.defaultTopicFilter,
  );

  bool _useTls = false;
  bool _useWebSocket = kIsWeb; // browsers cannot open raw TCP sockets
  bool _allowUntrusted = false;
  bool _showPassword = false;
  bool _showDetails = false;
  bool _connecting = false;
  String? _selectedId;
  ConnectException? _error;

  @override
  void dispose() {
    for (final c in [
      _name,
      _host,
      _port,
      _username,
      _password,
      _clientId,
      _wsPath,
      _topicFilter,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- form <-> profile --------------------------------------------------

  ConnectionProfile _buildProfile() => ConnectionProfile(
    id: _selectedId ?? ConnectionProfile.newId(),
    name: _name.text.trim(),
    host: _host.text.trim(),
    port: int.parse(_port.text.trim()),
    username: _username.text.trim(),
    clientId: _clientId.text.trim().isEmpty
        ? ConnectionProfile.generateClientId()
        : _clientId.text.trim(),
    useTls: _useTls,
    useWebSocket: kIsWeb || _useWebSocket,
    webSocketPath: _wsPath.text.trim().isEmpty
        ? ConnectionProfile.defaultWebSocketPath
        : _wsPath.text.trim(),
    topicFilter: _topicFilter.text.trim().isEmpty
        ? ConnectionProfile.defaultTopicFilter
        : _topicFilter.text.trim(),
    allowUntrustedCertificate: !kIsWeb && _useTls && _allowUntrusted,
  );

  Future<void> _load(ConnectionProfile p) async {
    final profiles = context.read<ProfilesController>();
    setState(() {
      _selectedId = p.id;
      _name.text = p.name;
      _host.text = p.host;
      _port.text = '${p.port}';
      _username.text = p.username;
      _password.clear();
      _clientId.text = p.clientId;
      _useTls = p.useTls;
      _useWebSocket = kIsWeb || p.useWebSocket;
      _wsPath.text = p.webSocketPath;
      _topicFilter.text = p.topicFilter;
      _allowUntrusted = p.allowUntrustedCertificate;
      _error = null;
    });
    final saved = await profiles.passwordFor(p.id);
    if (mounted && _selectedId == p.id) {
      setState(() => _password.text = saved ?? '');
    }
  }

  void _newProfile() {
    setState(() {
      _selectedId = null;
      _name.clear();
      _host.clear();
      _port.text = '${ConnectionProfile.defaultPort}';
      _username.clear();
      _password.clear();
      _clientId.text = ConnectionProfile.generateClientId();
      _useTls = false;
      _useWebSocket = kIsWeb;
      _wsPath.text = ConnectionProfile.defaultWebSocketPath;
      _topicFilter.text = ConnectionProfile.defaultTopicFilter;
      _allowUntrusted = false;
      _error = null;
    });
  }

  void _onTlsChanged(bool value) {
    setState(() {
      _useTls = value;
      if (!value) _allowUntrusted = false;
      // Nudge the conventional port, but never overwrite a custom one.
      final port = int.tryParse(_port.text.trim());
      if (value && port == ConnectionProfile.defaultPort) {
        _port.text = '${ConnectionProfile.defaultTlsPort}';
      } else if (!value && port == ConnectionProfile.defaultTlsPort) {
        _port.text = '${ConnectionProfile.defaultPort}';
      }
    });
  }

  // ---- actions -----------------------------------------------------------

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final profile = _buildProfile();
    final profiles = context.read<ProfilesController>();
    final messenger = ScaffoldMessenger.of(context);
    String message = 'Saved "${profile.displayName}"';
    try {
      await profiles.save(profile, password: _password.text);
    } on PasswordStorageException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Could not save this connection.';
      messenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    if (!mounted) return;
    setState(() => _selectedId = profile.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _connect() async {
    if (!_formKey.currentState!.validate()) return;
    if (_connecting) return;
    final sessions = context.read<SessionsController>();
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _showDetails = false;
      _connecting = true;
    });

    // Adds a connection; the ones already open stay connected.
    final failure = await sessions.open(
      _buildProfile(),
      password: _password.text,
    );
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _error = failure;
    });
    if (failure == null) _openViewer();
  }

  void _openViewer() => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ViewerScreen()));

  Future<void> _delete(ConnectionProfile p) async {
    final profiles = context.read<ProfilesController>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete connection?'),
        content: Text(
          '"${p.displayName}" and its saved password will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await profiles.delete(p.id);
    if (mounted && _selectedId == p.id) _newProfile();
  }

  // ---- UI ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final theme = Theme.of(context);
    final connecting = _connecting;
    final sessions = context.watch<SessionsController>();
    final profiles = context.watch<ProfilesController>().profiles;
    final settings = context.watch<SettingsController>();

    final saveButton = OutlinedButton.icon(
      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
      label: const Text('Save connection'),
      onPressed: connecting ? null : _save,
    );
    final connectButton = FilledButton.icon(
      icon: connecting
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: nms.p.unknown,
              ),
            )
          : const Icon(Icons.power_settings_new, size: 18),
      label: Text(connecting ? 'Connecting…' : 'Connect'),
      onPressed: connecting ? null : _connect,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(size: 28),
            SizedBox(width: NmsSpace.grid),
            Text('MQTT Viewer'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Theme: ${settings.themeMode.name} (tap to change)',
            icon: Icon(switch (settings.themeMode) {
              ThemeMode.system => Icons.brightness_auto,
              ThemeMode.light => Icons.light_mode_outlined,
              ThemeMode.dark => Icons.dark_mode_outlined,
            }),
            onPressed: settings.cycleThemeMode,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: PageBody(
          maxWidth: 600,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(NmsSpace.stack),
              children: [
                const AppBanner(),
                const SizedBox(height: NmsSpace.stack),
                if (!sessions.isEmpty) ...[
                  Overline(
                    'Open connections · ${sessions.sessions.length}'
                    ' of ${sessions.maxSessions}',
                  ),
                  const SizedBox(height: NmsSpace.tag),
                  for (final s in sessions.sessions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: NmsSpace.tag),
                      child: _OpenConnectionTile(
                        session: s,
                        onOpen: () {
                          sessions.select(s.id);
                          _openViewer();
                        },
                        onClose: () => sessions.close(s.id),
                      ),
                    ),
                  const SizedBox(height: NmsSpace.inner),
                ],
                if (profiles.isNotEmpty) ...[
                  Row(
                    children: [
                      const Overline('Saved connections'),
                      const Spacer(),
                      TextButton.icon(
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('New'),
                        onPressed: _newProfile,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: NmsSpace.grid,
                    runSpacing: NmsSpace.grid,
                    children: [
                      for (final p in profiles)
                        _ProfileChip(
                          profile: p,
                          selected: p.id == _selectedId,
                          onTap: () => _load(p),
                          onDelete: () => _delete(p),
                        ),
                    ],
                  ),
                  const SizedBox(height: NmsSpace.page),
                ],
                NmsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Overline('Broker'),
                      const SizedBox(height: NmsSpace.grid),
                      TextFormField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Name (optional)',
                          hintText: 'e.g. Office gateway',
                        ),
                      ),
                      const SizedBox(height: NmsSpace.inner),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: _host,
                              autocorrect: false,
                              enableSuggestions: false,
                              style: nms.mono,
                              keyboardType: TextInputType.url,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Host',
                                hintText: '192.168.1.10',
                              ),
                              validator: _validateHost,
                            ),
                          ),
                          const SizedBox(width: NmsSpace.grid),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _port,
                              style: nms.mono,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Port',
                              ),
                              validator: _validatePort,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: NmsSpace.page),
                      const Overline('Authentication'),
                      const SizedBox(height: NmsSpace.grid),
                      TextFormField(
                        controller: _username,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: nms.mono,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Username (optional)',
                        ),
                      ),
                      const SizedBox(height: NmsSpace.inner),
                      TextFormField(
                        controller: _password,
                        obscureText: !_showPassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: nms.mono,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Password (optional)',
                          suffixIcon: IconButton(
                            tooltip: _showPassword
                                ? 'Hide password'
                                : 'Show password',
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                            ),
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                          ),
                        ),
                      ),
                      const SizedBox(height: NmsSpace.inner),
                      TextFormField(
                        controller: _clientId,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: nms.mono,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Client ID',
                          helperText: 'Must be unique per connected client',
                          suffixIcon: IconButton(
                            tooltip: 'Generate a new client ID',
                            icon: const Icon(Icons.refresh, size: 20),
                            onPressed: () => setState(
                              () => _clientId.text =
                                  ConnectionProfile.generateClientId(),
                            ),
                          ),
                        ),
                        validator: (v) => (v ?? '').trim().length > 65535
                            ? 'Client ID is too long'
                            : null,
                      ),
                      const SizedBox(height: NmsSpace.page),
                      const Overline('Subscription'),
                      const SizedBox(height: NmsSpace.grid),
                      TextFormField(
                        controller: _topicFilter,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: nms.mono,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Topic filter',
                          helperText: 'Comma-separate several, e.g. a/#, b/+',
                          helperMaxLines: 2,
                        ),
                        validator: (v) => validateTopicFilterList(v ?? ''),
                      ),
                      const SizedBox(height: NmsSpace.page),
                      const Overline('Transport & security'),
                      const SizedBox(height: 4),
                      _ToggleRow(
                        title: 'Use TLS',
                        subtitle: _useWebSocket
                            ? 'Secure WebSocket (wss://)'
                            : 'Encrypted connection (usually port 8883)',
                        value: _useTls,
                        onChanged: _onTlsChanged,
                      ),
                      const Divider(),
                      _ToggleRow(
                        title: 'Use WebSocket',
                        subtitle: kIsWeb
                            ? 'Always on in the browser: web pages cannot '
                                  'open raw TCP sockets'
                            : 'MQTT over WebSocket instead of raw TCP',
                        value: _useWebSocket,
                        onChanged: kIsWeb
                            ? null
                            : (v) => setState(() => _useWebSocket = v),
                      ),
                      if (_useWebSocket) ...[
                        const SizedBox(height: NmsSpace.grid),
                        TextFormField(
                          controller: _wsPath,
                          autocorrect: false,
                          enableSuggestions: false,
                          style: nms.mono,
                          decoration: const InputDecoration(
                            labelText: 'WebSocket path',
                            hintText: '/mqtt',
                          ),
                          validator: (v) {
                            final s = (v ?? '').trim();
                            return s.isNotEmpty && !s.startsWith('/')
                                ? 'Path should start with /'
                                : null;
                          },
                        ),
                      ],
                      if (kIsWeb && !_useTls && Uri.base.scheme == 'https')
                        Padding(
                          padding: const EdgeInsets.only(top: NmsSpace.grid),
                          child: Text(
                            'This page is served over HTTPS, so the browser '
                            'blocks unencrypted ws:// connections. Turn on TLS.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: nms.p.down,
                            ),
                          ),
                        ),
                      if (!kIsWeb && _useTls) ...[
                        const Divider(),
                        _ToggleRow(
                          title: 'Allow untrusted certificate',
                          subtitle:
                              'Insecure: skips certificate checks. Only '
                              'for brokers you control, e.g. a self-signed '
                              'test broker.',
                          value: _allowUntrusted,
                          onChanged: (v) => setState(() => _allowUntrusted = v),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: NmsSpace.stack),
                  NmsAlert(
                    color: nms.p.down,
                    message: _error!.message,
                    footer: _error!.detail == null
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextButton(
                                onPressed: () => setState(
                                  () => _showDetails = !_showDetails,
                                ),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  _showDetails
                                      ? 'Hide technical details'
                                      : 'Show technical details',
                                ),
                              ),
                              if (_showDetails)
                                SelectableText(
                                  _error!.detail!,
                                  style: nms.mono.copyWith(fontSize: 11.5),
                                ),
                            ],
                          ),
                  ),
                ],
                const SizedBox(height: NmsSpace.stack),
                LayoutBuilder(
                  builder: (context, c) => c.maxWidth < 420
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            connectButton,
                            const SizedBox(height: NmsSpace.grid),
                            saveButton,
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: saveButton),
                            const SizedBox(width: NmsSpace.grid),
                            Expanded(child: connectButton),
                          ],
                        ),
                ),
                const SizedBox(height: NmsSpace.page),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String? _validateHost(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Enter the broker host';
    if (s.contains(RegExp(r'\s'))) return 'Host must not contain spaces';
    if (s.contains('://')) {
      return 'Enter just the host name, without ws:// or mqtt://';
    }
    return null;
  }

  static String? _validatePort(String? v) {
    final port = int.tryParse((v ?? '').trim());
    if (port == null || port < 1 || port > 65535) return '1-65535';
    return null;
  }
}

/// Label + helper text on the left, switch on the right.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: theme.textTheme.labelLarge),
      subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// A saved connection as a "switch chip": mono name, muted meta line, accent
/// border on hover / selection.
class _ProfileChip extends StatefulWidget {
  const _ProfileChip({
    required this.profile,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final ConnectionProfile profile;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  State<_ProfileChip> createState() => _ProfileChipState();
}

class _ProfileChipState extends State<_ProfileChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final p = widget.profile;
    final highlighted = widget.selected || _hover;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: widget.selected ? tint(nms.p.accent, 0.08) : nms.p.panel,
        borderRadius: BorderRadius.circular(NmsRadius.chip),
        child: InkWell(
          borderRadius: BorderRadius.circular(NmsRadius.chip),
          onTap: widget.onTap,
          child: Ink(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(NmsRadius.chip),
              border: Border.all(
                color: highlighted ? nms.p.accent : nms.p.border,
                width: widget.selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              p.displayName,
                              overflow: TextOverflow.ellipsis,
                              style: nms.mono.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (p.useTls) ...[
                            const SizedBox(width: NmsSpace.tag),
                            NmsBadge('TLS', color: nms.p.up),
                          ],
                          if (p.useWebSocket) ...[
                            const SizedBox(width: NmsSpace.tag),
                            NmsBadge('WS', color: nms.p.core),
                          ],
                        ],
                      ),
                      Text(
                        '${p.host}:${p.port}'
                        '${p.username.isEmpty ? '' : ' · ${p.username}'}',
                        overflow: TextOverflow.ellipsis,
                        style: nms.mono.copyWith(
                          fontSize: 11,
                          color: nms.p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete ${p.displayName}',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close, size: 16, color: nms.p.muted),
                  onPressed: widget.onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A connection that is currently open: status dot, name, host, open/close.
class _OpenConnectionTile extends StatelessWidget {
  const _OpenConnectionTile({
    required this.session,
    required this.onOpen,
    required this.onClose,
  });

  final MqttSession session;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final nms = context.nms;
    final profile = session.profile;
    final status = session.connection.status;
    return NmsCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(NmsRadius.card),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(NmsSpace.inner, 6, 4, 6),
          child: Row(
            children: [
              StatusChip(status),
              const SizedBox(width: NmsSpace.grid),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: nms.mono.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (profile != null)
                      Text(
                        '${profile.host}:${profile.port}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: nms.mono.copyWith(
                          fontSize: 11,
                          color: nms.p.muted,
                        ),
                      ),
                  ],
                ),
              ),
              TextButton(onPressed: onOpen, child: const Text('Open')),
              IconButton(
                tooltip: 'Disconnect ${session.name}',
                icon: Icon(Icons.link_off, size: 18, color: nms.p.muted),
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
