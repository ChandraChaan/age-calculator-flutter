import 'dart:convert';

/// What the running build should do about updating.
enum UpdateState {
  /// Up to date, or nothing is known.
  none,

  /// A newer build is on Google Play; the app keeps working.
  available,

  /// This build is older than the owner allows; the app asks to update.
  required,
}

/// One announcement from the owner, shown as a card until it is closed.
final class Notice {
  const Notice({
    required this.id,
    required this.title,
    this.body = '',
    this.link,
  });

  static const maxId = 40;
  static const maxTitle = 80;
  static const maxBody = 500;
  static const maxLink = 300;

  /// Changes when the owner publishes a new announcement, so a closed one
  /// stays closed and a new one shows again.
  final String id;
  final String title;
  final String body;

  /// An `https://` page a tap opens, if any.
  final String? link;

  /// Null unless [value] is a well-formed announcement.
  static Notice? tryParse(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final title = value['title'];
    final body = value['body'];
    final link = value['link'];
    if (id is! String || id.isEmpty || id.length > maxId) return null;
    if (title is! String || title.trim().isEmpty || title.length > maxTitle) {
      return null;
    }
    if (body != null && (body is! String || body.length > maxBody)) {
      return null;
    }
    return Notice(
      id: id,
      title: title,
      body: body as String? ?? '',
      link: isSafeLink(link) ? link as String : null,
    );
  }

  /// Only `https://` links are ever opened.
  static bool isSafeLink(Object? value) {
    if (value is! String || value.length > maxLink) return false;
    final uri = Uri.tryParse(value);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'body': body,
    'link': ?link,
  };

  @override
  bool operator ==(Object other) =>
      other is Notice &&
      other.id == id &&
      other.title == title &&
      other.body == body &&
      other.link == link;

  @override
  int get hashCode => Object.hash(id, title, body, link);
}

/// The owner's remote settings: the single Firestore document `config/app`.
///
/// Parsing never throws: a missing or malformed field falls back to "no
/// update, no announcement", so a bad document can never lock the app.
final class RemoteSettings {
  const RemoteSettings({this.minBuild = 0, this.latestBuild = 0, this.notice});

  static const none = RemoteSettings();

  /// Builds below this must update before the app can be used. 0 = off.
  final int minBuild;

  /// The newest build on Google Play. Builds below it are offered the
  /// update. 0 = off.
  final int latestBuild;

  final Notice? notice;

  factory RemoteSettings.fromMap(Map<Object?, Object?> map) {
    final minBuild = _build(map['minBuild']);
    final latestBuild = _build(map['latestBuild']);
    return RemoteSettings(
      minBuild: minBuild,
      // The newest build can never be older than the oldest allowed one.
      latestBuild: latestBuild < minBuild ? minBuild : latestBuild,
      notice: Notice.tryParse(map['notice']),
    );
  }

  /// The settings kept on the phone between launches; [none] when [text]
  /// is missing or unreadable.
  factory RemoteSettings.decode(String? text) {
    if (text == null || text.isEmpty) return none;
    try {
      final value = jsonDecode(text);
      return value is Map ? RemoteSettings.fromMap(value) : none;
    } on FormatException {
      return none;
    }
  }

  static int _build(Object? value) => value is int && value > 0 ? value : 0;

  Map<String, Object?> toMap() => {
    'minBuild': minBuild,
    'latestBuild': latestBuild,
    'notice': ?notice?.toMap(),
  };

  String encode() => jsonEncode(toMap());

  /// What a build numbered [build] should do. An unknown build (0) is
  /// never asked to update.
  UpdateState updateFor(int build) {
    if (build <= 0) return UpdateState.none;
    if (build < minBuild) return UpdateState.required;
    if (build < latestBuild) return UpdateState.available;
    return UpdateState.none;
  }

  @override
  bool operator ==(Object other) =>
      other is RemoteSettings &&
      other.minBuild == minBuild &&
      other.latestBuild == latestBuild &&
      other.notice == notice;

  @override
  int get hashCode => Object.hash(minBuild, latestBuild, notice);
}
