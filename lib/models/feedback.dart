enum FeedbackKind {
  idea('Idea'),
  problem('Problem'),
  praise('Praise');

  const FeedbackKind(this.label);

  final String label;

  /// Unknown values read as an idea, so an old build can still show notes
  /// sent by a newer one.
  static FeedbackKind parse(Object? value) => values.firstWhere(
    (kind) => kind.name == value,
    orElse: () => FeedbackKind.idea,
  );
}

/// A note the user is about to send to the developer.
final class FeedbackDraft {
  const FeedbackDraft({required this.kind, required this.text});

  /// The longest note the security rules accept.
  static const maxLength = 2000;

  final FeedbackKind kind;
  final String text;

  String get cleanText => text.trim();

  bool get isValid => cleanText.isNotEmpty && cleanText.length <= maxLength;
}

/// A note as the owner's console sees it.
final class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.installId,
    required this.at,
    required this.kind,
    required this.text,
    required this.lang,
    required this.version,
    required this.build,
    this.done = false,
    this.note = '',
  });

  /// The longest private note the owner can attach.
  static const maxNote = 500;

  final String id;

  /// The random id of the install that sent it; not a person.
  final String installId;
  final DateTime at;
  final FeedbackKind kind;
  final String text;
  final String lang;
  final String version;
  final int build;

  /// Marked as dealt with by the owner.
  final bool done;

  /// The owner's private note; never shown to the sender.
  final String note;

  FeedbackItem copyWith({bool? done, String? note}) => FeedbackItem(
    id: id,
    installId: installId,
    at: at,
    kind: kind,
    text: text,
    lang: lang,
    version: version,
    build: build,
    done: done ?? this.done,
    note: note ?? this.note,
  );
}
