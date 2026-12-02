import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_platform.dart';
import '../../core/widgets/info_snack_bar.dart';
import '../../data/db/app_database.dart';
import '../../data/storage/cover_cache.dart';
import '../../l10n/app_localizations.dart';

/// Hosts and guests of an episode (`podcast:person`, user wish 2026-12-02,
/// research "I11", docs/ui-ux.md): a row of round photos with name and role,
/// scrolling sideways when there are many. Tapping a person with a web page
/// opens it in the browser.
class PeopleRow extends StatelessWidget {
  const PeopleRow(this.people, {super.key});

  final List<Person> people;

  /// Diameter of a photo (logical pixels).
  static const photoSize = 48.0;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final p in people) _PersonChip(p)],
    ),
  );
}

/// Label of a role; null for roles without a translation (the feed's English
/// word would stand out in the other languages).
String? personRoleLabel(AppLocalizations l10n, String role) => switch (role) {
  'host' => l10n.personRoleHost,
  'co-host' || 'cohost' => l10n.personRoleCohost,
  'guest' => l10n.personRoleGuest,
  _ => null,
};

/// Up to two initials for a person without a photo: "Tim Pritlove" → "TP".
String personInitials(String name) => name
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .take(2)
    .map((w) => w.characters.first.toUpperCase())
    .join();

class _PersonChip extends ConsumerWidget {
  const _PersonChip(this.person);

  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final role = personRoleLabel(l10n, person.role);
    final url = person.url;
    return Tooltip(
      message: role == null ? person.name : '${person.name} · $role',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: url == null
            ? null
            : () async {
                final messenger = ScaffoldMessenger.of(context);
                if (!await ref.read(appPlatformProvider).openUrl(url)) {
                  showInfoSnackBar(messenger, l10n.infoLinkFailed);
                }
              },
        child: SizedBox(
          width: 80,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              children: [
                _Photo(person),
                const SizedBox(height: 4),
                Text(
                  person.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
                if (role != null)
                  Text(
                    role,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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

/// Round photo from the bounded cover cache (docs/eviction.md), decoded at
/// display size; initials while loading, without a photo or on errors.
class _Photo extends StatelessWidget {
  const _Photo(this.person);

  final Person person;

  @override
  Widget build(BuildContext context) {
    final url = person.imageUrl;
    final initials = _Initials(person.name);
    return ClipOval(
      child: SizedBox.square(
        dimension: PeopleRow.photoSize,
        child: url == null
            ? initials
            : CachedNetworkImage(
                imageUrl: url,
                cacheManager: CoverCacheManager.instance,
                memCacheWidth:
                    (PeopleRow.photoSize *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (context, url) => initials,
                errorWidget: (context, url, error) => initials,
              ),
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.secondaryContainer,
      child: Center(
        child: Text(
          personInitials(name),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: colors.onSecondaryContainer),
        ),
      ),
    );
  }
}
