/// Everything an install ever says about itself: which build it runs and
/// the phone's language. Nothing the user typed, no event, no date of
/// birth and no device identifier fits in here, and the security rules
/// refuse any other field.
final class InstallReport {
  const InstallReport({
    required this.version,
    required this.build,
    required this.lang,
  });

  /// `1.4.1`.
  final String version;

  /// The Play version code, e.g. 10.
  final int build;

  /// The phone's language code, e.g. `en` or `hi`.
  final String lang;

  @override
  bool operator ==(Object other) =>
      other is InstallReport &&
      other.version == version &&
      other.build == build &&
      other.lang == lang;

  @override
  int get hashCode => Object.hash(version, build, lang);

  @override
  String toString() => 'InstallReport($version+$build, $lang)';
}

/// An install as the owner's console sees it.
final class InstallRecord {
  const InstallRecord({
    required this.id,
    required this.firstSeen,
    required this.lastSeen,
    required this.version,
    required this.build,
    required this.lang,
  });

  /// A random id made by the backend for this install; not a person.
  final String id;

  /// When this install first reported (UTC).
  final DateTime firstSeen;

  /// When it last reported (UTC); at most once a day.
  final DateTime lastSeen;
  final String version;
  final int build;
  final String lang;
}
