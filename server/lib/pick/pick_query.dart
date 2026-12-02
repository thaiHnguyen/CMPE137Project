/// Stay with the feeling, or move toward its opposite (RU-07)
enum PickMode {
  /// Titles for the mood you're in
  match,

  /// Titles for the opposite mood, to lift or settle it
  regulate,
}

/// The answers to Pick for me's questions
typedef PickQuery = ({int moodId, PickMode mode, int? maxMinutes});

/// Longest `minutes` allowed (10 hours)
const maxPickMinutes = 600;

/// Reads `?mood=3&mode=match|regulate&minutes=90`. `mode` defaults to
/// match; no `minutes` means any length. Returns null and a message for
/// a bad value
({PickQuery? query, String? error}) parsePickQuery(
  Map<String, String> params,
) {
  final mood = int.tryParse(params['mood'] ?? '');
  if (mood == null || mood < 1) {
    return (query: null, error: 'mood must be a mood id.');
  }

  final rawMode = params['mode'] ?? 'match';
  final mode = PickMode.values.where((m) => m.name == rawMode).firstOrNull;
  if (mode == null) {
    return (query: null, error: 'mode must be match or regulate.');
  }

  final rawMinutes = params['minutes'];
  final minutes = rawMinutes == null ? null : int.tryParse(rawMinutes);
  if (rawMinutes != null &&
      (minutes == null || minutes < 1 || minutes > maxPickMinutes)) {
    return (
      query: null,
      error: 'minutes must be from 1 to $maxPickMinutes, or left out.',
    );
  }

  return (query: (moodId: mood, mode: mode, maxMinutes: minutes), error: null);
}
