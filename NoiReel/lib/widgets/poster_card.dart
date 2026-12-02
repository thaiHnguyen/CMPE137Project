import 'package:flutter/material.dart';

import '../api/models.dart';

/// Poster, title and year for one movie or show (GU-01.04, GU-02.03)
class PosterCard extends StatelessWidget {
  /// Creates a [PosterCard].
  const PosterCard({super.key, required this.title, this.onTap});

  /// Width of the poster. Height follows the 2:3 poster shape
  static const width = 120.0;

  /// The title to show
  final TitleCard title;

  /// Called when the card is tapped
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final url = title.posterUrl;

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PosterImage(url: url, type: title.type),
            const SizedBox(height: 6),
            Text(
              title.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (title.year != null)
              Text('${title.year}', style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// A rounded 2:3 poster. Shows a movie or TV placeholder while it
/// loads, if it fails, or if there's no poster (GU-02.03)
class PosterImage extends StatelessWidget {
  /// Creates a [PosterImage]
  const PosterImage({super.key, required this.url, required this.type});

  final String? url; // Poster image, or null for the placeholder
  final String type; // `movie` or `tv`, picks the placeholder icon

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: url == null
            ? _Placeholder(type: type)
            : LayoutBuilder(
                builder: (context, constraints) => Image.network(
                  url,
                  fit: BoxFit.cover,
                  // Decode at the size it's shown, not TMDB's full 500 px
                  // (about 1.5 MB each in memory), so screens full of
                  // posters load faster and use far less memory
                  cacheWidth: _decodeWidth(context, constraints.maxWidth),
                  // Show the placeholder while loading or if it fails
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : _Placeholder(type: type),
                  errorBuilder: (context, error, stack) =>
                      _Placeholder(type: type),
                ),
              ),
      ),
    );
  }

  /// The poster's width in device pixels, at most TMDB's 500. Null (full
  /// size) when the width isn't known
  static int? _decodeWidth(BuildContext context, double width) {
    if (!width.isFinite || width <= 0) return null;
    final pixels = (width * MediaQuery.devicePixelRatioOf(context)).ceil();
    return pixels > 500 ? 500 : pixels;
  }
}

/// One poster in a poster grid (home's Discovery grid, a mood's page)
/// Posters only, the name is read by screen readers,
/// shown on hover, and on the details page
class GridPoster extends StatelessWidget {
  /// Creates a [GridPoster]
  const GridPoster({super.key, required this.title, required this.onTap});

  final TitleCard title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: title.year == null ? title.name : '${title.name}, ${title.year}',
      excludeSemantics: true,
      child: Tooltip(
        message: title.name,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: PosterImage(url: title.posterUrl, type: title.type),
        ),
      ),
    );
  }
}

/// Grid layout for poster grids: 3 across on a phone, more on wider
/// screens
const posterGridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 160,
  childAspectRatio: 2 / 3,
  mainAxisSpacing: 8,
  crossAxisSpacing: 8,
);

/// Shown when a title has no poster, or while it loads
class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.secondary,
      child: Center(
        child: Icon(
          type == 'tv' ? Icons.tv : Icons.movie_outlined,
          size: 40,
          color: colors.onSecondary,
        ),
      ),
    );
  }
}