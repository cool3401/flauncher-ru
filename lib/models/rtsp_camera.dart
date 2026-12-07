/// Камера видеонаблюдения, подключаемая по RTSP-адресу.
class RtspCamera {
  final String name;
  final String url;

  const RtspCamera(this.name, this.url);

  Map<String, dynamic> toJson() => {'name': name, 'url': url};

  static RtspCamera fromJson(Map<String, dynamic> json) =>
      RtspCamera(json['name'] as String? ?? 'Камера', json['url'] as String);

  static final RegExp _credentials = RegExp(r'^rtsp://([^/@]*)@');

  /// Адрес для показа на экране — пароль скрыт.
  String get maskedUrl {
    final Match? match = _credentials.firstMatch(url);
    if (match == null) return url;
    final String user = match.group(1)!.split(':').first;
    return url.replaceRange(match.start, match.end,
        user.isEmpty ? '' : '$user:••••@');
  }
}
