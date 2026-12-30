// data/forum_service.dart
import 'package:supabase/supabase.dart';

/// Forum en groupes de discussion (type WhatsApp) hébergé sur Supabase.
///
/// Tables attendues :
///  - forum_groups(id, name, invite_code, created_by, created_at)
///  - forum_messages(id, group_id, author, cycle, body, created_at)
///  - forum_threads(id, author, cycle, title, body, created_at)
///  - forum_replies(id, thread_id, author, body, created_at)
class ForumService {
  final SupabaseClient _client;
  
  ForumService(String url, String anonKey)
      : _client = SupabaseClient(url, anonKey);

  // ============================================================
  // MÉTHODES DE GROUPE (existantes)
  // ============================================================

  Future<Map<String, dynamic>> createGroup({
    required String name,
    required String code,
    required String creator,
  }) async {
    final data = await _client
        .from('forum_groups')
        .insert({'name': name, 'invite_code': code, 'created_by': creator})
        .select()
        .single();
    return data;
  }

  Future<Map<String, dynamic>?> findByCode(String code) async {
    return _client
        .from('forum_groups')
        .select()
        .eq('invite_code', code)
        .maybeSingle();
  }

  Future<List<Map<String, dynamic>>> messages(int groupId) async {
    final data = await _client
        .from('forum_messages')
        .select()
        .eq('group_id', groupId)
        .order('created_at', ascending: true)
        .limit(500);
    return (data as List).cast<Map<String, dynamic>>();
  }

  Future<void> sendMessage({
    required int groupId,
    required String author,
    required String cycle,
    required String body,
  }) async {
    await _client.from('forum_messages').insert({
      'group_id': groupId,
      'author': author,
      'cycle': cycle,
      'body': body,
    });
  }

  Future<void> joinMember({
    required int groupId,
    required String name,
    required String cycle,
  }) async {
    await _client.from('forum_members').upsert(
      {'group_id': groupId, 'member_name': name, 'cycle': cycle},
      onConflict: 'group_id,member_name',
    );
  }

  Future<List<Map<String, dynamic>>> members(int groupId) async {
    final data = await _client
        .from('forum_members')
        .select()
        .eq('group_id', groupId)
        .order('member_name', ascending: true);
    return (data as List).cast<Map<String, dynamic>>();
  }

  Future<void> leaveMember({required int groupId, required String name}) async {
    await _client
        .from('forum_members')
        .delete()
        .eq('group_id', groupId)
        .eq('member_name', name);
  }

  // ============================================================
  // NOUVELLES MÉTHODES POUR THREADS (forum d'entraide)
  // ============================================================

  /// Récupère tous les threads (sujets) du forum
  Future<List<Map<String, dynamic>>> getThreads() async {
    try {
      final data = await _client
          .from('forum_threads')
          .select()
          .order('created_at', ascending: false);
      return (data as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw Exception('Erreur de récupération des threads: $e');
    }
  }

  /// Récupère les threads (sujets) du forum (alias de getThreads)
  Future<List<Map<String, dynamic>>> threads() => getThreads();

  /// Ajoute un nouveau thread
  Future<Map<String, dynamic>> addThread({
    required String author,
    required String cycle,
    required String title,
    required String body,
  }) async {
    try {
      final data = await _client
          .from('forum_threads')
          .insert({
            'author': author,
            'cycle': cycle,
            'title': title,
            'body': body,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();
      return data;
    } catch (e) {
      throw Exception('Erreur de création du thread: $e');
    }
  }

  /// Récupère les réponses d'un thread spécifique
  Future<List<Map<String, dynamic>>> getReplies(String threadId) async {
    try {
      final data = await _client
          .from('forum_replies')
          .select()
          .eq('thread_id', threadId)
          .order('created_at', ascending: true);
      return (data as List).cast<Map<String, dynamic>>();
    } catch (e) {
      throw Exception('Erreur de récupération des réponses: $e');
    }
  }

  /// Récupère les réponses d'un thread (alias de getReplies)
  Future<List<Map<String, dynamic>>> replies(String threadId) => getReplies(threadId);

  /// Ajoute une réponse à un thread
  Future<Map<String, dynamic>> addReply({
    required String threadId,
    required String author,
    required String body,
  }) async {
    try {
      final data = await _client
          .from('forum_replies')
          .insert({
            'thread_id': threadId,
            'author': author,
            'body': body,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();
      return data;
    } catch (e) {
      throw Exception('Erreur de création de la réponse: $e');
    }
  }

  /// Supprime un thread
  Future<void> deleteThread(String threadId) async {
    try {
      await _client
          .from('forum_threads')
          .delete()
          .eq('id', threadId);
    } catch (e) {
      throw Exception('Erreur de suppression du thread: $e');
    }
  }
}