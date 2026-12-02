import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/models.dart';

/// Asks which of the user's lists to add [titleId] to, then adds it at the
/// end. Returns a message to show ("Added to ...", "Already in ...", or
/// the server's error), or null if the user closed the picker
Future<String?> addTitleToList(
  BuildContext context, {
  required ApiClient api,
  required String token,
  required int titleId,
}) async {
  final picked = await showModalBottomSheet<UserListSummary>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => ListPicker(api: api, token: token),
  );
  if (picked == null) return null;

  try {
    final list = await api.getMyList(token, picked.id);
    if (list.entries.any((t) => t.id == titleId)) {
      return 'Already in "${list.name}".';
    }
    await api.updateList(
      token,
      list.id,
      name: list.name,
      description: list.description,
      titleIds: [for (final t in list.entries) t.id, titleId],
    );
    return 'Added to "${list.name}".';
  } on ApiException catch (e) {
    return e.message;
  }
}

/// Your lists to pick from, for "Add to a list" on a title's 3 dots
/// sheet and in Pick for me's queue
class ListPicker extends StatelessWidget {
  /// Creates the picker for the user behind [token]
  const ListPicker({super.key, required this.api, required this.token});

  final ApiClient api;
  final String token;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
        ),
        child: FutureBuilder<List<UserListSummary>>(
          future: api.getMyLists(token),
          builder: (context, snapshot) {
            Widget body;
            if (snapshot.connectionState != ConnectionState.done) {
              body = const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            } else if (snapshot.hasError) {
              body = Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${snapshot.error}', textAlign: TextAlign.center),
              );
            } else if (snapshot.data!.isEmpty) {
              body = const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  "You haven't made any lists yet. Make one from the List "
                  'tab on your Profile.',
                  textAlign: TextAlign.center,
                ),
              );
            } else {
              final lists = snapshot.data!;
              body = Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final list in lists)
                      ListTile(
                        leading: const Icon(Icons.list_alt),
                        title: Text(
                          list.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${list.entryCount} '
                          '${list.entryCount == 1 ? 'entry' : 'entries'}',
                        ),
                        onTap: () => Navigator.pop(context, list),
                      ),
                  ],
                ),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Add to a list',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                body,
                const SizedBox(height: 8),
              ],
            );
          },
        ),
      ),
    );
  }
}
