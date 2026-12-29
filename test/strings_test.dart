import 'package:flutter/widgets.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

class _Custom extends DevtoolsStringsEn {
  const _Custom();
  @override
  String get tabLogs => 'Console';
}

void main() {
  group('DevtoolsStrings.resolve', () {
    test('custom strings win over everything', () {
      final s = DevtoolsStrings.resolve(
        custom: const _Custom(),
        override: const Locale('id'),
        contextLocale: const Locale('id'),
      );
      expect(s.tabLogs, 'Console');
    });

    test('override beats context and platform', () {
      final s = DevtoolsStrings.resolve(
        override: const Locale('en'),
        contextLocale: const Locale('id'),
        platformLocale: const Locale('id'),
      );
      expect(s, isA<DevtoolsStringsEn>());
    });

    test('context locale beats platform locale', () {
      final s = DevtoolsStrings.resolve(
        contextLocale: const Locale('id'),
        platformLocale: const Locale('en'),
      );
      expect(s, isA<DevtoolsStringsId>());
    });

    test('platform locale used when nothing else is set', () {
      final s = DevtoolsStrings.resolve(platformLocale: const Locale('id', 'ID'));
      expect(s, isA<DevtoolsStringsId>());
    });

    test('legacy "in" code maps to Indonesian', () {
      expect(DevtoolsStrings.forLocale(const Locale('in')), isA<DevtoolsStringsId>());
    });

    test('unknown language falls back to English', () {
      expect(DevtoolsStrings.forLocale(const Locale('fr')), isA<DevtoolsStringsEn>());
      expect(DevtoolsStrings.forLocale(null), isA<DevtoolsStringsEn>());
    });

    test('no explicit input follows the device locale and never throws', () {
      expect(DevtoolsStrings.resolve(), isA<DevtoolsStrings>());
    });

    test('en and id differ for user-facing text', () {
      const en = DevtoolsStringsEn();
      const id = DevtoolsStringsId();
      expect(en.clear, isNot(id.clear));
      expect(en.networkEmpty, isNot(id.networkEmpty));
      expect(id.xrayCopiedToast('a'), contains('a'));
    });
  });

  testWidgets('DevtoolsStrings.of reads the scope, else the context locale', (tester) async {
    late DevtoolsStrings fromScope;
    await tester.pumpWidget(
      DevtoolsStringsScope(
        strings: const DevtoolsStringsId(),
        child: Builder(
          builder: (context) {
            fromScope = DevtoolsStrings.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(fromScope, isA<DevtoolsStringsId>());
  });
}
