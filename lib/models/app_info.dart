/// The running build: `1.4.1` and `10` for `version: 1.4.1+10`.
final class AppInfo {
  const AppInfo({required this.version, required this.build});

  /// When the platform could not say (tests, an unsupported platform).
  static const unknown = AppInfo(version: '', build: 0);

  /// Reads what the platform reports; anything malformed becomes unknown.
  factory AppInfo.parse({required String version, required String build}) {
    final number = int.tryParse(build.trim()) ?? 0;
    return AppInfo(version: version.trim(), build: number < 0 ? 0 : number);
  }

  final String version;

  /// The Play version code; 0 when unknown.
  final int build;

  bool get isKnown => version.isNotEmpty;

  /// `Version 1.4.1 (10)`, as shown at the bottom of Settings.
  String get label {
    if (!isKnown) return 'Version unknown';
    return build > 0 ? 'Version $version ($build)' : 'Version $version';
  }

  @override
  bool operator ==(Object other) =>
      other is AppInfo && other.version == version && other.build == build;

  @override
  int get hashCode => Object.hash(version, build);

  @override
  String toString() => 'AppInfo($version+$build)';
}
