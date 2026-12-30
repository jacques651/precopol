import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

import '../data/repositories/settings_repository.dart';

/// Réglages du forum : URL Supabase, clé anon, pseudo affiché.
class ForumSettingsScreen extends StatefulWidget {
  const ForumSettingsScreen({super.key});

  @override
  State<ForumSettingsScreen> createState() => _ForumSettingsScreenState();
}

class _ForumSettingsScreenState extends State<ForumSettingsScreen> {
  final _repo = SettingsRepository();
  final _url = TextEditingController();
  final _key = TextEditingController();
  final _name = TextEditingController();
  bool _loading = true;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await _repo.forumConfig();
    _url.text = c['url']!;
    _key.text = c['key']!;
    _name.text = c['name']!;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await _repo.set(SettingsRepository.kForumUrl, _url.text.trim());
    await _repo.set(SettingsRepository.kForumKey, _key.text.trim());
    await _repo.set(SettingsRepository.kForumName, _name.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Réglages enregistrés.')));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Réglages du forum')),
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'Renseigne les informations de ton projet Supabase '
                      '(Project Settings → API).',
                      style: TextStyle(fontSize: 13, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _url,
                      decoration: const InputDecoration(
                          labelText: 'URL du projet',
                          hintText: 'https://xxxx.supabase.co',
                          border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _key,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'Clé anon (public)',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure
                              ? Icons.visibility
                              : Icons.visibility_off),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                          labelText: 'Ton pseudo (affiché sur le forum)',
                          border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Enregistrer'),
                      onPressed: _save,
                    ),
                  ],
                )),
    );
  }
}
