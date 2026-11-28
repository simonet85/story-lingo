import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/prefs/user_prefs_provider.dart';
import '../../../core/router/route_titles.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/async_state_view.dart';
import '../../../core/ui/section_header.dart';
import '../../content/data/content_repository.dart';
import '../../content/domain/catalogue.dart';
import '../../shell/presentation/storylingo_app_bar.dart';
import '../application/start_book_provider.dart';
import 'catalogue_book_card.dart';
import 'pilot_book_card.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogue = ref.watch(catalogueProvider);
    final startBook = ref.watch(startBookProvider);
    final prefs = ref.watch(userPrefsProvider);
    final wide = MediaQuery.sizeOf(context).width >= AppSizes.wideBreakpoint;

    return Scaffold(
      appBar: const StorylingoAppBar(title: RouteTitles.library),
      body: AsyncStateView<CatalogueView>(
        value: catalogue,
        errorTitle: 'Impossible de charger la bibliothèque.',
        onRetry: () {
          ref.invalidate(pilotBookProvider);
          ref.invalidate(catalogueProvider);
        },
        builder: (value) => ListView(
          padding: EdgeInsets.all(wide ? AppSpacing.xl : AppSpacing.lg),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide ? 1120 : AppSizes.tabContentMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader(title: 'Choisissez une histoire'),
                    if (value.isOffline) ...[
                      const SizedBox(height: AppSpacing.md),
                      _CatalogueNotice(
                        source: value.source,
                        onRetry: () => ref.invalidate(catalogueProvider),
                      ),
                    ],
                    _BookGrid(
                      books: booksForYou(
                        books: value.books
                            .where((book) => !book.isEmbedded)
                            .toList(growable: false),
                        level: prefs.level,
                        interests: prefs.interests,
                      ),
                      startBookId: startBook?.id,
                    ),
                    for (final _ in value.books.where((b) => b.isEmbedded))
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: PilotBookCard(
                          manifest: value.pilot,
                          isForYou: startBook?.id == value.pilot.id,
                          onRead: () => context.push(
                            '/read/${value.pilot.id}/'
                            '${value.pilot.chapters.first.id}',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({required this.books, required this.startBookId});

  final List<CatalogueBook> books;
  final String? startBookId;

  @override
  Widget build(BuildContext context) {
    if (books.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = switch (constraints.maxWidth) {
          < 620 => 1,
          < 960 => 2,
          < 1280 => 3,
          _ => 4,
        };
        const gap = AppSpacing.md;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final book in books)
                SizedBox(
                  width: width,
                  child: CatalogueBookCard(
                    book: book,
                    isForYou: book.id == startBookId,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CatalogueNotice extends StatelessWidget {
  const _CatalogueNotice({required this.source, required this.onRetry});

  final CatalogueSource source;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cached = source == CatalogueSource.cache;
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            Icon(
              cached ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                cached
                    ? 'Catalogue en cache — actualisation automatique '
                          'toutes les 12 h.'
                    : 'Catalogue indisponible — dernière version '
                          'enregistrée.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            IconButton(
              onPressed: onRetry,
              tooltip: 'Actualiser le catalogue',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
    );
  }
}
