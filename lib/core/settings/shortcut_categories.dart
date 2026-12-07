import 'package:flutter/foundation.dart';

/// A home shortcut action (G14).
///
/// The names are persisted, so they are stable ids: renaming an enum value
/// would silently drop it from saved settings.
enum HomeShortcut {
  shuffle('Shuffle all', 'A random order of your whole library'),
  favorites('Favourites', 'Shuffle the songs you marked as favourites'),
  mostPlayed('Most played', 'The songs you listen to most'),
  recentlyPlayed('Recently played', 'Straight back into your last tracks'),
  forgotten('Forgotten', 'Shuffled music you have not played in a while'),
  stats('Listening stats', 'Open your statistics');

  const HomeShortcut(this.label, this.description);

  final String label;
  final String description;

  /// Returns null for an unknown or missing name, so old blobs keep loading.
  static HomeShortcut? fromName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

/// One named row of shortcuts on the home feed.
///
/// Shortcuts are drawn in [shortcuts] order; an empty category is hidden from
/// the feed but stays editable in settings.
@immutable
class ShortcutCategory {
  const ShortcutCategory({
    required this.id,
    required this.name,
    required this.shortcuts,
  });

  final String id;
  final String name;
  final List<HomeShortcut> shortcuts;

  ShortcutCategory copyWith({String? name, List<HomeShortcut>? shortcuts}) =>
      ShortcutCategory(
        id: id,
        name: name ?? this.name,
        shortcuts: shortcuts ?? this.shortcuts,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'shortcuts': shortcuts.map((shortcut) => shortcut.name).toList(),
      };

  /// Returns null when the stored entry is unusable, so a bad blob cannot
  /// wipe the whole settings snapshot.
  static ShortcutCategory? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    final shortcuts = <HomeShortcut>[];
    final stored = raw['shortcuts'];
    if (stored is List) {
      for (final entry in stored) {
        final shortcut = HomeShortcut.fromName(entry);
        if (shortcut != null && !shortcuts.contains(shortcut)) {
          shortcuts.add(shortcut);
        }
      }
    }
    return ShortcutCategory(id: id, name: name, shortcuts: shortcuts);
  }
}

/// The first-run feed: one category with the shortcuts every library can play.
const List<ShortcutCategory> defaultShortcutCategories = [
  ShortcutCategory(
    id: 'shortcuts',
    name: 'Shortcuts',
    shortcuts: [
      HomeShortcut.shuffle,
      HomeShortcut.favorites,
      HomeShortcut.mostPlayed,
      HomeShortcut.stats,
    ],
  ),
];

/// Reads the stored categories, dropping broken entries and duplicate ids.
List<ShortcutCategory> shortcutCategoriesFromJson(Object? raw) {
  if (raw is! List) return const [];
  final seen = <String>{};
  final categories = <ShortcutCategory>[];
  for (final entry in raw) {
    final category = ShortcutCategory.fromJson(entry);
    if (category == null || seen.contains(category.id)) continue;
    seen.add(category.id);
    categories.add(category);
  }
  return categories;
}

/// Reads [AppSettings.shortcutCategories], including the flat
/// `homePinnedShortcuts` list written by the first release.
List<ShortcutCategory> readShortcutCategories(Map<String, Object?> json) {
  final stored = shortcutCategoriesFromJson(json['shortcutCategories']);
  if (stored.isNotEmpty) return stored;

  // Nothing configured yet: keep whatever the old flat list pinned, so an
  // upgrade never loses a shortcut someone chose.
  final legacy = <HomeShortcut>[];
  final flat = json['homePinnedShortcuts'];
  if (flat is List) {
    for (final name in flat) {
      final shortcut = HomeShortcut.fromName(name);
      if (shortcut != null && !legacy.contains(shortcut)) {
        legacy.add(shortcut);
      }
    }
  }
  if (legacy.isEmpty) return defaultShortcutCategories;
  return [
    ShortcutCategory(id: 'shortcuts', name: 'Shortcuts', shortcuts: legacy),
  ];
}

/// Moves the item at [index] by [delta], returning the same list when the
/// move is impossible; the caller then simply draws an unchanged list.
List<T> moveItem<T>(List<T> items, int index, int delta) {
  final target = index + delta;
  if (index < 0 || index >= items.length || target < 0 || target >= items.length) {
    return items;
  }
  final copy = List<T>.of(items);
  copy.insert(target, copy.removeAt(index));
  return copy;
}

/// A readable, unique id for a category created from the UI.
String newCategoryId(Iterable<ShortcutCategory> existing, DateTime now) {
  final taken = existing.map((category) => category.id).toSet();
  var stamp = now.microsecondsSinceEpoch;
  while (taken.contains('category-$stamp')) {
    stamp++;
  }
  return 'category-$stamp';
}
