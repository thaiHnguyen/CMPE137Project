import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../auth/auth_scope.dart';
import '../widgets/action_colors.dart';
import '../widgets/dialogs.dart';
import '../widgets/library_events.dart';
import '../widgets/list_picker.dart';
import '../widgets/mood_chip.dart';
import '../widgets/poster_card.dart';
import 'login_screen.dart';
import 'register_screen.dart';
import 'title_details_screen.dart';

/// The titles shown in recent Pick for me queues, newest last. Sent as
/// `seen` so the next queue shows other titles. Kept until the app
/// closes, at most [max]
class PickHistory {
  PickHistory._();

  /// Most titles remembered (the server's limit for `seen`)
  static const max = 100;

  static final _ids = <int>[];

  /// The remembered titles, oldest first
  static List<int> get recent => List.unmodifiable(_ids);

  /// Remembers that [titleId] was shown
  static void add(int titleId) {
    _ids
      ..remove(titleId)
      ..add(titleId);
    if (_ids.length > max) _ids.removeAt(0);
  }

  /// Forgets everything (for tests)
  @visibleForTesting
  static void clear() => _ids.clear();
}

/// Pick for me's discovery queue, like Steam's: the 12 titles that fit
/// best, one at a time. Next asks first, because a skipped title can't be
/// brought back. Finish (which offers to add the pick on screen to the
/// Watchlist) or Cancel goes back to the Pick for me start
class DiscoveryQueueScreen extends StatefulWidget {
  /// Creates the queue for [mood] in [mode], no longer than [maxMinutes]
  /// (null: any length)
  const DiscoveryQueueScreen({
    super.key,
    required this.api,
    required this.mood,
    required this.mode,
    this.maxMinutes,
  });

  final ApiClient api;
  final Mood mood;
  final PickMode mode;
  final int? maxMinutes;

  @override
  State<DiscoveryQueueScreen> createState() => _DiscoveryQueueScreenState();
}

class _DiscoveryQueueScreenState extends State<DiscoveryQueueScreen> {
  Future<PickQueue>? _queue;
  int _index = 0; // The title on screen

