import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('XrayNaming', () {
    test('toSnakeCase', () {
      expect(XrayNaming.toSnakeCase('LoginPage'), 'login_page');
      expect(XrayNaming.toSnakeCase('HTTPServer'), 'http_server');
      expect(XrayNaming.toSnakeCase('Hello, World!'), 'hello_world');
      expect(XrayNaming.toSnakeCase(''), '');
    });

    test('screenName from class or path', () {
      expect(XrayNaming.screenName('_LoginPageState'), 'login_page');
      expect(XrayNaming.screenName('LoginPage'), 'login_page');
      expect(XrayNaming.screenName('lib/screens/checkout_view.dart'), 'checkout_view');
      expect(XrayNaming.screenName(''), 'screen');
    });

    test('buildId uses label, falls back to index, caps label length', () {
      expect(
        XrayNaming.buildId(screen: 'LoginPage', widgetType: 'ElevatedButton', label: 'Sign in'),
        'login_page_elevated_button_sign_in',
      );
      expect(
        XrayNaming.buildId(screen: 'LoginPage', widgetType: 'TextField', index: 2),
        'login_page_text_field_2',
      );
      final long = XrayNaming.buildId(
        screen: 'A',
        widgetType: 'Chip',
        label: 'this label is much longer than twenty four chars',
      );
      expect(long.length, lessThanOrEqualTo('a_chip_'.length + XrayNaming.maxLabelLength));
      expect(long.endsWith('_'), isFalse);
    });

    test('custom template', () {
      expect(
        XrayNaming.buildId(
          screen: 'Home',
          widgetType: 'IconButton',
          label: 'Add',
          template: 'qa_{screen}_{label}',
        ),
        'qa_home_add',
      );
    });

    test('resolveCollisions only suffixes duplicates, deterministically', () {
      expect(XrayNaming.resolveCollisions(['a', 'b', 'a', 'a']), ['a_1', 'b', 'a_2', 'a_3']);
      expect(XrayNaming.resolveCollisions(['x', 'y']), ['x', 'y']);
      expect(XrayNaming.resolveCollisions(['a', 'a', 'a_1']), ['a_2', 'a_3', 'a_1']);
    });
  });

  group('XrayCatalog', () {
    test('normalize strips generics, named ctors and private aliases', () {
      expect(XrayCatalog.normalize('DropdownButton<String>'), 'DropdownButton');
      expect(XrayCatalog.normalize('ElevatedButton.icon'), 'ElevatedButton');
      expect(XrayCatalog.normalize('_FilledButtonWithIcon'), 'FilledButton');
    });

    test('isTarget: defaults, custom, all-widgets', () {
      expect(XrayCatalog.isTarget('TextButton'), isTrue);
      expect(XrayCatalog.isTarget('Text'), isFalse);
      expect(XrayCatalog.isTarget('MyButton'), isFalse);
      expect(XrayCatalog.isTarget('MyButton', custom: {'MyButton'}), isTrue);
      expect(XrayCatalog.isTarget('Card', includeAll: true), isTrue);
      expect(XrayCatalog.isTarget('Padding', includeAll: true), isFalse);
      expect(XrayCatalog.isTarget('_Private', includeAll: true), isFalse);
    });
  });
}
