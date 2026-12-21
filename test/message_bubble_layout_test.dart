import 'package:bluebubbles/models/conversation.dart';
import 'package:bluebubbles/widgets/message_bubble.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('phone links preserve the visible number and ignore URLs', () {
    const text = 'Call +33 (0)6 12 34 56 78 or 202-555-0123. '
        'Visit https://example.com/1234567890';
    final numbers = findPhoneNumbers(text);

    expect(numbers, hasLength(2));
    expect(
      text.substring(numbers.first.start, numbers.first.end),
      '+33 (0)6 12 34 56 78',
    );
    expect(numbers.first.number, '+33612345678');
    expect(numbers.last.number, '2025550123');
    expect(findPhoneNumbers('Meeting on 25.10.2026'), isEmpty);
    expect(findPhoneNumbers('Meeting on 2026-10-25'), isEmpty);
  });

  testWidgets('a short message bubble shrink-wraps its text', (tester) async {
    final message = ChatMessage(
      id: 'layout-test',
      text: 'Hi',
      sentAt: DateTime(2026),
      isFromMe: true,
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(
            child: MessageBubble(
              message: message,
              showTail: true,
              compactTop: false,
            ),
          ),
        ),
      ),
    );

    final text = find.text('Hi');
    final bubble = find
        .ancestor(of: text, matching: find.byType(CustomPaint))
        .first;

    expect(tester.widget<Text>(text).textAlign, TextAlign.left);
    expect(tester.getSize(bubble).width, lessThan(80));
  });

  testWidgets('a phone number in a bubble opens the dial action',
      (tester) async {
    String? dialedNumber;
    final message = ChatMessage(
      id: 'phone-test',
      text: '+33 6 12 34 56 78',
      sentAt: DateTime(2026),
      isFromMe: false,
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(
            child: MessageBubble(
              message: message,
              showTail: true,
              compactTop: false,
              onDialNumber: (number) => dialedNumber = number,
            ),
          ),
        ),
      ),
    );

    final text = tester.widget<Text>(find.text('+33 6 12 34 56 78'));
    final link = (text.textSpan! as TextSpan).children!.single as TextSpan;
    expect(link.style?.decoration, TextDecoration.underline);
    await tester.tap(find.text('+33 6 12 34 56 78'));
    expect(dialedNumber, '+33612345678');
  });
}
