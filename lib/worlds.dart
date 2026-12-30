import 'dart:convert';

/// An aquarium or a terrarium. The name is its identity: devices will carry it as a tag.
typedef World = ({String name, bool land});

/// The worlds, and which devices belong to each. A device may be in more than one, or in all.
class Worlds {
  const Worlds([this.list = const [], this.homes = const {}]);

  factory Worlds.parse(String? saved) {
    if (saved == null) return const Worlds();
    final j = jsonDecode(saved) as Map<String, dynamic>;
    return Worlds(
      [for (final w in j['worlds'] as List) (name: w['name'] as String, land: w['land'] == true)],
      {
        for (final e in (j['homes'] as Map<String, dynamic>).entries) Uri.parse(e.key): {...(e.value as List).cast<String>()},
      },
    );
  }

  /// In place of a name: every world, also those still to come.
  static const all = '*';

  final List<World> list;
  final Map<Uri, Set<String>> homes;

  bool everywhere(Uri device) => homes[device]?.contains(all) ?? false;
  bool has(String world, Uri device) => everywhere(device) || (homes[device]?.contains(world) ?? false);
  bool loose(Uri device) => !list.any((w) => has(w.name, device));
  bool free(String name) => name.isNotEmpty && name != all && !list.any((w) => w.name.toLowerCase() == name.toLowerCase());

  Worlds add(World w) => Worlds([...list, w], homes);
  Worlds change(String old, World w) => Worlds(
    [for (final x in list) x.name == old ? w : x],
    {
      for (final e in homes.entries) e.key: {for (final n in e.value) n == old ? w.name : n},
    },
  );
  Worlds remove(String name) => Worlds(
    [
      for (final w in list)
        if (w.name != name) w,
    ],
    {
      for (final e in homes.entries) e.key: e.value.difference({name}),
    },
  );
  Worlds put(Uri device, Set<String> worlds) => Worlds(list, {...homes, device: worlds});
  Worlds forget(bool Function(Uri device) gone) => Worlds(list, {
    for (final e in homes.entries)
      if (!gone(e.key)) e.key: e.value,
  });

  /// Only these devices in this world. One that was everywhere and leaves stays in all the others.
  Worlds fill(String world, Iterable<Uri> devices, Set<Uri> chosen) {
    var next = this;
    for (final d in devices) {
      if (has(world, d) == chosen.contains(d)) continue;
      final now = everywhere(d) ? {for (final w in list) w.name} : homes[d] ?? const <String>{};
      next = next.put(d, chosen.contains(d) ? {...now, world} : now.difference({world}));
    }
    return next;
  }

  String get text => jsonEncode({
    'worlds': [
      for (final w in list) {'name': w.name, 'land': w.land},
    ],
    'homes': {for (final e in homes.entries) '${e.key}': e.value.toList()},
  });
}
