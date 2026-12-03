import 'package:server/pick/pick_query.dart';
import 'package:test/test.dart';

void main() {
  group('parsePickQuery', () {
    test('mood alone: match mode, any length', () {
      final q = parsePickQuery({'mood': '3'}).query!;
      expect(q.moodId, 3);
      expect(q.mode, PickMode.match);
      expect(q.maxMinutes, isNull);
    });

    test('regulate with a time limit', () {
      final q = parsePickQuery({
        'mood': '4',
        'mode': 'regulate',
        'minutes': '120',
      }).query!;
      expect(q.mode, PickMode.regulate);
      expect(q.maxMinutes, 120);
    });

    test('rejects a missing or bad mood', () {
      expect(parsePickQuery({}).error, isNotNull);
      expect(parsePickQuery({'mood': 'calm'}).error, isNotNull);
      expect(parsePickQuery({'mood': '0'}).error, isNotNull);
    });

    test('rejects an unknown mode', () {
      expect(parsePickQuery({'mood': '1', 'mode': 'lift'}).error, isNotNull);
    });

    test('seen: comma-separated title ids, empty by default', () {
      expect(parsePickQuery({'mood': '1'}).query!.seen, isEmpty);
      expect(
        parsePickQuery({'mood': '1', 'seen': '12, 40,7'}).query!.seen,
        [12, 40, 7],
      );
      expect(parsePickQuery({'mood': '1', 'seen': '12,x'}).error, isNotNull);
      final tooMany = List.generate(101, (i) => i + 1).join(',');
      expect(parsePickQuery({'mood': '1', 'seen': tooMany}).error, isNotNull);
    });

    test('minutes must be 1 to 600', () {
      expect(parsePickQuery({'mood': '1', 'minutes': '0'}).error, isNotNull);
      expect(parsePickQuery({'mood': '1', 'minutes': '601'}).error, isNotNull);
      expect(parsePickQuery({'mood': '1', 'minutes': 'x'}).error, isNotNull);
      expect(parsePickQuery({'mood': '1', 'minutes': '600'}).query, isNotNull);
    });
  });
}
