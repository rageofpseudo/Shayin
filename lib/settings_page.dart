import 'package:flutter/material.dart';

import 'acrcloud.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store});

  final CredentialsStore store;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _form = GlobalKey<FormState>();
  final _host = TextEditingController();
  final _key = TextEditingController();
  final _secret = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.store.read().then((c) {
      if (c == null || !mounted) return;
      _host.text = c.host;
      _key.text = c.accessKey;
      _secret.text = c.secret;
    });
  }

  @override
  void dispose() {
    _host.dispose();
    _key.dispose();
    _secret.dispose();
    super.dispose();
  }

  String get _cleanHost => _host.text
      .trim()
      .replaceFirst(RegExp(r'^https?://'), '')
      .replaceFirst(RegExp(r'/.*$'), '');

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await widget.store.save(
      AcrCredentials(
        host: _cleanHost,
        accessKey: _key.text.trim(),
        secret: _secret.text.trim(),
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) =>
        v == null || v.trim().isEmpty ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Recognition keys')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Song recognition uses ACRCloud. On console.acrcloud.com, create '
              'an "Audio & Video Recognition" project, then copy its three '
              'values here. They stay on this phone.',
            ),
            TextFormField(
              controller: _host,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Host',
                hintText: 'identify-eu-west-1.acrcloud.com',
              ),
              // Les clés ne doivent partir que chez ACRCloud.
              validator: (_) => _cleanHost.endsWith('.acrcloud.com')
                  ? null
                  : 'Should end with .acrcloud.com',
            ),
            TextFormField(
              controller: _key,
              autocorrect: false,
              validator: required,
              decoration: const InputDecoration(labelText: 'Access key'),
            ),
            TextFormField(
              controller: _secret,
              autocorrect: false,
              obscureText: true,
              validator: required,
              decoration: const InputDecoration(labelText: 'Access secret'),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
