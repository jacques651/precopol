import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../ai/resilient_ai_service.dart';
import '../data/account_service.dart';
import '../data/document_importer.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'ai_settings_screen.dart';
import '../utils/app_logger.dart';

class _Msg {
  final bool user;
  final String text;
  final List<String> sources;

  _Msg(
    this.user,
    this.text, {
    this.sources = const [],
  });
}

/// Assistant IA : répond à partir de la banque de connaissances
/// et, éventuellement, d'un document ou d'une image joint(e).
///
/// Fonctionne :
/// - avec le clavier ;
/// - avec la reconnaissance vocale ;
/// - avec des documents PDF/TXT/MD ;
/// - avec des images JPG/PNG ;
/// - hors ligne grâce à la restitution locale de la banque ;
/// - avec un modèle IA distant lorsqu'il est configuré.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final KnowledgeRepository _knowledge = KnowledgeRepository();
  final SettingsRepository _settings = SettingsRepository();

  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  final stt.SpeechToText _speech = stt.SpeechToText();

  final List<_Msg> _messages = [
    _Msg(
      false,
      'Bonjour. Pose une question juridique ou pratique : je réponds à partir '
      'des textes de la banque de données, avec les sources.\n\n'
      'Tu peux également joindre un document ou une image, ou dicter ta '
      'question à la voix.',
    ),
  ];

  /// Questions en ligne du jour. Null hors ligne ou sans compte.
  AiAllowance? _allowance;

  bool _busy = false;
  bool _speechReady = false;
  bool _listening = false;

  // ---------------------------------------------------------------------------
  // PIÈCE JOINTE COURANTE
  // ---------------------------------------------------------------------------

  /// Texte extrait d'un PDF/TXT/MD.
  String? _attachedText;

  /// Image encodée en Data URL pour un modèle vision.
  String? _attachedImageDataUrl;

  /// Nom du fichier joint.
  String? _attachedName;

  // ---------------------------------------------------------------------------
  // INITIALISATION
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _initSpeech();
    _loadAllowance();
  }

  Future<void> _loadAllowance() async {
    final server = AccountService.instance;
    if (server == null || await server.cached() == null) return;
    AiAllowance? allowance;
    try {
      allowance = await server.aiAllowance();
    } on AccountException {
      // Hors ligne : le compteur est simplement masqué.
    }
    if (mounted) setState(() => _allowance = allowance);
  }

  Future<void> _initSpeech() async {
    try {
      final available = await _speech.initialize(
        onStatus: _onSpeechStatus,
        onError: _onSpeechError,
      );

      if (!mounted) return;

      setState(() {
        _speechReady = available;
      });
    } catch (error, stackTrace) {
      logRecoverableError('chat_screen', error, stackTrace);
      if (!mounted) return;

      setState(() {
        _speechReady = false;
      });
    }
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;

    if (status == 'done' || status == 'notListening') {
      setState(() {
        _listening = false;
      });
    }
  }

  void _onSpeechError(dynamic error) {
    if (!mounted) return;

    setState(() {
      _listening = false;
    });
  }

  // ---------------------------------------------------------------------------
  // DISPOSE
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _speech.stop();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // UTILITAIRES
  // ---------------------------------------------------------------------------

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;

      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // RECONNAISSANCE VOCALE
  // ---------------------------------------------------------------------------

  Future<void> _toggleMic() async {
    if (!_speechReady) {
      _snack(
        'Micro indisponible. Vérifie que l’accès au microphone '
        'est autorisé.',
      );
      return;
    }

    if (_listening) {
      try {
        await _speech.stop();
      } catch (error, stackTrace) {
        logRecoverableError('chat_screen', error, stackTrace);
      }

      if (mounted) {
        setState(() {
          _listening = false;
        });
      }

      return;
    }

    try {
      setState(() {
        _listening = true;
      });

      /*
       * La langue est configurée via SpeechListenOptions.
       */
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: 'fr_FR',
        ),
        onResult: (result) {
          if (!mounted) return;

          setState(() {
            _input.text = result.recognizedWords;

            // Place le curseur à la fin du texte.
            _input.selection = TextSelection.fromPosition(
              TextPosition(
                offset: _input.text.length,
              ),
            );
          });

          if (result.finalResult) {
            setState(() {
              _listening = false;
            });
          }
        },
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _listening = false;
      });

      _snack(
        'Impossible de démarrer la reconnaissance vocale : $e',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // SÉLECTION D'UNE PIÈCE JOINTE
  // ---------------------------------------------------------------------------

  Future<void> _pickAttachment() async {
    FilePickerResult? result;

    try {
      result = await FilePicker.platform.pickFiles(
        withData: false,
      );
    } catch (e) {
      _snack('Sélecteur de fichiers indisponible : $e');
      return;
    }

    if (result == null || result.files.isEmpty) {
      return;
    }

    final PlatformFile file = result.files.single;
    final String? path = file.path;

    if (path == null || path.isEmpty) {
      _snack('Chemin du fichier introuvable.');
      return;
    }

    final String fileName = file.name;
    final String ext = fileName.toLowerCase().split('.').last;

    try {
      // -----------------------------------------------------------------------
      // IMAGE
      // -----------------------------------------------------------------------

      if (['jpg', 'jpeg', 'png'].contains(ext)) {
        if (file.size > 5 * 1024 * 1024) {
          _snack('Image trop lourde. Taille maximale : 5 Mo.');
          return;
        }

        final bytes = await File(path).readAsBytes();

        final String mimeType = ext == 'png' ? 'image/png' : 'image/jpeg';

        if (!mounted) return;

        setState(() {
          _attachedImageDataUrl =
              'data:$mimeType;base64,${base64Encode(bytes)}';

          _attachedText = null;
          _attachedName = fileName;
        });

        _snack(
          'Image jointe. Son analyse nécessite un modèle compatible vision.',
        );

        return;
      }

      // -----------------------------------------------------------------------
      // DOCUMENT
      // -----------------------------------------------------------------------

      if (['pdf', 'txt', 'md'].contains(ext)) {
        if (file.size > DocumentImporter.maxExtractBytes) {
          _snack(
            'Fichier trop volumineux. '
            'Maximum : ${DocumentImporter.maxExtractMb} Mo.',
          );
          return;
        }

        String text;

        if (ext == 'pdf') {
          text = await DocumentImporter.extractPdfText(path);
        } else {
          text = await File(path).readAsString();
        }

        if (text.trim().isEmpty) {
          _snack(
            'Aucun texte exploitable n’a été extrait. '
            'Le PDF est peut-être scanné.',
          );
          return;
        }

        if (!mounted) return;

        setState(() {
          _attachedText = text;
          _attachedImageDataUrl = null;
          _attachedName = fileName;
        });

        _snack('Document joint : $fileName');

        return;
      }

      // -----------------------------------------------------------------------
      // FORMAT NON SUPPORTÉ
      // -----------------------------------------------------------------------

      _snack(
        'Format .$ext non pris en charge.\n'
        'Formats acceptés : PDF, TXT, MD, JPG et PNG.',
      );
    } catch (e) {
      _snack('Lecture impossible : $e');
    }
  }

  // ---------------------------------------------------------------------------
  // SUPPRESSION DE LA PIÈCE JOINTE
  // ---------------------------------------------------------------------------

  void _clearAttachment() {
    if (!mounted) return;

    setState(() {
      _attachedText = null;
      _attachedImageDataUrl = null;
      _attachedName = null;
    });
  }

  // ---------------------------------------------------------------------------
  // ENVOI DU MESSAGE
  // ---------------------------------------------------------------------------

  Future<void> _send() async {
    final String question = _input.text.trim();

    final bool hasImage = _attachedImageDataUrl != null;
    final bool hasText =
        _attachedText != null && _attachedText!.trim().isNotEmpty;

    if (_busy) {
      return;
    }

    if (question.isEmpty && !hasImage && !hasText) {
      return;
    }

    // Arrêt de la reconnaissance vocale avant l'envoi.
    if (_listening) {
      try {
        await _speech.stop();
      } catch (error, stackTrace) {
        logRecoverableError('chat_screen', error, stackTrace);
      }

      if (mounted) {
        setState(() {
          _listening = false;
        });
      }
    }

    final String? attachmentName = _attachedName;
    final String? attachmentText = _attachedText;
    final String? attachmentImage = _attachedImageDataUrl;

    _input.clear();

    final String displayedQuestion = attachmentName == null
        ? question
        : question.isEmpty
            ? '📎 $attachmentName'
            : '$question\n📎 $attachmentName';

    setState(() {
      _messages.add(
        _Msg(
          true,
          displayedQuestion,
        ),
      );

      _busy = true;
    });

    // On retire immédiatement la pièce jointe de la zone de saisie.
    _clearAttachment();

    _scrollToEnd();

    try {
      // -----------------------------------------------------------------------
      // RECHERCHE DANS LA BANQUE DE CONNAISSANCES
      // -----------------------------------------------------------------------

      final rag = await _knowledge.ragContext(
        question.isEmpty ? 'document' : question,
      );

      String context = rag.context;

      final List<String> sources = List<String>.of(
        rag.sources,
      );

      // -----------------------------------------------------------------------
      // AJOUT DU DOCUMENT
      // -----------------------------------------------------------------------

      if (attachmentText != null && attachmentText.trim().isNotEmpty) {
        context += '\n\n### Document joint ($attachmentName)\n'
            '$attachmentText';

        if (attachmentName != null) {
          sources.add('Document joint : $attachmentName');
        }
      }

      // -----------------------------------------------------------------------
      // AUCUN CONTENU
      // -----------------------------------------------------------------------

      if (context.trim().isEmpty && attachmentImage == null) {
        if (mounted) {
          setState(() {
            _messages.add(
              _Msg(
                false,
                'Aucun texte de la banque de données ne fonde une réponse '
                'à cette question.\n\n'
                'Reformule ta question, joins un document ou enrichis '
                'la banque de connaissances.',
              ),
            );
          });
        }

        return;
      }

      // -----------------------------------------------------------------------
      // ASSISTANT OFFLINE-FIRST
      // -----------------------------------------------------------------------
      // IA distante si un modèle est configuré et joignable ; sinon, repli
      // automatique sur le moteur LOCAL (extraction de la banque SQLite).
      // L'absence d'Internet ne bloque jamais la réponse.

      final aiAnswer = await ResilientAiService(
        settings: _settings,
      ).ask(
        question: question,
        context: context,
        sources: sources,
        imageDataUrl: attachmentImage,
      );

      final String answer = [
        if (aiAnswer.notice != null) aiAnswer.notice!,
        aiAnswer.text,
      ].join('\n\n');
      unawaited(_loadAllowance());

      if (!mounted) return;

      setState(() {
        _messages.add(
          _Msg(
            false,
            answer,
            sources: sources,
          ),
        );
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _messages.add(
          _Msg(
            false,
            'Une erreur est survenue lors du traitement de la question :\n\n$e',
          ),
        );
      });
    }

    // -------------------------------------------------------------------------
    // FIN DU TRAITEMENT
    // -------------------------------------------------------------------------

    if (!mounted) return;

    setState(() {
      _busy = false;
    });

    _scrollToEnd();
  }

  // ---------------------------------------------------------------------------
  // RÉPONSE LOCALE HORS LIGNE
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // INTERFACE
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Assistant IA'),
        actions: [
          // La clé et le modèle sont réglés par l'administration.
          if (canSetAi(context.watch<AppState>()))
            IconButton(
              tooltip: 'Réglages IA',
              icon: const Icon(
                Icons.settings_outlined,
              ),
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => aiSettingsPage(),
                        ),
                      );
                    },
            ),
        ],
      ),
      body: PageBody.narrow(
          child: Column(
        children: [
          // -------------------------------------------------------------------
          // AVERTISSEMENT
          // -------------------------------------------------------------------

          Container(
            width: double.infinity,
            color: AppTheme.warning.withValues(
              alpha: 0.15,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 7,
            ),
            child: Text(
              'Réponses basées uniquement sur la banque de données '
              'et la pièce jointe. Vérifie toujours les informations '
              'avec les textes officiels.${_allowance?.enabled ?? false ? ' Questions en ligne aujourd\'hui : '
                  '${_allowance!.used} sur ${_allowance!.limit}.' : ''}',
              style: TextStyle(
                fontSize: 11.5,
                color: AppTheme.warning,
              ),
            ),
          ),

          // -------------------------------------------------------------------
          // MESSAGES
          // -------------------------------------------------------------------

          Expanded(
            child: _messages.isEmpty
                ? const SizedBox.shrink()
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) {
                      return _bubble(
                        _messages[index],
                      );
                    },
                  ),
          ),

          // -------------------------------------------------------------------
          // INDICATEUR DE TRAITEMENT
          // -------------------------------------------------------------------

          if (_busy)
            Padding(
              padding: const EdgeInsets.only(
                bottom: 6,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'L’assistant réfléchit…',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
              ),
            ),

          // -------------------------------------------------------------------
          // PIÈCE JOINTE
          // -------------------------------------------------------------------

          if (_attachedName != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                12,
                0,
                12,
                4,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(
                    alpha: 0.08,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.accent.withValues(
                      alpha: 0.20,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _attachedImageDataUrl != null
                          ? Icons.image_outlined
                          : Icons.description_outlined,
                      size: 17,
                      color: AppTheme.accent,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Joint : $_attachedName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Supprimer la pièce jointe',
                      icon: const Icon(
                        Icons.close,
                        size: 17,
                      ),
                      onPressed: _busy ? null : _clearAttachment,
                    ),
                  ],
                ),
              ),
            ),

          // -------------------------------------------------------------------
          // ZONE DE SAISIE
          // -------------------------------------------------------------------

          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                8,
                4,
                8,
                12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // -------------------------------------------------------------
                  // PIÈCE JOINTE
                  // -------------------------------------------------------------

                  IconButton(
                    tooltip: 'Joindre un fichier',
                    icon: const Icon(
                      Icons.attach_file,
                    ),
                    onPressed: _busy ? null : _pickAttachment,
                  ),

                  // -------------------------------------------------------------
                  // MICRO
                  // -------------------------------------------------------------

                  IconButton(
                    tooltip: _listening ? 'Arrêter la dictée' : 'Dicter',
                    icon: Icon(
                      _listening ? Icons.mic : Icons.mic_none,
                      color: _listening ? AppTheme.danger : null,
                    ),
                    onPressed: _busy ? null : _toggleMic,
                  ),

                  // -------------------------------------------------------------
                  // CHAMP TEXTE
                  // -------------------------------------------------------------

                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      enabled: !_busy,
                      decoration: InputDecoration(
                        hintText: _listening ? 'Parle…' : 'Ta question…',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(
                            color: AppTheme.accent,
                            width: 1.5,
                          ),
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 6),

                  // -------------------------------------------------------------
                  // ENVOYER
                  // -------------------------------------------------------------

                  FloatingActionButton.small(
                    heroTag: 'chat_send_button',
                    tooltip: 'Envoyer',
                    onPressed: _busy ? null : _send,
                    child: const Icon(
                      Icons.send,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      )),
    );
  }

  // ---------------------------------------------------------------------------
  // BULLE DE MESSAGE
  // ---------------------------------------------------------------------------

  Widget _bubble(_Msg message) {
    final Alignment alignment =
        message.user ? Alignment.centerRight : Alignment.centerLeft;

    final Color background = message.user ? AppTheme.fill : AppTheme.surfaceAlt;

    final Color foreground = message.user ? AppTheme.onFill : AppTheme.ink;

    return Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.symmetric(
          vertical: 5,
        ),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              message.text,
              style: TextStyle(
                color: foreground,
                height: 1.4,
              ),
            ),

            // ---------------------------------------------------------------
            // SOURCES
            // ---------------------------------------------------------------

            if (message.sources.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.only(
                  top: 7,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: message.user
                          ? AppTheme.onFill.withValues(
                              alpha: 0.20,
                            )
                          : AppTheme.ink.withValues(
                              alpha: 0.08,
                            ),
                    ),
                  ),
                ),
                child: Text(
                  'Sources : ${message.sources.join(' · ')}',
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: message.user
                        ? AppTheme.onFill.withValues(
                            alpha: 0.85,
                          )
                        : AppTheme.muted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
