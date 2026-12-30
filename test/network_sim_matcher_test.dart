import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SimMatcher', () {
    test('a pattern without a wildcard matches the whole path', () {
      const m = SimMatcher(pattern: 'a.co/users');
      expect(m.matches(Uri.parse('https://a.co/users'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://a.co/users-admin'), 'GET'), isFalse);
    });

    test('* spans any run of characters, slashes included', () {
      const m = SimMatcher(pattern: '*/api/users/*');
      expect(m.matches(Uri.parse('https://a.co/api/users/42'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://a.co/v2/api/users/42/roles'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://a.co/api/orders/42'), 'GET'), isFalse);
    });

    test('the query string and the port are not part of the match', () {
      const m = SimMatcher(pattern: 'a.co/users');
      expect(m.matches(Uri.parse('https://a.co:8080/users?page=2'), 'GET'), isTrue);
    });

    test('host and path match regardless of case', () {
      const m = SimMatcher(pattern: 'API.Foo.com/Users');
      expect(m.matches(Uri.parse('https://api.foo.com/users'), 'GET'), isTrue);
    });

    test('the method narrows the match, * accepts any', () {
      const post = SimMatcher(method: 'POST', pattern: '*/checkout');
      expect(post.matches(Uri.parse('https://a.co/checkout'), 'POST'), isTrue);
      expect(post.matches(Uri.parse('https://a.co/checkout'), 'GET'), isFalse);
      expect(post.matches(Uri.parse('https://a.co/checkout'), 'post'), isTrue);
      const any = SimMatcher(pattern: '*/checkout');
      expect(any.matches(Uri.parse('https://a.co/checkout'), 'DELETE'), isTrue);
    });

    test('regex metacharacters are literal', () {
      const m = SimMatcher(pattern: 'a.co/v1+beta/(x)');
      expect(m.matches(Uri.parse('https://a.co/v1+beta/(x)'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://axco/v1beta/x'), 'GET'), isFalse);
    });

    test('a blank pattern matches nothing, never everything', () {
      for (final p in <String>['', '   ']) {
        expect(SimMatcher(pattern: p).matches(Uri.parse('https://a.co/x'), 'GET'), isFalse);
      }
    });

    test('a pattern starting with / is a path, matched against any host', () {
      // What a tester types first: they think in paths, not in host+path.
      const m = SimMatcher(pattern: '/users/*');
      expect(m.matches(Uri.parse('https://jsonplaceholder.typicode.com/users/1'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://other.co/users/9'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://a.co/orders/1'), 'GET'), isFalse);
    });

    test('a path pattern is still anchored', () {
      const m = SimMatcher(pattern: '/users');
      expect(m.matches(Uri.parse('https://a.co/users'), 'GET'), isTrue);
      expect(m.matches(Uri.parse('https://a.co/users-admin'), 'GET'), isFalse);
      expect(m.matches(Uri.parse('https://a.co/v1/users'), 'GET'), isFalse);
    });

    test('a pattern naming a host still has to match it', () {
      const m = SimMatcher(pattern: 'a.co/users');
      expect(m.matches(Uri.parse('https://b.co/users'), 'GET'), isFalse);
    });

    test('patternFor turns a request into a starting pattern', () {
      expect(
        SimMatcher.patternFor(Uri.parse('https://a.co:8080/api/users/42?x=1')),
        'a.co/api/users/42',
      );
    });
  });

  group('SimEndpointRule', () {
    test('carries a matcher, its rules and whether it is on', () {
      const rule = SimEndpointRule(matcher: SimMatcher(pattern: '*/x'));
      expect(rule.enabled, isTrue, reason: 'a new rule starts enabled');
      expect(rule.rules, const SimRules());
      expect(rule.copyWith(enabled: false).enabled, isFalse);
      expect(rule.copyWith(enabled: false).matcher, rule.matcher);
    });

    test('equal rules compare equal', () {
      const a = SimEndpointRule(
        matcher: SimMatcher(method: 'GET', pattern: '*/x'),
      );
      const b = SimEndpointRule(
        matcher: SimMatcher(method: 'GET', pattern: '*/x'),
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });
}
