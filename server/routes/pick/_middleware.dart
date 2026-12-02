import 'package:dart_frog/dart_frog.dart';
import 'package:server/dao/mood_dao.dart';
import 'package:server/dao/pick_dao.dart';
import 'package:server/dao/session_dao.dart';
import 'package:server/db.dart';

final _picks = PickDao(db);
final _moods = MoodDao(db);
final _sessions = SessionDao(db);

/// Makes the DAOs available to the /pick route
Handler middleware(Handler handler) {
  return handler
      .use(provider<PickDao>((_) => _picks))
      .use(provider<MoodDao>((_) => _moods))
      .use(provider<SessionDao>((_) => _sessions));
}
