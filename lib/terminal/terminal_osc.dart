final _controlCharacters = RegExp(
  r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]',
);

String terminalOscText(String value, {required int limit}) =>
    String.fromCharCodes(
      value.replaceAll(_controlCharacters, ' ').trim().runes.take(limit),
    );

String? terminalOscDirectory(String value) {
  if (value.length > 8192 || _controlCharacters.hasMatch(value)) return null;
  if (value.startsWith('/')) return value;
  final uri = Uri.tryParse(value);
  if (uri?.scheme != 'file' || uri!.hasQuery || uri.hasFragment) return null;
  // Only the path is used. SFTP always uses the tab's existing SSH target.
  try {
    final path = Uri.decodeComponent(uri.path);
    return path.startsWith('/') && !_controlCharacters.hasMatch(path)
        ? path
        : null;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

Uri? terminalOscLink(String value) {
  if (value.length > 4096 || _controlCharacters.hasMatch(value)) return null;
  final uri = Uri.tryParse(value);
  return uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}
