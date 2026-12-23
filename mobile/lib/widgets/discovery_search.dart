import 'dart:async';

import 'package:flutter/material.dart';
import 'theme.dart';

/// Search only after the user commits a Chinese IME composition.
class DiscoverySearch extends StatefulWidget {
  final String hint;
  final ValueChanged<String> onEdit, onSearch;
  const DiscoverySearch({
    super.key,
    required this.hint,
    required this.onEdit,
    required this.onSearch,
  });

  @override
  State<DiscoverySearch> createState() => _DiscoverySearchState();
}

class _DiscoverySearchState extends State<DiscoverySearch>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final input = TextEditingController();
  Timer? debounce;
  (String, bool) lastEdit = ('', true);

  @override
  void initState() {
    super.initState();
    input.addListener(edit);
  }

  void edit() {
    final term = input.text.trim();
    final committed = input.value.composing.isCollapsed;
    if (lastEdit == (term, committed)) return;
    lastEdit = (term, committed);
    debounce?.cancel();
    widget.onEdit(term);
    if (term.isNotEmpty && committed) {
      debounce = Timer(
        const Duration(milliseconds: 320),
        () => widget.onSearch(term),
      );
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TextField(
      controller: input,
      onSubmitted: (text) {
        debounce?.cancel();
        if (text.trim().isNotEmpty) widget.onSearch(text.trim());
      },
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const StudioIcon(StudioMark.search, size: 20),
        prefixIconConstraints: const BoxConstraints.tightFor(width: 48),
        suffixIcon: input.text.trim().isEmpty
            ? null
            : IconButton(
                tooltip: '清空搜索',
                onPressed: input.clear,
                icon: const StudioIcon(StudioMark.close, size: 19),
              ),
      ),
    );
  }
}
