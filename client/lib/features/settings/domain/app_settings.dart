/// Normalizes and validates an optional server address.
///
/// Null, empty or whitespace-only input means local-only mode and returns
/// null. Invalid addresses throw [FormatException] instead of being repaired.
String? normalizeServerUrl(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (RegExp(
    r'[\s\u0000-\u001F\u007F-\u009F]',
    unicode: true,
  ).hasMatch(trimmed)) {
    throw const FormatException(
      'The server address contains whitespace or control characters.',
    );
  }
  if (trimmed.contains('\\')) {
    throw const FormatException(
      'The server address contains an invalid character.',
    );
  }

  final uri = Uri.tryParse(trimmed);
  if (uri == null) {
    throw const FormatException('The server address is not a valid URL.');
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') {
    throw const FormatException(
      'The server address must use http:// or https://.',
    );
  }
  if (uri.host.isEmpty) {
    throw const FormatException('The server address must include a host.');
  }
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
    throw const FormatException(
      'The server address cannot include credentials, a query or a fragment.',
    );
  }

  final separatorIndex = trimmed.indexOf('://');
  if (separatorIndex <= 0 ||
      trimmed.substring(0, separatorIndex).toLowerCase() != scheme) {
    throw const FormatException(
      'The server address must use http:// or https://.',
    );
  }
  final afterScheme = trimmed.substring(separatorIndex + 3);
  final slashIndex = afterScheme.indexOf('/');
  final rawAuthority = slashIndex == -1
      ? afterScheme
      : afterScheme.substring(0, slashIndex);
  if (rawAuthority.isEmpty || rawAuthority.contains('@')) {
    throw const FormatException(
      'The server address cannot include credentials and must include a host.',
    );
  }
  final explicitPort = _parseExplicitPort(rawAuthority);

  final host = uri.host.toLowerCase();
  final hostText = host.contains(':') ? '[$host]' : host;
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  final buffer = StringBuffer('$scheme://$hostText');
  if (explicitPort != null) buffer.write(':$explicitPort');
  if (path.isNotEmpty) buffer.write(path);
  return buffer.toString();
}

int? _parseExplicitPort(String authority) {
  String? portText;
  if (authority.startsWith('[')) {
    final closeIndex = authority.indexOf(']');
    if (closeIndex == -1) {
      throw const FormatException('The server address has an invalid host.');
    }
    final rest = authority.substring(closeIndex + 1);
    if (rest.isNotEmpty) {
      if (!rest.startsWith(':')) {
        throw const FormatException('The server address has an invalid port.');
      }
      portText = rest.substring(1);
    }
  } else {
    final colonIndex = authority.indexOf(':');
    if (colonIndex != -1) {
      if (authority.indexOf(':', colonIndex + 1) != -1) {
        throw const FormatException('The server address has an invalid port.');
      }
      portText = authority.substring(colonIndex + 1);
    }
  }
  if (portText == null) return null;
  if (portText.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(portText)) {
    throw const FormatException('The server address has an invalid port.');
  }
  final port = int.tryParse(portText);
  if (port == null || port < 1 || port > 65535) {
    throw const FormatException('The server address port must be 1 to 65535.');
  }
  return port;
}

/// Local client settings. The defaults are local-only mode.
class AppSettings {
  const AppSettings({this.serverUrl});

  final String? serverUrl;

  static const AppSettings defaults = AppSettings();

  @override
  bool operator ==(Object other) {
    return other is AppSettings && other.serverUrl == serverUrl;
  }

  @override
  int get hashCode => serverUrl.hashCode;

  @override
  String toString() => 'AppSettings(serverUrl: ${serverUrl ?? 'null'})';
}
