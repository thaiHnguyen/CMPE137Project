/// Converts spoken descriptions into one of the application's six moods.
///
/// The matcher supports:
/// - Mood synonyms.
/// - Multi-word phrases.
/// - Negated phrases such as "I am not excited".
/// - Opposite-mood conversion.
class MoodTextMatcher {
  MoodTextMatcher._();

  /// Opposite relationships used for negated statements.
  static const Map<String, String> _opposites = {
    'Hopeful': 'Gloomy',
    'Gloomy': 'Hopeful',
    'Happy': 'Melancholy',
    'Melancholy': 'Happy',
    'Calm': 'Excited',
    'Excited': 'Calm',
  };

  /// Each synonym is assigned to only one mood.
  ///
  /// Avoiding duplicate words prevents a phrase such as
  /// "I am not excited" from being incorrectly matched as Happy.
  static const Map<String, List<String>> _moodTerms = {
    'Hopeful': [
      'hopeful',
      'hope',
      'optimistic',
      'optimism',
      'encouraged',
      'encouraging',
      'confident',
      'confidence',
      'inspired',
      'inspiration',
      'reassured',
      'reassuring',
      'promising',
      'positive',
      'positivity',
      'motivated',
      'motivation',
      'looking forward',
      'looking forward to it',
      'things will get better',
      'better days ahead',
      'there is hope',
      'i can do this',
      'i believe in myself',
      'expecting good things',
      'feeling good about the future',
      'excited about the future',
      'ready for the future',
    ],

    'Gloomy': [
      'gloomy',
      'gloom',
      'down',
      'sad',
      'sadness',
      'unhappy',
      'miserable',
      'misery',
      'depressed',
      'depressing',
      'depression',
      'hopeless',
      'hopelessness',
      'despair',
      'despairing',
      'discouraged',
      'discouraging',
      'negative',
      'negativity',
      'pessimistic',
      'pessimism',
      'low',
      'feeling low',
      'feel low',
      'feeling down',
      'feel down',
      'not okay',
      'not doing well',
      'having a bad day',
      'bad day',
      'not feeling good',
      'feel terrible',
      'feeling terrible',
      'feel awful',
      'feeling awful',
      'feel bad',
      'feeling bad',
      'nothing is going right',
      'everything is going wrong',
      'lost',
      'empty',
      'hurt',
      'heartbroken',
      'brokenhearted',
      'crying',
      'want to cry',
      'about to cry',
      'emotionally exhausted',
      'emotionally drained',
      'tired of everything',
      'cannot handle anything',
      'cant handle anything',
    ],

    'Happy': [
      'happy',
      'happiness',
      'glad',
      'cheerful',
      'cheery',
      'joyful',
      'joy',
      'delighted',
      'delight',
      'pleased',
      'satisfied',
      'upbeat',
      'good',
      'great',
      'wonderful',
      'excellent',
      'amazing',
      'fantastic',
      'awesome',
      'fun',
      'playful',
      'lighthearted',
      'merry',
      'laughing',
      'smiling',
      'having fun',
      'in a good mood',
      'feeling good',
      'feel good',
      'feeling great',
      'feel great',
      'doing well',
      'doing good',
      'having a good day',
      'good day',
      'best day',
      'life is good',
      'everything is good',
      'feeling lucky',
      'grateful',
      'thankful',
      'blessed',
    ],

    'Melancholy': [
      'melancholy',
      'melancholic',
      'nostalgic',
      'nostalgia',
      'wistful',
      'wistfulness',
      'bittersweet',
      'lonely',
      'loneliness',
      'alone',
      'solitary',
      'reflective',
      'thoughtful',
      'pensive',
      'somber',
      'subdued',
      'blue',
      'downcast',
      'mournful',
      'mourning',
      'regretful',
      'regret',
      'longing',
      'yearning',
      'missing someone',
      'miss someone',
      'thinking about the past',
      'remembering the past',
      'thinking about old times',
      'thinking about memories',
      'old memories',
      'in my feelings',
      'feeling emotional',
      'emotionally sensitive',
      'quietly sad',
      'a little sad',
      'kind of sad',
      'feeling lonely',
      'feel lonely',
      'feel alone',
      'feeling alone',
      'missing home',
      'homesick',
      'thinking deeply',
      'lost in thought',
    ],

    'Calm': [
      'calm',
      'calmness',
      'peaceful',
      'peace',
      'relaxed',
      'relaxation',
      'relaxing',
      'serene',
      'serenity',
      'tranquil',
      'tranquility',
      'quiet',
      'still',
      'comfortable',
      'content',
      'balanced',
      'centered',
      'grounded',
      'safe',
      'secure',
      'rested',
      'refreshed',
      'chill',
      'chilled',
      'laid back',
      'at ease',
      'easygoing',
      'unbothered',
      'stable',
      'settled',
      'composed',
      'patient',
      'mindful',
      'present',
      'clear headed',
      'clear minded',
      'no stress',
      'not stressed',
      'stress free',
      'feeling okay',
      'feel okay',
      'doing okay',
      'taking it easy',
      'having a quiet day',
      'having a peaceful day',
      'want to relax',
      'need to relax',
      'just want peace',
      'nothing is bothering me',
    ],

    'Excited': [
      'excited',
      'excitement',
      'thrilled',
      'thrill',
      'enthusiastic',
      'enthusiasm',
      'energetic',
      'energy',
      'eager',
      'eagerness',
      'hyped',
      'hype',
      'pumped',
      'adventurous',
      'adventure',
      'passionate',
      'passion',
      'animated',
      'lively',
      'electric',
      'buzzing',
      'fired up',
      'charged up',
      'ready to go',
      'cannot wait',
      'cant wait',
      'looking forward',
      'looking forward to it',
      'really looking forward',
      'so excited',
      'very excited',
      'super excited',
      'feeling energetic',
      'feel energetic',
      'feeling alive',
      'feel alive',
      'want to celebrate',
      'ready for an adventure',
      'in the mood for adventure',
      'something exciting',
      'big plans',
      'good news',
      'great news',
      'feeling enthusiastic',
    ],
  };

