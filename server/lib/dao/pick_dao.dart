import 'package:mysql_client/mysql_client.dart';
import 'package:server/models/pick.dart';

/// Builds Pick for me's discovery queue (RU-05, RU-07) from `title_moods`
class PickDao {
  /// Creates a DAO on a connection pool (normally the shared `db`)
  PickDao(this._db);

  final MySQLConnectionPool _db;

  /// Titles in one queue
  static const queueSize = 12;

  /// How many of the best matches a queue is drawn from. Bigger gives
  /// more variety between queues; smaller keeps every pick a strong fit
  static const poolSize = 60;

  /// [queueSize] titles drawn at random from the [poolSize] that best fit
  /// any of [moodIds], then shown best fit first. Every call gives a
  /// different queue.
  ///
  /// - [seen]: titles shown in recent queues. They're only used when the
  ///   pool runs out of others
  /// - [maxMinutes]: only movies that short, or shows whose episodes are;
  ///   titles with no known length are left out. Null means any length
  /// - [viewerId]: leaves out titles that user already logged, rated or
  ///   reviewed. Null for a guest
  ///
  /// Same TMDB vote floor and poster rule as the mood rows and Discovery,
  /// so the queue isn't filled with unknown titles
  Future<List<PickTitle>> queue(
    List<int> moodIds, {
    int? maxMinutes,
    int? viewerId,
    List<int> seen = const [],
  }) async {
    if (moodIds.isEmpty) return [];
    final params = <String, dynamic>{'limit': queueSize, 'pool': poolSize};
    final moods = _inList('m', moodIds, params);
    // Unseen titles first (false sorts before true), then random
    final seenFirst =
        seen.isEmpty ? '' : 'c.title_id IN (${_inList('s', seen, params)}), ';

    final filters = StringBuffer();
    if (maxMinutes != null) {
      params['minutes'] = maxMinutes;
      filters.write('\n    AND t.runtime_min IS NOT NULL '
          'AND t.runtime_min <= :minutes');
    }
    if (viewerId != null) {
      params['viewer'] = viewerId;
      filters.write('''

    AND NOT EXISTS (SELECT 1 FROM watch_logs w
                    WHERE w.user_id = :viewer AND w.title_id = t.title_id)
    AND NOT EXISTS (SELECT 1 FROM ratings r
                    WHERE r.user_id = :viewer AND r.title_id = t.title_id)
    AND NOT EXISTS (SELECT 1 FROM reviews v
                    WHERE v.user_id = :viewer AND v.title_id = t.title_id)''');
    }

    // The pool: best fit to any of the moods, then TMDB rating and
    // popularity to break ties, like the mood rows. Then a random
    // [queueSize] of it. Makers are joined with the unit separator
    // (U+001F) so a name with a comma stays whole
    final sql = '''
SELECT c.*,
        (SELECT GROUP_CONCAT(p.name ORDER BY cr.billing_order IS NULL,
                              cr.billing_order, p.name SEPARATOR '\u001F')
          FROM title_credits cr JOIN people p ON p.person_id = cr.person_id
          WHERE cr.title_id = c.title_id
            AND cr.role = IF(c.type = 'tv', 'creator', 'director')) AS makers
FROM (
  SELECT t.title_id, t.type, t.name, t.release_year, t.poster_url,
          t.runtime_min, t.num_seasons, t.num_episodes,
          MAX(tm.mood_score) AS fit
  FROM title_moods tm
  JOIN titles t ON t.title_id = tm.title_id
  WHERE tm.mood_id IN ($moods) AND tm.mood_score > 0
    AND t.poster_url IS NOT NULL
    AND (tm.community_count > 0 OR tm.is_curated
          OR t.tmdb_vote_count = 0 OR t.tmdb_vote_count >= 200)$filters
  GROUP BY t.title_id
  ORDER BY fit DESC, t.tmdb_vote_avg DESC, t.popularity DESC, t.title_id
  LIMIT :pool
) AS c
ORDER BY ${seenFirst}RAND()
LIMIT :limit''';

    final res = await _db.execute(sql, params);
    // Best fit first within the queue
    final rows = res.rows.toList()
      ..sort(
        (a, b) => double.parse(b.colByName('fit')!)
            .compareTo(double.parse(a.colByName('fit')!)),
      );
    final titles = rows.map(PickTitle.fromRow).toList();
    if (titles.isEmpty) return titles;

    // Each title's primary mood tag, in one query
    final tagParams = <String, dynamic>{};
    final ids = _inList('t', [for (final t in titles) t.id], tagParams);
    final tags = await _db.execute('''
SELECT title_id, mood_id, mood_name, color_hex
FROM title_mood_tags
WHERE tag_rank = 1 AND title_id IN ($ids)''', tagParams);
    final byTitle = {
      for (final row in tags.rows)
        int.parse(row.colByName('title_id')!): (
          id: int.parse(row.colByName('mood_id')!),
          name: row.colByName('mood_name')!,
          colorHex: row.colByName('color_hex'),
        ),
    };
    for (final t in titles) {
      t.primaryMood = byTitle[t.id];
    }
    return titles;
  }

  /// ":m0, :m1, ..." for an IN list, adding each value to [params]
  static String _inList(
    String prefix,
    List<int> values,
    Map<String, dynamic> params,
  ) {
    final names = <String>[];
    for (final (i, v) in values.indexed) {
      params['$prefix$i'] = v;
      names.add(':$prefix$i');
    }
    return names.join(', ');
  }
}
