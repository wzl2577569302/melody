import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/icon_resolver.dart';
import '../../core/module_registry.dart';
import '../../core/providers.dart';
import '../../theme/cards/glass_surface.dart';
import '../../theme/cards/list_card.dart';
import '../../theme/cards/page_back_button.dart';
import '../../theme/tokens.dart';

/// SearchModule —— 搜索模块（client-spec §1）。
class SearchModule implements ModuleContract {
  @override
  ModuleDefinition definition() => ModuleDefinition(
        id: 'search',
        title: '搜索',
        iconToken: 'search',
        selectedIconToken: 'search_filled',
        pageBuilder: (_) => const SearchPage(),
      );
}

final _queryProvider = StateProvider<String>((ref) => '');

class SearchPage extends ConsumerWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).tokens;
    final query = ref.watch(_queryProvider);
    final asyncSongs = ref.watch(songLibraryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubPageHeader(title: '搜索'),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spaceUnit * 2),
              child: _SearchField(
                value: query,
                onChanged: (v) => ref.read(_queryProvider.notifier).state = v,
              ),
            ),
            SizedBox(height: t.spaceUnit * 1.5),
            Expanded(
              child: asyncSongs.when(
                loading: () => Center(
                  child: CircularProgressIndicator(color: t.primary, strokeWidth: 2),
                ),
                error: (e, _) => _Empty(text: '读取失败：$e'),
                data: (songs) {
                  if (query.trim().isEmpty) {
                    return const _Empty(text: '搜索歌曲、艺人、专辑\n（仅本机曲库）');
                  }
                  final q = query.toLowerCase();
                  final matches = songs.where((s) {
                    return s.title.toLowerCase().contains(q) ||
                        s.artist.toLowerCase().contains(q) ||
                        s.album.toLowerCase().contains(q) ||
                        s.albumArtist.toLowerCase().contains(q);
                  }).toList();
                  if (matches.isEmpty) {
                    return _Empty(text: '未找到 "$query"\n试试问 AI 管家');
                  }
                  return ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      t.spaceUnit * 2,
                      0,
                      t.spaceUnit * 2,
                      t.spaceUnit * 12,
                    ),
                    itemCount: matches.length,
                    itemBuilder: (_, i) {
                      final s = matches[i];
                      return Padding(
                        padding: EdgeInsets.only(bottom: t.spaceUnit),
                        child: ListCard(
                          title: s.title,
                          subtitle: '${s.artist} · ${s.album}',
                          fallbackCoverInitial: s.title,
                          onTap: () {
                            ref.read(audioPlayerServiceProvider).playQueue(
                                  matches,
                                  startIndex: i,
                                  source: 'search',
                                );
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.value, required this.onChanged});
  final String value;
  final void Function(String) onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return GlassSurface(
      radius: t.radiusXl,
      padding: EdgeInsets.symmetric(
        horizontal: t.spaceUnit * 1.5,
        vertical: t.spaceUnit * 0.4,
      ),
      child: TextField(
        controller: TextEditingController(text: value),
        onChanged: onChanged,
        style: TextStyle(color: t.textPrimary, fontSize: 15),
        decoration: InputDecoration(
          border: InputBorder.none,
          icon: Icon(resolveIconToken('search'), color: t.textSecondary, size: 20),
          hintText: '搜索本机曲库…',
          hintStyle: TextStyle(color: t.textSecondary),
          suffixIcon: value.isEmpty
              ? null
              : IconButton(
                  icon: Icon(resolveIconToken('close'), color: t.textSecondary, size: 18),
                  onPressed: () => onChanged(''),
                ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.spaceUnit * 4),
        child: GlassSurface(
          radius: t.radiusLg,
          padding: EdgeInsets.all(t.spaceUnit * 3),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary, fontSize: 13, height: 1.6),
          ),
        ),
      ),
    );
  }
}
