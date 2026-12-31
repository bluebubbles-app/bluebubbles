import 'dart:async';
import 'dart:io';
import 'dart:ui' show FramePhase;

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/message_status_strings.dart';
import 'models/conversation.dart';
import 'models/sms_search_hit.dart';
import 'models/sms_sync_progress.dart';
import 'screens/conversation_list_screen.dart';
import 'screens/conversation_screen.dart';
import 'screens/settings_screen.dart';
import 'services/android_sms_service.dart';
import 'settings/app_settings.dart';
import 'theme/messages_theme.dart';
import 'widgets/message_composer.dart';

// This entry point renders the real screens with fictional data only. It never
// initializes the phone's SMS provider or reads its photo library.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  const photoPaths = [
    'assets/preview/01-car.png',
    'assets/preview/02-ice-cream.png',
    'assets/preview/03-sunflowers.png',
    'assets/preview/04-clownfish.png',
    'assets/preview/05-field.png',
    'assets/preview/06-cows.png',
    'assets/preview/07-rooftop.png',
  ];
  final photos = await Future.wait(
    List.generate(photoPaths.length, (index) async {
      final data = await rootBundle.load(photoPaths[index]);
      return MessageAttachment(
        kind: MessageAttachmentKind.image,
        uri: 'preview-photo-${index + 1}',
        mimeType: 'image/png',
        name: 'Photo ${index + 1}',
        thumbnailBytes: data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        ),
      );
    }),
  );
  runApp(PreviewCaptureApp(photos: photos));
}

class PreviewCaptureApp extends StatefulWidget {
  const PreviewCaptureApp({super.key, required this.photos});

  final List<MessageAttachment> photos;

  @override
  State<PreviewCaptureApp> createState() => _PreviewCaptureAppState();
}

class _PreviewCaptureAppState extends State<PreviewCaptureApp> {
  static const _styleName = String.fromEnvironment(
    'PREVIEW_STYLE',
    defaultValue: 'ios3',
  );
  static const _colorName = String.fromEnvironment(
    'PREVIEW_COLOR',
    defaultValue: 'green',
  );
  static final _style = switch (_styleName) {
    'ios17' => InterfaceStyle.ios17,
    'ios26' => InterfaceStyle.ios26,
    _ => InterfaceStyle.ios3,
  };

  final _navigatorKey = GlobalKey<NavigatorState>();
  final _composer = PreviewComposerController();
  final _settingsScrollController = ScrollController();
  final _settings = AppSettingsController()
    ..language = AppLanguage.english
    ..emojiStyle = EmojiStyle.apple
    ..interfaceStyle = _style
    ..sentBubbleColor = _colorName == 'blue'
        ? SentBubbleColor.blue
        : SentBubbleColor.green;
  final _smsController = AndroidSmsController();
  final _messagesRevision = ValueNotifier<int>(0);
  final _syncProgress = ValueNotifier<SmsSyncProgress>(SmsSyncProgress.idle);
  final _pendingMessages = <ChatMessage>[];
  late List<Conversation> _conversations;

  Conversation get _featured => _conversations.first;

  @override
  void initState() {
    super.initState();
    _conversations = _seedConversations();
    SchedulerBinding.instance.addTimingsCallback(_recordTimings);
  }

  // Capture protocol. The app reports READY once its first frame has really
  // been rasterized. The recorder then starts and sets the Android property
  // debug.bluebubbles.preview to "start", so the scenario only begins while
  // the recording is running. Without that signal it begins after 30 seconds.
  static const _startProperty = 'debug.bluebubbles.preview';
  bool _ready = false;
  bool _started = false;
  final _buildMicros = <int>[];
  final _rasterMicros = <int>[];
  final _vsyncStarts = <int>[];

  void _recordTimings(List<FrameTiming> timings) {
    if (!_ready) {
      _ready = true;
      debugPrint('BLUEBUBBLES_PREVIEW_READY $_styleName $_colorName');
      unawaited(_waitForStartSignal());
    }
    if (!_started) return;
    for (final timing in timings) {
      _buildMicros.add(timing.buildDuration.inMicroseconds);
      _rasterMicros.add(timing.rasterDuration.inMicroseconds);
      _vsyncStarts.add(timing.timestampInMicroseconds(FramePhase.vsyncStart));
    }
  }

