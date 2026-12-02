import 'package:mysql_client/mysql_client.dart';

/// One title in Pick for me's discovery queue: the card, plus what the
/// queue shows under the poster (makers, length and primary mood)
class PickTitle {
  /// Builds a [PickTitle] from a row selected by `PickDao`
  PickTitle.fromRow(ResultSetRow row)
      : id = int.parse(row.colByName('title_id')!),
        type = row.colByName('type')!,
        name = row.colByName('name')!,
        year = _int(row.colByName('release_year')),
        posterUrl = row.colByName('poster_url'),
        runtimeMin = _int(row.colByName('runtime_min')),
        seasons = _int(row.colByName('num_seasons')),
        episodes = _int(row.colByName('num_episodes')),
        makers = (row.colByName('makers') ?? '')
            .split('\u001F')
            .where((name) => name.isNotEmpty)
            .toList();

  /// `titles.title_id`
  final int id;
  /// `movie` or `tv`
  final String type;
  /// Title name
  final String name;
  /// Release year, if known
  final int? year;
  /// Poster image, if any
  final String? posterUrl;
  /// Movie length, or episode length for TV
  final int? runtimeMin;
  /// TV seasons
  final int? seasons;
  /// TV episodes
  final int? episodes;
  /// Directors (movies) or creators (TV)
  final List<String> makers;

  /// The primary mood tag, filled in by `PickDao`
  ({int id, String name, String? colorHex})? primaryMood;

  /// JSON sent to the app
  Map<String, dynamic> toJson() => {
        'titleId': id,
        'type': type,
        'name': name,
        'year': year,
        'posterUrl': posterUrl,
        'runtimeMin': runtimeMin,
        'seasons': seasons,
        'episodes': episodes,
        'makers': makers,
        'primaryMood': primaryMood == null
            ? null
            : {
                'moodId': primaryMood!.id,
                'name': primaryMood!.name,
                'colorHex': primaryMood!.colorHex,
              },
      };

  static int? _int(String? v) => v == null ? null : int.parse(v);
}
