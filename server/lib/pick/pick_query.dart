/// Stay with the feeling, or move toward its opposite (RU-07)
enum PickMode {
  /// Titles for the mood you're in
  match,

  /// Titles for the opposite mood, to lift or settle it
  regulate,
}

/// The answers to Pick for me's questions
typedef PickQuery = ({
  int moodId,
  PickMode mode,
  int? maxMinutes,
  List<int> seen,
});

/// Longest `minutes` allowed (10 hours)
const maxPickMinutes = 600;

/// Most ids `seen` may hold
const maxPickSeen = 100;

/// Reads `?mood=3&mode=match|regulate&minutes=90&seen=12,40,7`. `mode`
/// defaults to match; no `minutes` means any length. `seen` lists titles
/// shown in recent queues, to avoid when there are enough others.
/// Returns null and a message for a bad value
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

  final rawSeen = params['seen'] ?? '';
  final seen = <int>[];
  for (final part in rawSeen.split(',')) {
    if (part.trim().isEmpty) continue;
    final id = int.tryParse(part.trim());
    if (id == null || id < 1) {
      return (query: null, error: 'seen must be title ids, like 12,40,7.');
    }
    seen.add(id);
  }
  if (seen.length > maxPickSeen) {
    return (query: null, error: 'seen can hold at most $maxPickSeen ids.');
  }

  return (
    query: (moodId: mood, mode: mode, maxMinutes: minutes, seen: seen),
    error: null,
  );
}
