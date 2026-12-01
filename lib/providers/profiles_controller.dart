import 'package:flutter/foundation.dart';

import '../models/connection_profile.dart';
import '../services/profile_repository.dart';

/// The list of saved broker profiles.
class ProfilesController extends ChangeNotifier {
  ProfilesController(this._repository);

  final ProfileRepository _repository;

  List<ConnectionProfile> _profiles = const [];
  bool _loaded = false;

  List<ConnectionProfile> get profiles => _profiles;
  bool get loaded => _loaded;

  Future<void> load() async {
    _profiles = await _repository.loadAll();
    _loaded = true;
    notifyListeners();
  }

  /// Saves [profile]. Throws [PasswordStorageException] if only the password
  /// could not be stored (the profile is still saved and listed).
  Future<void> save(ConnectionProfile profile, {String? password}) async {
    try {
      await _repository.save(profile, password: password);
    } finally {
      _profiles = await _repository.loadAll();
      notifyListeners();
    }
  }

  Future<void> delete(String id) async {
    await _repository.delete(id);
    _profiles = await _repository.loadAll();
    notifyListeners();
  }

  Future<String?> passwordFor(String id) => _repository.readPassword(id);
}
