import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../widgets/action_colors.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/mood_chip.dart';
import 'discovery_queue_screen.dart';

/// One answer to "How much time do you have?"
typedef PickTime = ({String label, int? minutes});

/// The time choices. A show fits when one episode does
const pickTimes = <PickTime>[
  (label: 'Under 45 min', minutes: 45),
  (label: 'Under 1½ hours', minutes: 90),
  (label: 'Under 2 hours', minutes: 120),
  (label: 'Under 2½ hours', minutes: 150),
  (label: 'Any length', minutes: null),
];

/// Pick for me's three questions: how you feel, stay or regulate, and how
/// much time you have. "Show my picks" opens the discovery queue
class PickQuestionsScreen extends StatefulWidget {
  /// Creates the questions page
  const PickQuestionsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<PickQuestionsScreen> createState() => _PickQuestionsScreenState();
}

class _PickQuestionsScreenState extends State<PickQuestionsScreen> {
  late Future<List<Mood>> _moods = widget.api.getMoods();

  Mood? _mood;
  PickMode? _mode;
  PickTime? _time;

  bool get _ready => _mood != null && _mode != null && _time != null;

  void _pickMood(Mood mood) {
    setState(() {
      _mood = mood;
      // A mood with no opposite can't be regulated
      if (_mode == PickMode.regulate && mood.counterMoodIds.isEmpty) {
        _mode = null;
      }
    });
  }

  void _start() {
    final mood = _mood;
    final mode = _mode;
    final time = _time;
    if (mood == null || mode == null || time == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DiscoveryQueueScreen(
          api: widget.api,
          mood: mood,
          mode: mode,
          maxMinutes: time.minutes,
        ),
      ),
    );
  }

  /// "Happy", or "Hopeful and Calm" for a mood with two opposites
  static String _names(List<int> ids, List<Mood> all) {
    final names = [
      for (final id in ids) ...all.where((m) => m.id == id).map((m) => m.name),
    ];
    if (names.length <= 1) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} '
        'and ${names.last}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navText = theme.colorScheme.onSecondary;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 96,
        leading: TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          style: TextButton.styleFrom(
            foregroundColor: navText,
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: const Text('Cancel'),
        ),
        title: const Text('NOIREEL'),
      ),
      body: FutureBuilder<List<Mood>>(
        future: _moods,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snapshot.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => setState(() {
                        _moods = widget.api.getMoods();
                      }),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }

          final moods = snapshot.data!;
          final mood = _mood;
          final opposite = mood == null
              ? null
              : _names(mood.counterMoodIds, moods);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                children: [
                  FadeSlideIn.staggered(
                    index: 0,
                    child: _Question(
                      number: 1,
                      text: 'How do you feel?',
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final m in moods)
                            MoodChip(
                              name: m.name,
                              selected: _mood?.id == m.id,
                              onTap: () => _pickMood(m),
                            ),
                        ],
                      ),
                    ),
                  ),
                  FadeSlideIn.staggered(
                    index: 1,
                    child: _Question(
                      number: 2,
                      text: 'Stay with it, or regulate it?',
                      child: Column(
                        children: [
                          _Option(
                            title: 'Stay with it',
                            subtitle: mood == null
                                ? 'Titles that match how you feel'
                                : 'Titles that feel ${mood.name}',
                            selected: _mode == PickMode.match,
                            onTap: () => setState(() => _mode = PickMode.match),
                          ),
                          const SizedBox(height: 10),
                          _Option(
                            title: 'Regulate it',
                            subtitle: mood == null
                                ? 'Titles that feel the opposite'
                                : opposite!.isEmpty
                                ? '${mood.name} has no opposite mood yet'
                                : 'Titles that feel $opposite instead',
                            selected: _mode == PickMode.regulate,
                            onTap: mood != null && opposite!.isEmpty
                                ? null
                                : () =>
                                      setState(() => _mode = PickMode.regulate),
                          ),
                        ],
                      ),
                    ),
                  ),
                  FadeSlideIn.staggered(
                    index: 2,
                    child: _Question(
                      number: 3,
                      text: 'How much time do you have?',
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final t in pickTimes)
                            _Pill(
                              label: t.label,
                              selected: _time == t,
                              onTap: () => setState(() => _time = t),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _ready ? _start : null,
                      child: const Text('Show my picks'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "1  How do you feel?" and its choices
class _Question extends StatelessWidget {
  const _Question({
    required this.number,
    required this.text,
    required this.child,
  });

  final int number;
  final String text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'QUESTION $number OF 3',
            style: theme.textTheme.labelLarge?.copyWith(
              letterSpacing: 1.4,
              color: body.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// A bordered choice with a title and a line under it. Picked: a thicker
/// border and a check. [onTap] null: dimmed and not tappable
class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.colorScheme.onSurface;
    final enabled = onTap != null;
    final radius = BorderRadius.circular(12);
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: selected ? body : body.withValues(alpha: 0.3),
                width: selected ? 2.5 : 1.5,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: body.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    key: ValueKey(selected),
                    color: selected
                        ? activeActionColor(
                            context,
                            background: theme.scaffoldBackgroundColor,
                          )
                        : body.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded choice: filled in the button color when picked, outlined in
/// the text color when not
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = scheme.onSurface;
    final radius = BorderRadius.circular(20);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? scheme.primary : Colors.transparent,
            borderRadius: radius,
            border: Border.all(
              color: selected ? scheme.primary : body.withValues(alpha: 0.5),
              width: 2,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? scheme.onPrimary : body,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }
}
