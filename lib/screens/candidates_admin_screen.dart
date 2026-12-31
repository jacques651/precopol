import 'dart:async';

import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../models/account.dart';
import '../models/enums.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Comptes candidats, avec une recherche par nom.
class CandidatesAdminScreen extends StatefulWidget {
  const CandidatesAdminScreen({super.key});

  @override
  State<CandidatesAdminScreen> createState() => _CandidatesAdminScreenState();
}

class _CandidatesAdminScreenState extends State<CandidatesAdminScreen> {
  List<Account> _accounts = const [];
  String _search = '';
  String? _error;
  bool _loading = true;
  bool _more = false;
  Timer? _typing;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await AccountService.instance!
          .candidates(search: _search, offset: next ? _accounts.length : 0);
      if (!mounted || request != _request) return;
      setState(() {
        _accounts = [if (next) ..._accounts, ...page];
        _more = page.length == AccountService.accountPageSize;
        _loading = false;
      });
    } on AccountException catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  void _onSearch(String value) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      _search = value.trim();
      _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Candidats')),
        body: PageBody.narrow(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  onChanged: _onSearch,
                  decoration: const InputDecoration(
                      labelText: 'Rechercher un nom',
                      prefixIcon: Icon(Icons.search)),
                ),
                const SizedBox(height: 12),
                for (final account in _accounts)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading:
                          Icon(Icons.person_outline, color: AppTheme.primary),
                      title: Text(account.name,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${account.concoursType.label} · '
                          '${account.cycle.label}'),
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(
                          onPressed: () => _load(next: _accounts.isNotEmpty),
                          child: const Text('Réessayer')),
                    ]),
                  )
                else if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_accounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        _search.isEmpty
                            ? 'Aucun compte candidat pour le moment.'
                            : 'Aucun candidat ne porte ce nom.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.muted)),
                  )
                else if (_more)
                  TextButton(
                      onPressed: () => _load(next: true),
                      child: const Text('Voir la suite')),
              ],
            ),
          ),
        ),
      );
}
