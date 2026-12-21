import 'package:flutter_test/flutter_test.dart';
import 'package:wise/features/settings/domain/app_settings.dart';

void main() {
  group('normalizeServerUrl', () {
    test('returns null for local-only input', () {
      expect(normalizeServerUrl(null), isNull);
      expect(normalizeServerUrl(''), isNull);
      expect(normalizeServerUrl('   \t\n  '), isNull);
    });

    test('normalizes valid Render, local and path addresses', () {
      expect(
        normalizeServerUrl('https://wise.onrender.com'),
        'https://wise.onrender.com',
      );
      expect(
        normalizeServerUrl('  https://wise.onrender.com/  '),
        'https://wise.onrender.com',
      );
      expect(
        normalizeServerUrl('HTTPS://Wise.OnRender.COM///'),
        'https://wise.onrender.com',
      );
      expect(
        normalizeServerUrl('https://wise.onrender.com/Path/To///'),
        'https://wise.onrender.com/Path/To',
      );
      expect(
        normalizeServerUrl('https://wise.onrender.com:8443'),
        'https://wise.onrender.com:8443',
      );
      expect(
        normalizeServerUrl('https://wise.onrender.com:443/'),
        'https://wise.onrender.com:443',
      );
      expect(
        normalizeServerUrl('http://localhost:3000'),
        'http://localhost:3000',
      );
      expect(
        normalizeServerUrl('http://127.0.0.1:8080/api/'),
        'http://127.0.0.1:8080/api',
      );
      expect(
        normalizeServerUrl('http://[::1]:8080/path/'),
        'http://[::1]:8080/path',
      );
      expect(
        normalizeServerUrl('https://wise.onrender.com/api/v1'),
        'https://wise.onrender.com/api/v1',
      );
      expect(
        normalizeServerUrl('HTTP://Example.COM:65535'),
        'http://example.com:65535',
      );
    });

    test('rejects every invalid address shape without repairing it', () {
      const invalid = [
        'wise.onrender.com',
        '//example.com',
        'https://',
        'http://',
        'https:///path',
        'ftp://example.com',
        'ws://example.com',
        'file:///tmp/file',
        'mailto:owner@example.com',
        'https:example.com',
        '://example.com',
        'https://example.com:abc',
        'https://example.com:',
        'https://example.com:0',
        'https://example.com:-1',
        'https://example.com:65536',
        'https://example.com:99999',
        'https://example.com:80:90',
        'https://user@example.com',
        'https://user:pass@example.com',
        'https://@example.com',
        'https://example.com?x=1',
        'https://example.com?',
        'https://example.com/path?query=1',
        'https://example.com#fragment',
        'https://example.com#',
        'https://exa mple.com',
        'https://example.com/a b',
        'https://example.com/\tpath',
        'https://example.com/\npath',
        'https://example.com/\x00',
        'https://example.com/\x01path',
        'https://example.com/\x7f',
        'https://example.com\\path',
      ];
      for (final input in invalid) {
        expect(
          () => normalizeServerUrl(input),
          throwsFormatException,
          reason: 'Should reject "$input"',
        );
      }
    });
  });

  test('AppSettings defaults and equality', () {
    expect(AppSettings.defaults.serverUrl, isNull);
    expect(const AppSettings(), AppSettings.defaults);
    expect(
      const AppSettings(serverUrl: 'https://wise.onrender.com'),
      const AppSettings(serverUrl: 'https://wise.onrender.com'),
    );
    expect(
      const AppSettings(serverUrl: 'https://wise.onrender.com').hashCode,
      const AppSettings(serverUrl: 'https://wise.onrender.com').hashCode,
    );
    expect(
      AppSettings.defaults,
      isNot(const AppSettings(serverUrl: 'https://wise.onrender.com')),
    );
  });
}