  Future<void> _waitForStartSignal() async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!_started && DateTime.now().isBefore(deadline)) {
      try {
        final result = await Process.run('getprop', [_startProperty]);
        if ('${result.stdout}'.trim() == 'start') break;
      } on Object {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    _start();
  }

  void _start() {
    if (_started || !mounted) return;
    _started = true;
    debugPrint('BLUEBUBBLES_PREVIEW_STARTED');
    unawaited(_play().whenComplete(_reportTimings));
  }

  void _reportTimings() {
    int percentile(List<int> values, double p) {
      if (values.isEmpty) return 0;
      final sorted = [...values]..sort();
      return sorted[((sorted.length - 1) * p).round()];
    }
    final gaps = <int>[
      for (var i = 1; i < _vsyncStarts.length; i++)
        _vsyncStarts[i] - _vsyncStarts[i - 1],
    ].where((gap) => gap < 250000).toList();
    debugPrint('BLUEBUBBLES_PREVIEW_TIMINGS frames=${_buildMicros.length} '
        'build_p50_ms=${percentile(_buildMicros, .5) / 1000} '
        'build_p90_ms=${percentile(_buildMicros, .9) / 1000} '
        'raster_p50_ms=${percentile(_rasterMicros, .5) / 1000} '
        'raster_p90_ms=${percentile(_rasterMicros, .9) / 1000} '
        'frame_gap_p50_ms=${percentile(gaps, .5) / 1000} '
        'frame_gap_p90_ms=${percentile(gaps, .9) / 1000}');
    debugPrint('BLUEBUBBLES_PREVIEW_DONE $_styleName $_colorName');
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_recordTimings);
    _smsController.dispose();
    _messagesRevision.dispose();
    _syncProgress.dispose();
    _settings.dispose();
    _settingsScrollController.dispose();
    super.dispose();
  }

  List<Conversation> _seedConversations() {
    final now = DateTime.now();
    Conversation item(
      String id,
      String name,
      String received,
      String sent,
      int minutesAgo, {
      int unread = 0,
    }) =>
        Conversation(
          id: 'preview-$id',
          title: name,
          preview: received,
          updatedAt: now.subtract(Duration(minutes: minutesAgo)),
          avatarColors: const [Color(0xFF91B7D5), Color(0xFF5F86AE)],
          unreadCount: unread,
          messages: [
            ChatMessage(
              id: '$id-1',
              text: sent,
              sentAt: now.subtract(Duration(minutes: minutesAgo + 2)),
              isFromMe: true,
            ),
            ChatMessage(
              id: '$id-2',
              text: received,
              sentAt: now.subtract(Duration(minutes: minutesAgo)),
              isFromMe: false,
            ),
          ],
        );

    return [
      item('emma', 'Emma', 'Perfect, see you there!',
          'Are we still meeting tonight?', 2, unread: 1),
      item('alex', 'Alex', 'The photos look amazing.',
          'I finally found the trail.', 18),
      item('mom', 'Mom', 'Call me when you get home.',
          'I will, thanks!', 43),
      item('jordan', 'Jordan', 'Saturday works for me.',
          'How about this weekend?', 92, unread: 1),
      item('sam', 'Sam', 'See you soon!', 'I am on my way.', 180),
    ];
  }

  Future<void> _pause(int seconds) =>
      Future<void>.delayed(Duration(seconds: seconds));

  Future<void> _play() async {
    await _pause(3);
    if (!mounted) return;
    unawaited(_navigatorKey.currentState!
        .push(CupertinoPageRoute<void>(builder: (_) => _conversationScreen()))
        .then((_) {}));
    await _pause(2);
    await _composer.type('I can pick you up at six.');
    if (!mounted) return;
    await _pause(1);
    _composer.send();
    await _pause(2);
    _queueIncoming('Sounds good 👍 See you soon.');
    await _pause(2);
    if (!mounted) return;
    unawaited(_composer.openGallery());
    await _pause(3);
    if (!mounted) return;
    await _composer.scrollGalleryToLast();
    await _pause(1);
    _composer.selectPhoto(widget.photos.length - 1);
    await _composer.type("This is where we're going tonight.");
    await _pause(1);
    _composer.send();
    await _pause(3);
    if (!mounted) return;
    _navigatorKey.currentState!.pop();
    setState(() {});
    await _pause(2);
    if (!mounted) return;
    unawaited(_navigatorKey.currentState!
        .push(CupertinoPageRoute<void>(builder: (_) => _settingsScreen()))
        .then((_) {}));
    await _pause(3);
    if (!mounted || !_settingsScrollController.hasClients) return;
    await _settingsScrollController.animateTo(
      460.0
          .clamp(0, _settingsScrollController.position.maxScrollExtent)
          .toDouble(),
      duration: const Duration(seconds: 2),
      curve: Curves.easeInOut,
    );
  }

  void _addMessage(String text, {
    required bool fromMe,
    MessageAttachment? attachment,
  }) {
    final now = DateTime.now();
    _featured.messages.add(ChatMessage(
      id: 'preview-${now.microsecondsSinceEpoch}',
      text: text,
      sentAt: now,
      isFromMe: fromMe,
      attachment: attachment,
    ));
    _featured
      ..preview = attachment == null ? text : 'Photo'
      ..updatedAt = now;
  }

  void _sendPreviewAttachment(MessageAttachment attachment, String caption) {
    if (_style == InterfaceStyle.ios3 && caption.trim().isNotEmpty) {
      _addMessage('', fromMe: true, attachment: attachment);
      _addMessage(caption, fromMe: true);
    } else {
      _addMessage(caption, fromMe: true, attachment: attachment);
    }
  }

  void _queueIncoming(String text) {
    final now = DateTime.now();
    _pendingMessages.add(ChatMessage(
      id: 'preview-${now.microsecondsSinceEpoch}',
      text: text,
      sentAt: now,
      isFromMe: false,
    ));
    _messagesRevision.value++;
  }

  Future<int> _loadConversation(Conversation conversation) async {
    if (conversation == _featured && _pendingMessages.isNotEmpty) {
      conversation.messages.addAll(_pendingMessages);
      conversation
        ..preview = _pendingMessages.last.text
        ..updatedAt = DateTime.now();
      _pendingMessages.clear();
    }
    return conversation.messages.length;
  }

  Widget _conversationScreen() => ConversationScreen(
        conversation: _featured,
        allConversations: _conversations,
        messagesPreloaded: true,
        messagesChangedRevision: _messagesRevision,
        onLoad: () => _loadConversation(_featured),
        onLoadOlder: () async => 0,
        onSend: (text) => _addMessage(text, fromMe: true),
        onSendAttachment: _sendPreviewAttachment,
        onRetrySend: (_) {},
        onCall: () {},
        onOpenContact: () {},
        previewComposerController: _composer,
        previewGalleryImages: widget.photos,
      );

  Widget _settingsScreen() => SettingsScreen(
        conversations: _conversations,
        onImported: (items) => setState(() => _conversations = items),
        smsController: _smsController,
        onEnableSmsMode: () async => false,
        onReloadPhoneMessages: () async {},
        previewScrollController: _settingsScrollController,
      );

  Widget _listScreen() => ConversationListScreen(
        interfaceStyle: _style,
        conversations: _conversations,
        loadingConversations: false,
        loadError: null,
        onSend: (conversation, text) => _addMessage(text, fromMe: true),
        onSendAttachment: (conversation, attachment, caption) =>
            _sendPreviewAttachment(attachment, caption),
        onRetrySend: (conversation, message) {},
        onReplaceConversations: (items) =>
            setState(() => _conversations = items),
        smsController: _smsController,
        onEnableSmsMode: () async => false,
        onReloadPhoneMessages: () async {},
        onDeleteConversation: (conversation) async {},
        onLoadConversation: _loadConversation,
        onLoadOlderConversation: (conversation) async => 0,
        onCallConversation: (conversation) {},
        onOpenConversationContact: (conversation) {},
        onConversationVisibilityChanged: (visible, conversation) {},
        openConversationMessagesRevision: _messagesRevision,
        syncProgress: _syncProgress,
        onSearchMessages: (query) async => <SmsSearchHit>[],
      );

  @override
  Widget build(BuildContext context) => AppSettingsScope(
        controller: _settings,
        child: CupertinoApp(
          navigatorKey: _navigatorKey,
          title: 'BlueBubbles Preview',
          debugShowCheckedModeBanner: false,
          locale: const Locale('en'),
          supportedLocales: MessageStatusStrings.supportedLocales,
          localizationsDelegates: const [
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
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
                fontFamilyFallback: ['Apple Color Emoji', 'Noto Color Emoji'],
                color: CupertinoColors.black,
              ),
            ),
            applyThemeToAll: true,
          ),
          home: _listScreen(),
        ),
      );
}
