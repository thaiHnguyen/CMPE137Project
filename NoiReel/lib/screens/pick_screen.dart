import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../widgets/fade_slide_in.dart';
import 'pick_questions_screen.dart';
/// The Pick for me tab (RU-05, RU-07): Manual and Automatic.
///
/// Manual asks how you feel, whether to stay with it or regulate it, and
/// how much time you have, then shows a discovery queue of the 12 titles
/// that fit best, one at a time
class PickScreen extends StatelessWidget {
  /// Creates the Pick for me tab
  const PickScreen({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    final navText = Theme.of(context).colorScheme.onSecondary;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('NOIREEL'),
          bottom: TabBar(
            labelColor: navText,
            unselectedLabelColor: navText.withValues(alpha: 0.6),
            indicatorColor: navText,
            indicatorWeight: 3,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
            dividerColor: Colors.transparent,
            tabs: const [
              Tab(text: 'Manual'),
              Tab(text: 'Automatic'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _IntroCard(
              icon: Icons.quiz_outlined,
              heading: 'Pick for me',
              text:
                  'Tell us how you feel, whether to stay with it or '
                  'regulate it, and how much time you have. Then see your '
                  '12 best matches one at a time. A skipped title '
                  "doesn't come back.",
              action: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PickQuestionsScreen(api: api),
                  ),
                ),
                child: const Text('Start'),
              ),
            ),
            const _IntroCard(
              icon: Icons.auto_awesome_outlined,
              heading: 'Automatic',
              text:
                  'Coming soon: NoiReel reads your mood from your voice '
                  'or a photo and builds the queue for you.',
            ),
          ],
        ),
      ),
    );
  }
}

/// A bordered card in the theme's colors with an icon, a heading, a
/// description and an optional button
class _IntroCard extends StatelessWidget {
  const _IntroCard({
    required this.icon,
    required this.heading,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String heading;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.colorScheme.onSurface;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: FadeSlideIn(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: body.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(icon, size: 40, color: body.withValues(alpha: 0.85)),
                  const SizedBox(height: 12),
                  Text(
                    heading,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: 20),
                    SizedBox(height: 48, child: action),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}