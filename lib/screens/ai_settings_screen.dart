import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

import '../data/account_service.dart';
import '../data/repositories/settings_repository.dart';
import '../state/app_state.dart';
import 'ai_limits_screen.dart';

/// Avec un serveur, seul l'administrateur règle l'assistant pour tous.
bool canSetAi(AppState state) =>
    AccountService.instance == null ? !state.isCandidat : state.isAdmin;

Widget aiSettingsPage() => AccountService.instance == null
    ? const AiSettingsScreen()
    : const AiLimitsScreen();

/// Réglages de l'API IA (compatible OpenAI) : URL, clé, modèle.
class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  final _repo = SettingsRepository();
  final _baseUrl = TextEditingController();
  final _apiKey = TextEditingController();
  final _model = TextEditingController();
  bool _loading = true;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await _repo.aiConfig();
    _baseUrl.text = c['baseUrl']!;
    _apiKey.text = c['apiKey']!;
    _model.text = c['model']!;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await _repo.set(SettingsRepository.kApiBaseUrl, _baseUrl.text.trim());
    await _repo.set(SettingsRepository.kApiKey, _apiKey.text.trim());
    await _repo.set(SettingsRepository.kModel, _model.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Réglages enregistrés.')));
    Navigator.pop(context);
  }

  Widget _chipWidget(String m) => ActionChip(
        label: Text(m, style: const TextStyle(fontSize: 12)),
        onPressed: () => setState(() => _model.text = m),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Réglages IA')),
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'Configure une API compatible OpenAI (chat/completions). '
                      'La clé est stockée sur l\'appareil ; ne la partage pas.',
                      style: TextStyle(fontSize: 13, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _baseUrl,
                      decoration: const InputDecoration(
                          labelText: 'URL de base',
                          hintText: 'https://api.openai.com/v1',
                          border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _apiKey,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'Clé d\'API',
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
                      controller: _model,
                      decoration: const InputDecoration(
                          labelText: 'Modèle',
                          hintText: 'gpt-4o-mini',
                          border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    Text('Modèles courants (touche pour remplir) :',
                        style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                    const SizedBox(height: 6),
                    const Text('Local (Ollama)',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    Wrap(
                      spacing: 8,
                      children: const [
                        'qwen2.5:7b',
                        'qwen2.5:3b',
                        'llama3.1:8b',
                        'llama3.2:3b',
                        'gemma2:9b',
                        'mistral:7b',
                      ].map(_chipWidget).toList(),
                    ),
                    const SizedBox(height: 6),
                    const Text('Cloud (clé requise)',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    Wrap(
                      spacing: 8,
                      children: const [
                        'gpt-4o-mini',
                        'gpt-4o',
                      ].map(_chipWidget).toList(),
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
