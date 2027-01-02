import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'repositories/settings_repository.dart';

/// Compte administrateur de l'appareil, quand il n'y a pas de serveur commun.
///
/// Le mot de passe n'est jamais enregistré : seule son empreinte l'est. Avec un
/// serveur, c'est le compte en ligne qui ouvre l'espace (voir `AppState`).
class AdminAccount {
  AdminAccount({this.defaultHash = _defaultHash});

  static const identifier = 'admin';
  static const minPassword = 8;
  static const _kHash = 'admin_password_hash';
  static const _rounds = 20000;

  /// Empreinte du mot de passe par défaut, qui n'est pas dans le dépôt.
  /// Produite par `scripts/mot_de_passe_admin.mjs`.
  static const _defaultHash = 'af0611cb93fd8f51b24ecab6a4c3ebef:'
      'd59e8806435a4dbda6eaf589e079b57a1c565657325fe238af6062ba7ce7336c';

  final String defaultHash;
  final _settings = SettingsRepository();

  Future<bool> usesDefaultPassword() async =>
      await _settings.get(_kHash) == null;

  Future<bool> check(String name, String password) async {
    if (name.trim().toLowerCase() != identifier) return false;
    final stored = await _settings.get(_kHash) ?? defaultHash;
    return hash(password, stored.split(':').first) == stored;
  }

  /// Renvoie false si le mot de passe actuel est incorrect.
  Future<bool> changePassword(String current, String next) async {
    if (next.length < minPassword) throw ArgumentError('Mot de passe court');
    if (!await check(identifier, current)) return false;
    final random = Random.secure();
    final salt = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await _settings.set(_kHash, hash(next, salt));
    return true;
  }

  /// PBKDF2-HMAC-SHA256, un seul bloc, sous la forme « sel:empreinte ».
  static String hash(String password, String salt) {
    final mac = Hmac(sha256, utf8.encode(password));
    var block = mac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
    final result = [...block];
    for (var round = 1; round < _rounds; round++) {
      block = mac.convert(block).bytes;
      for (var i = 0; i < result.length; i++) {
        result[i] ^= block[i];
      }
    }
    return '$salt:${Digest(result)}';
  }
}
