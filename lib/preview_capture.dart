import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/message_status_strings.dart';
import 'models/conversation.dart';
import 'screens/conversation_screen.dart';
import 'settings/app_settings.dart';
import 'theme/messages_theme.dart';

// A recording-only entry point. It uses the real conversation screen and never
// initializes Android SMS services or reads the phone's message database.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const PreviewCaptureApp());
}

class PreviewCaptureApp extends StatefulWidget {
  const PreviewCaptureApp({super.key});

  @override
  State<PreviewCaptureApp> createState() => _PreviewCaptureAppState();
}

class _PreviewCaptureAppState extends State<PreviewCaptureApp> {
  final AppSettingsController _settings = AppSettingsController()
    ..language = AppLanguage.english
    ..interfaceStyle = InterfaceStyle.ios3
    ..sentBubbleColor = SentBubbleColor.green;
  final ValueNotifier<int> _messagesRevision = ValueNotifier<int>(0);
  final List<ChatMessage> _pendingMessages = <ChatMessage>[];
  late Conversation _conversation;
  int _phase = 0;

  static const _styles = <InterfaceStyle>[
    InterfaceStyle.ios3,
    InterfaceStyle.ios17,
    InterfaceStyle.ios26,
  ];

  @override
  void initState() {
    super.initState();
    _conversation = _seedConversation();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_play()));
  }

  @override
  void dispose() {
    _messagesRevision.dispose();
    _settings.dispose();
    super.dispose();
  }

  Conversation _seedConversation() {
    final now = DateTime.now();
    return Conversation(
      id: 'preview-emma',
      title: 'Emma',
      preview: 'Perfect, see you there!',
      updatedAt: now,
      avatarColors: const [Color(0xFF91B7D5), Color(0xFF5F86AE)],
      messages: [
        ChatMessage(
          id: 'preview-1',
          text: 'Hey! Are we still meeting tonight?',
          sentAt: now.subtract(const Duration(minutes: 4)),
          isFromMe: false,
        ),
        ChatMessage(
          id: 'preview-2',
          text: 'Yes, I would love to.',
          sentAt: now.subtract(const Duration(minutes: 3)),
          isFromMe: true,
        ),
        ChatMessage(
          id: 'preview-3',
          text: 'Perfect, see you there!',
          sentAt: now.subtract(const Duration(minutes: 2)),
          isFromMe: false,
        ),
      ],
    );
  }

  Future<void> _play() async {
    await Future<void>.delayed(const Duration(seconds: 4));
    for (var index = 0; index < _styles.length; index++) {
      if (!mounted) return;
      if (index != 0) {
        setState(() {
          _phase = index;
          _settings.interfaceStyle = _styles[index];
          _pendingMessages.clear();
          _conversation = _seedConversation();
        });
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      _appendMessage('I can pick you up at six.', fromMe: true);
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      _appendMessage('Sounds good! See you soon.', fromMe: false);
      await Future<void>.delayed(const Duration(seconds: 4));
    }
  }

  void _appendMessage(String text, {required bool fromMe}) {
    final now = DateTime.now();
    _pendingMessages.add(
      ChatMessage(
        id: 'preview-$_phase-${now.microsecondsSinceEpoch}',
        text: text,
        sentAt: now,
        isFromMe: fromMe,
      ),
    );
    _conversation
      ..preview = text
      ..updatedAt = now;
    _messagesRevision.value++;
  }

  Future<int> _loadMessages() async {
    if (_pendingMessages.isNotEmpty) {
      _conversation.messages.addAll(_pendingMessages);
      _pendingMessages.clear();
    }
    return _conversation.messages.length;
  }

  @override
  Widget build(BuildContext context) => AppSettingsScope(
        controller: _settings,
        child: CupertinoApp(
          key: ValueKey<int>(_phase),
          title: 'BlueBubbles Preview',
          debugShowCheckedModeBanner: false,
          locale: const Locale('en'),
          supportedLocales: MessageStatusStrings.supportedLocales,
          localizationsDelegates: const [
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) {
            final query = MediaQuery.of(context);
            return MediaQuery(
              data: query.copyWith(platformBrightness: Brightness.light),
              child: child!,
            );
          },
          theme: const CupertinoThemeData(
            brightness: Brightness.light,
            primaryColor: MessagesPalette.blue,
            textTheme: CupertinoTextThemeData(
              textStyle: TextStyle(
                fontFamily: 'SF Pro Text',
                color: CupertinoColors.black,
              ),
            ),
          ),
          home: ConversationScreen(
            key: ValueKey<int>(_phase),
            conversation: _conversation,
            allConversations: [_conversation],
            messagesPreloaded: true,
            messagesChangedRevision: _messagesRevision,
            onLoad: _loadMessages,
            onLoadOlder: () async => 0,
            onSend: (text) => _appendMessage(text, fromMe: true),
            onRetrySend: (_) {},
            onCall: () {},
            onOpenContact: () {},
          ),
        ),
      );
}
