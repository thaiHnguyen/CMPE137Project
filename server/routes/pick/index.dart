import 'package:dart_frog/dart_frog.dart';
import 'package:server/auth/current_user.dart';
import 'package:server/auth/http_helpers.dart';
import 'package:server/browse/paging.dart';
import 'package:server/dao/mood_dao.dart';
import 'package:server/dao/pick_dao.dart';
import 'package:server/pick/pick_query.dart';

/// GET /pick?mood=3&mode=match|regulate[&minutes=90][&seen=12,40]
/// Pick for me's discovery queue (RU-05, RU-07): the 12 titles that best
/// fit how you feel (match) or its opposite (regulate), and fit in the
/// time you have. Picked at random from the best matches, so each queue
/// is different, avoiding the `seen` titles while there are others
///
/// Logging in is optional; with it, titles you already logged, rated or
/// reviewed are left out
///
/// 200 {mood, mode, targetMoodIds, titles} - 400 bad query, or regulate
/// for a mood with no opposite - 404 no such mood
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) return methodNotAllowed();

  final parsed = parsePickQuery(context.request.uri.queryParameters);
  final query = parsed.query;
  if (query == null) return _invalid(parsed.error!);

  final mood = await context.read<MoodDao>().findActive(query.moodId);
  if (mood == null) return notFound('Mood');

  final targets = query.mode == PickMode.match
      ? [mood.id]
      : mood.counterMoodIds;
  if (targets.isEmpty) {
    return _invalid('${mood.name} has no opposite mood to regulate toward.');
  }

  final viewer = await currentUser(context);
  final titles = await context.read<PickDao>().queue(
        targets,
        maxMinutes: query.maxMinutes,
        seen: query.seen,
        viewerId: viewer?.userId,
      );
  return Response.json(
    body: {
      'mood': mood.toJson(),
      'mode': query.mode.name,
      'targetMoodIds': targets,
      'titles': [for (final t in titles) t.toJson()],
    },
  );
}

Response _invalid(String message) => Response.json(
      statusCode: 400,
      body: {'error': 'invalid', 'message': message},
    );