  /// Matches a spoken phrase to one of the six moods.
  ///
  /// Examples:
  ///
  /// "I feel down" -> Gloomy
  /// "I feel happy" -> Happy
  /// "I am not excited" -> Calm
  /// "I do not feel calm" -> Excited
  /// "I don't feel hopeful" -> Gloomy
  static String? match(String phrase) {
    final normalizedPhrase = _normalize(phrase);

    if (normalizedPhrase.isEmpty) {
      return null;
    }

    final matchedTerm = _findMatchingTerm(normalizedPhrase);

    if (matchedTerm == null) {
      return null;
    }

    final detectedMood = matchedTerm.mood;

    // A negated mood is converted to its opposite mood.
    if (_isNegated(
      normalizedPhrase,
      matchedTerm.startIndex,
    )) {
      return _opposites[detectedMood] ?? detectedMood;
    }

    return detectedMood;
  }

  /// Converts speech to lowercase words without punctuation.
  static String _normalize(String phrase) {
    return phrase
        .toLowerCase()
        .replaceAll("'", '')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Finds the longest complete mood term in the spoken phrase.
  static _MoodMatch? _findMatchingTerm(String phrase) {
    final matches = <_MoodMatch>[];

    for (final moodEntry in _moodTerms.entries) {
      for (final term in moodEntry.value) {
        final normalizedTerm = _normalize(term);

        if (normalizedTerm.isEmpty) {
          continue;
        }

        final startIndex = _findWholePhrase(
          phrase,
          normalizedTerm,
        );

        if (startIndex != -1) {
          matches.add(
            _MoodMatch(
              mood: moodEntry.key,
              term: normalizedTerm,
              startIndex: startIndex,
            ),
          );
        }
      }
    }

    if (matches.isEmpty) {
      return null;
    }

    // Longer phrases are more specific than shorter words.
    matches.sort(
      (first, second) {
        return second.term.length.compareTo(
          first.term.length,
        );
      },
    );

    return matches.first;
  }

  /// Finds a complete word or phrase without matching partial words.
  static int _findWholePhrase(
    String phrase,
    String term,
  ) {
    final pattern = RegExp(
      r'(?<![a-z0-9])' +
          RegExp.escape(term) +
          r'(?![a-z0-9])',
    );

    return pattern.firstMatch(phrase)?.start ?? -1;
  }

  /// Checks whether a mood term is preceded by a negation.
  static bool _isNegated(
    String phrase,
    int moodStartIndex,
  ) {
    final textBeforeMood =
        phrase.substring(0, moodStartIndex).trim();

    if (textBeforeMood.isEmpty) {
      return false;
    }

    final words = textBeforeMood.split(' ');

    // Only inspect nearby words so an unrelated "not" earlier
    // in the sentence does not negate the mood.
    final firstNearbyWord =
        words.length > 7 ? words.length - 7 : 0;

    final nearbyWords = words
        .sublist(firstNearbyWord)
        .join(' ');

    const negationWords = [
      'not',
      'never',
      'dont',
      'doesnt',
      'didnt',
      'isnt',
      'arent',
      'wasnt',
      'werent',
      'cannot',
      'cant',
      'no longer',
      'without',
    ];

    for (final negation in negationWords) {
      final pattern = RegExp(
        r'(^|\s)' +
            RegExp.escape(negation) +
            r'($|\s)',
      );

      if (pattern.hasMatch(nearbyWords)) {
        return true;
      }
    }

    return false;
  }
}

/// Stores a detected mood term and its location in the phrase.
class _MoodMatch {
  const _MoodMatch({
    required this.mood,
    required this.term,
    required this.startIndex,
  });

  final String mood;
  final String term;
  final int startIndex;
}