import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../widgets/theme.dart';
import 'album_discovery.dart';
import 'artist_discovery.dart';
import 'playlists.dart';

enum _Section {
  playlists('歌单', StudioMark.library),
  artists('歌手', StudioMark.artist),
  albums('专辑', StudioMark.album);

  final String label;
  final StudioMark icon;
  const _Section(this.label, this.icon);
}

class DiscoveryScreen extends StatefulWidget {
  final AppState state;
  const DiscoveryScreen({super.key, required this.state});

  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen> {
  _Section? choice;
  _Section get selected =>
      choice ?? _Section.values.byName(widget.state.content.defaultTab);
  final visited = <_Section>{};

  void select(_Section section) {
    if (choice == section) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      visited.add(selected);
      choice = section;
      visited.add(section);
    });
  }

  void openLibrary() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PageFrame(
          title: '我的歌单',
          child: PlaylistScreen(state: widget.state, personal: true),
        ),
      ),
    );
  }

  Widget railCategory(_Section section) {
    final active = section == selected;
    return Semantics(
      selected: active,
      child: TextButton(
        onPressed: () => select(section),
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          backgroundColor: active ? lilac : Colors.transparent,
          foregroundColor: active ? ink : muted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StudioIcon(section.icon, size: 22, color: active ? ink : muted),
            const SizedBox(width: 7),
            Text(
              section.label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: active ? ink : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1216),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final textSize = MediaQuery.textScalerOf(context).scale(16);
          final rail = bounds.maxWidth >= 1000 && bounds.maxHeight >= 380;
          final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
          final title = Semantics(
            header: true,
            child: Text(
              '发现',
              style: coverTitle.copyWith(fontSize: rail ? 34 : 28),
            ),
          );
          final library = TextButton.icon(
            onPressed: openLibrary,
            icon: const StudioIcon(StudioMark.loved, size: 21, color: pink),
            label: const Text('我的歌单'),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              backgroundColor: panelRaised,
              foregroundColor: paper,
              shape: const StadiumBorder(),
              alignment: rail ? Alignment.centerLeft : Alignment.center,
            ),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: rail ? 208 : 0,
                child: rail
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 12,
                              bottom: 20,
                            ),
                            child: title,
                          ),
                          for (final section in _Section.values)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: railCategory(section),
                            ),
                          const Divider(height: 28),
                          library,
                        ],
                      )
                    : null,
              ),
              SizedBox(
                width: rail ? 1 : 0,
                child: const ColoredBox(color: surfaceEdge),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!rail)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          keyboard ? 4 : 10,
                          20,
                          6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!keyboard) ...[
                              Row(
                                children: [
                                  Expanded(child: title),
                                  library,
                                ],
                              ),
                              const SizedBox(height: 10),
                            ],
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 580),
                              child: StudioSegmented<_Section>(
                                options: {
                                  for (final section in _Section.values)
                                    section: section.label,
                                },
                                selected: selected,
                                onChanged: select,
                                iconFor:
                                    (bounds.maxWidth - 48) / 3 >=
                                        41 + textSize * 2
                                    ? (section) => section.icon
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: IndexedStack(
                        index: selected.index,
                        sizing: StackFit.expand,
                        children: [
                          PlaylistScreen(
                            state: widget.state,
                            revision: widget.state.catalogRevision,
                          ),
                          if (selected == _Section.artists ||
                              visited.contains(_Section.artists))
                            ArtistDiscoveryScreen(
                              revision: widget.state.catalogRevision,
                              state: widget.state,
                              initialRegion: widget.state.content.artistRegion,
                            )
                          else
                            const SizedBox.shrink(),
                          if (selected == _Section.albums ||
                              visited.contains(_Section.albums))
                            AlbumDiscoveryScreen(
                              state: widget.state,
                              revision: widget.state.catalogRevision,
                            )
                          else
                            const SizedBox.shrink(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