  // Favorites and Watchlist state of the titles seen so far
  final _status = <int, TitleStatus>{};
  final _busy = <Collection>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queue ??= _load();
  }

  /// The signed-in user's token, or null for a guest or an admin (who
  /// can't save titles)
  String? get _token {
    final session = AuthScope.maybeOf(context)?.value;
    return session == null || session.isAdmin ? null : session.token;
  }

  Future<PickQueue> _load() async {
    final queue = await widget.api.getPickQueue(
      moodId: widget.mood.id,
      mode: widget.mode,
      maxMinutes: widget.maxMinutes,
      seen: PickHistory.recent,
      token: AuthScope.maybeOf(context)?.value?.token,
    );
    if (queue.titles.isNotEmpty) _shown(queue.titles.first);
    return queue;
  }

  void _retry() => setState(() {
    _index = 0;
    _queue = _load();
  });

  /// A pick came on screen: remember it for the next queue, and load
  /// its heart and clock
  void _shown(PickTitle pick) {
    PickHistory.add(pick.card.id);
    _loadStatus(pick.card.id);
  }

  /// Whether a title is already in Favorites and Watchlist, for the
  /// heart and clock
  Future<void> _loadStatus(int titleId) async {
    final token = _token;
    if (token == null || _status.containsKey(titleId)) return;
    try {
      final status = await widget.api.getTitleStatus(token, titleId);
      if (mounted) setState(() => _status[titleId] = status);
    } on ApiException {
      // The buttons still work; they start as "not added"
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Back to the Pick for me start
  void _close({String? message}) {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (message != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Finish: asks to add the pick on screen to the Watchlist, then goes
  /// back to the Pick for me start. Guests, admins and picks already in the
  /// Watchlist just finish. Closing the box stays in the queue
  Future<void> _finish(PickTitle pick) async {
    final token = _token;
    final card = pick.card;
    if (token == null || (_status[card.id]?.watchlist ?? false)) {
      _close(message: 'Queue finished.');
      return;
    }

    final add = await confirmFinish(context, card.name);
    if (add == null || !mounted) return;
    if (!add) {
      _close(message: 'Queue finished.');
      return;
    }

    try {
      await widget.api.setInCollection(
        token,
        card.id,
        Collection.watchlist,
        add: true,
      );
      notifyLibraryChanged();
      if (mounted) _close(message: 'Added "${card.name}" to your Watchlist.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _next(PickQueue queue) async {
    final current = queue.titles[_index];
    if (!await confirmSkip(context, current.card.name) || !mounted) return;
    setState(() {
      _index++;
      _busy.clear();
    });
    _shown(queue.titles[_index]);
  }

  /// A guest is asked to sign in; an admin is told they can't. Returns
  /// the token when the user can save titles
  Future<String?> _canSave() async {
    final auth = AuthScope.maybeOf(context);
    final session = auth?.value;
    if (auth == null || session == null) {
      final choice = await askGuestToSignIn(context, 'to save titles');
      if (choice == null || !mounted) return null;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => choice == GuestChoice.signIn
              ? LoginScreen(auth: auth!)
              : RegisterScreen(auth: auth!),
        ),
      );
      return null;
    }
    if (session.isAdmin) {
      _snack("Admin accounts can't save titles.");
      return null;
    }
    return session.token;
  }

  Future<void> _toggle(TitleCard card, Collection c) async {
    if (_busy.contains(c)) return;
    final token = await _canSave();
    if (token == null || !mounted) return;

    final before = _status[card.id] ?? TitleStatus(titleId: card.id);
    final add = !before.inCollection(c);
    setState(() {
      _busy.add(c);
      _status[card.id] = before.withCollection(c, add);
    });
    try {
      final saved = await widget.api.setInCollection(
        token,
        card.id,
        c,
        add: add,
      );
      notifyLibraryChanged();
      if (mounted) setState(() => _status[card.id] = saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _status[card.id] = before);
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(c));
    }
  }

  Future<void> _addToList(TitleCard card) async {
    final token = await _canSave();
    if (token == null || !mounted) return;
    final message = await addTitleToList(
      context,
      api: widget.api,
      token: token,
      titleId: card.id,
    );
    if (message != null) _snack(message);
  }

  void _openDetails(TitleCard card) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TitleDetailsScreen(api: widget.api, title: card),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final navText = Theme.of(context).colorScheme.onSecondary;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 96,
        leading: TextButton(
          onPressed: _close,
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
      body: FutureBuilder<PickQueue>(
        future: _queue,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _Message(
              text: '${snapshot.error}',
              button: 'Try again',
              onPressed: _retry,
            );
          }
          final queue = snapshot.data!;
          if (queue.titles.isEmpty) {
            return _Message(
              text:
                  'Nothing matches those answers yet. Try more time, or '
                  'the other choice for staying or regulating.',
              button: 'Change answers',
              onPressed: () => Navigator.of(context).pop(),
            );
          }
          return _queueView(queue);
        },
      ),
    );
  }

  Widget _queueView(PickQueue queue) {
    final theme = Theme.of(context);
    final body = theme.colorScheme.onSurface;
    final total = queue.titles.length;
    final pick = queue.titles[_index];
    final last = _index == total - 1;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            children: [
              Text(
                'PICK ${_index + 1} OF $total',
                style: theme.textTheme.labelLarge?.copyWith(
                  letterSpacing: 1.4,
                  color: body.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: (_index + 1) / total),
                  duration: const Duration(milliseconds: 300),
                  builder: (_, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 4,
                    color: activeActionColor(
                      context,
                      background: theme.scaffoldBackgroundColor,
                    ),
                    backgroundColor: body.withValues(alpha: 0.15),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0.15, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _PickCard(
                  key: ValueKey(pick.card.id),
                  pick: pick,
                  status: _status[pick.card.id],
                  busy: _busy,
                  onPoster: () => _openDetails(pick.card),
                  onFavorite: () => _toggle(pick.card, Collection.favorites),
                  onList: () => _addToList(pick.card),
                  onWatchlist: () => _toggle(pick.card, Collection.watchlist),
                ),
              ),
              const SizedBox(height: 28),
              if (last) ...[
                Text(
                  "That's the last pick in this queue.",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: body.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () => _finish(pick),
                        child: const Text('Finish'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: last ? null : () => _next(queue),
                        child: const Text('Next'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One pick: the poster with the heart, + and clock beside it, then
/// "Title (year)", "Directed by: ... · length" and the primary mood
class _PickCard extends StatelessWidget {
  const _PickCard({
    super.key,
    required this.pick,
    required this.status,
    required this.busy,
    required this.onPoster,
    required this.onFavorite,
    required this.onList,
    required this.onWatchlist,
  });

  final PickTitle pick;
  final TitleStatus? status;
  final Set<Collection> busy;
  final VoidCallback onPoster;
  final VoidCallback onFavorite;
  final VoidCallback onList;
  final VoidCallback onWatchlist;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = pick.card;
    final favorite = status?.favorite ?? false;
    final watchlist = status?.watchlist ?? false;
    final width = MediaQuery.sizeOf(context).width;
    final posterWidth = (width - 140).clamp(140.0, 230.0);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Same width as the buttons, so the poster stays centered
            const SizedBox(width: 56),
            SizedBox(
              width: posterWidth,
              child: Semantics(
                button: true,
                label: 'Open ${card.name}',
                child: GestureDetector(
                  onTap: onPoster,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: PosterImage(url: card.posterUrl, type: card.type),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SideButton(
                  icon: Icons.favorite_border,
                  onIcon: Icons.favorite,
                  on: favorite,
                  tooltip: favorite
                      ? 'Remove from Favorites'
                      : 'Add to Favorites',
                  busy: busy.contains(Collection.favorites),
                  onTap: onFavorite,
                ),
                const SizedBox(height: 10),
                _SideButton(
                  icon: Icons.add,
                  onIcon: Icons.add,
                  on: false,
                  tooltip: 'Add to a list',
                  busy: false,
                  onTap: onList,
                ),
                const SizedBox(height: 10),
                _SideButton(
                  icon: Icons.schedule,
                  onIcon: Icons.watch_later,
                  on: watchlist,
                  tooltip: watchlist
                      ? 'Remove from Watchlist'
                      : 'Add to Watchlist',
                  busy: busy.contains(Collection.watchlist),
                  onTap: onWatchlist,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          card.year == null ? card.name : '${card.name} (${card.year})',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        if (_facts(pick) case final facts?) ...[
          const SizedBox(height: 6),
          Text(
            facts,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
        ],
        if (pick.primaryMood case final mood?) ...[
          const SizedBox(height: 12),
          MoodChip(name: mood),
        ],
      ],
    );
  }

  /// "Directed by: Name · 2h 1m", or for a show "Created by: Name ·
  /// 2 seasons · 45m episodes". Null if none of it is known
  static String? _facts(PickTitle pick) {
    final tv = pick.card.type == 'tv';
    final runtime = pick.runtimeMin;
    final seasons = pick.seasons;
    final parts = [
      if (pick.makers.isNotEmpty)
        '${tv ? 'Created' : 'Directed'} by: ${pick.makers.join(', ')}',
      if (tv && seasons != null) '$seasons season${seasons == 1 ? '' : 's'}',
      if (runtime != null && runtime > 0)
        tv ? '${formatRuntime(runtime)} episodes' : formatRuntime(runtime),
    ];
    return parts.isEmpty ? null : parts.join('  ·  ');
  }
}

/// A square button beside the poster, in the nav bar's colors. [onIcon]
/// in the theme's button color shows it's on
class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.icon,
    required this.onIcon,
    required this.on,
    required this.tooltip,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final IconData onIcon;
  final bool on;
  final String tooltip;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = scheme.secondary;
    final fg = scheme.onSecondary;
    final onColor = activeActionColor(context, background: fill);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        toggled: icon == onIcon ? null : on,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: busy ? null : onTap,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 44,
              height: 44,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  on ? onIcon : icon,
                  key: ValueKey(on),
                  size: 26,
                  color: on ? onColor : fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A message with one button, for errors and an empty queue
class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.button,
    required this.onPressed,
  });

  final String text;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onPressed, child: Text(button)),
          ],
        ),
      ),
    );
  }
}
