import 'dart:async';
import 'package:flutter/material.dart';
import '../data/backend.dart';
import '../data/models.dart';
import '../screens/catalog.dart' show Artwork;
import 'theme.dart';

const boardKinds = {
  'global': '综合',
  'artist': '歌手',
  'album': '专辑',
  'playlist': '歌单',
};
const boardPeriods = {'day': '今日', 'week': '本周', 'all': '全部时间'};

class BoardPicker extends StatefulWidget {
  final BackendClient backend;
  final String kind;
  final String? selectedKey;
  final int classicVersion;
  const BoardPicker({
    super.key,
    required this.backend,
    required this.kind,
    required this.classicVersion,
    this.selectedKey,
  });
  @override
  State<BoardPicker> createState() => _BoardPickerState();
}

class _BoardPickerState extends State<BoardPicker> {
  late String kind = widget.kind;
  String term = '';
  Timer? debounce;
  late Future<List<CatalogEntry>> result = load();
  Future<List<CatalogEntry>> load() async {
    final query = Uri(
      queryParameters: {
        'term': term,
        'kind': kind,
        'classicVersion': '${widget.classicVersion}',
      },
    ).query;
    final json = await widget.backend.request(
      'GET',
      '/leaderboard/entries?$query',
    );
    return (json['entries'] as List)
        .map((row) => CatalogEntry.fromJson(row as Json))
        .toList();
  }

  void search(String input) {
    debounce?.cancel();
    setState(() {
      term = input.trim();
      debounce = Timer(const Duration(milliseconds: 180), () {
        setState(() {
          debounce = null;
          result = load();
        });
      });
    });
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      18,
      0,
      18,
      MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('选择专场', style: sectionTitle)),
            IconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.pop(context),
              icon: const StudioIcon(StudioMark.close, size: 16),
            ),
          ],
        ),
        TextField(
          maxLength: 80,
          decoration: const InputDecoration(
            hintText: '搜索歌手、专辑或歌单',
            counterText: '',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: search,
        ),
        const SizedBox(height: 10),
        StudioSegmented<String>(
          options: {...boardKinds, 'global': '全部'},
          selected: kind,
          onChanged: (value) {
            debounce?.cancel();
            setState(() {
              kind = value;
              debounce = null;
              result = load();
            });
          },
        ),
        const SizedBox(height: 8),
        Flexible(
          child: SizedBox(
            height: 300,
            child: FutureBuilder<List<CatalogEntry>>(
              future: result,
              builder: (_, snap) {
                if (debounce != null ||
                    snap.connectionState != ConnectionState.done) {
                  return const Center(child: RiffWait(label: '正在查找专场'));
                }
                if (snap.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: () => setState(() => result = load()),
                      child: const Text('查找专场失败，点此重试'),
                    ),
                  );
                }
                final entries = snap.requireData;
                if (entries.isEmpty) {
                  return const Center(child: Text('没有匹配的专场，试试其他名称。'));
                }
                return ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (_, i) {
                    final e = entries[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          e.kind == 'artist' ? 24 : 8,
                        ),
                        child: Artwork(url: e.artwork, size: 40),
                      ),
                      title: Text(
                        e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          boardKinds[e.kind],
                          if (e.kind == 'album') e.subtitle,
                          e.storefront,
                        ].join(' · '),
                      ),
                      trailing: StudioIcon(
                        widget.selectedKey == e.key
                            ? StudioMark.ready
                            : StudioMark.next,
                        size: 15,
                      ),
                      onTap: () => Navigator.pop(context, e),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}
