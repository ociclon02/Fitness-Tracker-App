import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../theme.dart';

/// Hub address, token, and daily targets. Set once, then forgotten.
class SettingsScreen extends StatefulWidget {
  final AppState state;
  const SettingsScreen({super.key, required this.state});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _url = TextEditingController(text: widget.state.settings.hubUrl);
  late final _token = TextEditingController(text: widget.state.settings.token);

  final _targets = <String, TextEditingController>{};
  String? _testResult;
  bool _testing = false;

  static const _macroLabels = {
    'kcal': 'Energy (kcal)',
    'protein_g': 'Protein (g)',
    'carb_g': 'Carbs (g)',
    'fat_g': 'Fat (g)',
    'fibre_g': 'Fibre floor (g)',
    'sugar_g': 'Sugar ceiling (g)',
    'salt_g': 'Salt ceiling (g)',
  };

  @override
  void initState() {
    super.initState();
    final existing = widget.state.settings.targets;
    for (final key in _macroLabels.keys) {
      final v = existing[key];
      _targets[key] = TextEditingController(
        text: v == null || v == 0 ? '' : (v % 1 == 0 ? v.round().toString() : v.toString()),
      );
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    for (final c in _targets.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _label('THE HUB'),
          const SizedBox(height: 4),
          const Text(
            'Your laptop on the home network. Everything is estimated there, on your '
            'Claude account — nothing is sent to any other service.',
            style: TextStyle(fontSize: 12, color: AppTheme.textDim, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Address',
              hintText: 'http://192.168.1.40:8787',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _token,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Token',
              hintText: 'printed by the hub on first run',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.wifi_tethering, size: 18),
                  label: const Text('Test connection'),
                ),
              ),
            ],
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 10),
            Text(
              _testResult!,
              style: TextStyle(
                fontSize: 12.5,
                color: _testResult!.startsWith('Connected')
                    ? AppTheme.good
                    : AppTheme.bad,
              ),
            ),
          ],
          const SizedBox(height: 28),
          _label('DAILY TARGETS'),
          const SizedBox(height: 4),
          const Text(
            'Leave a field blank and its ring shows the running total with no goal.',
            style: TextStyle(fontSize: 12, color: AppTheme.textDim),
          ),
          const SizedBox(height: 12),
          ..._macroLabels.entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: _targets[e.key],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: e.value, isDense: true),
                ),
              )),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Save'),
          ),
          const SizedBox(height: 24),
          _label('DATA'),
          const SizedBox(height: 8),
          _info('Meals on this phone', '${widget.state.store.meals.length}'),
          _info('Weigh-ins', '${widget.state.store.bodyEntries.length}'),
          _info('Training sessions',
              '${widget.state.store.trainingSessions.length}'),
          _info('Foods in my library', '${widget.state.store.products.length}'),
          _info(
            'Last sync',
            widget.state.settings.lastSync == null
                ? 'never'
                : _ago(widget.state.settings.lastSync!),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w700,
          color: AppTheme.textDim,
        ),
      );

  Widget _info(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13)),
            Text(value,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textDim)),
          ],
        ),
      );

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} days ago';
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    await widget.state.settings.setHubUrl(_url.text);
    await widget.state.settings.setToken(_token.text);
    final ok = await widget.state.testConnection();
    setState(() {
      _testing = false;
      _testResult = ok
          ? 'Connected. The hub is reachable.'
          : 'No answer from ${widget.state.settings.hubUrl}.\n'
              'Check the laptop is on, on the same WiFi, and the hub is running.';
      _url.text = widget.state.settings.hubUrl;
    });
  }

  Future<void> _save() async {
    await widget.state.settings.setHubUrl(_url.text);
    await widget.state.settings.setToken(_token.text);

    final targets = <String, double>{};
    for (final e in _targets.entries) {
      final v = double.tryParse(e.value.text.replaceAll(',', '.'));
      if (v != null && v > 0) targets[e.key] = v;
    }
    await widget.state.settings.setTargets(targets);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved')),
    );
    widget.state.sync();
    Navigator.pop(context);
  }
}
