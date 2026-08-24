import 'package:shared_preferences/shared_preferences.dart';

/// Everything the app needs to know that is not data: where the hub is, its token,
/// and his daily targets.
///
/// Targets are cached here rather than fetched every launch so the rings still render
/// correctly away from home.
class Settings {
  static const _kHubUrl = 'hub_url';
  static const _kToken = 'hub_token';
  static const _kTargets = 'targets';
  static const _kLastSync = 'last_sync';

  final SharedPreferences _prefs;
  Settings(this._prefs);

  static Future<Settings> load() async =>
      Settings(await SharedPreferences.getInstance());

  /// Defaults to the laptop's mDNS name rather than an IP.
  ///
  /// The IP changes every time the laptop joins a different network, and can change at
  /// home too when the DHCP lease turns over. The .local name follows the machine, so
  /// it keeps working in a hotel, at his parents', or tethered to his phone's hotspot.
  ///
  /// An earlier default was 'fitness-hub.local', which nothing publishes and so never
  /// resolved. avahi publishes `<hostname>.local`, and the hostname here is `laptop`.
  /// The IP still works as a fallback if a network blocks mDNS.
  String get hubUrl => _prefs.getString(_kHubUrl) ?? 'http://laptop.local:8787';
  Future<void> setHubUrl(String v) async {
    var url = v.trim();
    if (url.isEmpty) return;
    if (!url.startsWith('http')) url = 'http://$url';
    // A trailing slash would produce '//meals' and a 404 that looks like a network fault.
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    await _prefs.setString(_kHubUrl, url);
  }

  String get token => _prefs.getString(_kToken) ?? '';
  Future<void> setToken(String v) => _prefs.setString(_kToken, v.trim());

  bool get configured => token.isNotEmpty;

  DateTime? get lastSync {
    final v = _prefs.getString(_kLastSync);
    return v == null ? null : DateTime.tryParse(v);
  }

  Future<void> setLastSync(DateTime t) =>
      _prefs.setString(_kLastSync, t.toIso8601String());

  /// Daily targets, keyed by the macro names used everywhere else.
  /// Zero means "no target set" and the ring renders as a plain total instead.
  Map<String, double> get targets {
    final raw = _prefs.getStringList(_kTargets);
    if (raw == null) return const {};
    final out = <String, double>{};
    for (final entry in raw) {
      final parts = entry.split('=');
      if (parts.length == 2) {
        final v = double.tryParse(parts[1]);
        if (v != null) out[parts[0]] = v;
      }
    }
    return out;
  }

  Future<void> setTargets(Map<String, double> t) => _prefs.setStringList(
        _kTargets,
        t.entries.map((e) => '${e.key}=${e.value}').toList(),
      );

  double target(String macro) => targets[macro] ?? 0;
  bool get hasTargets => targets.values.any((v) => v > 0);
}
