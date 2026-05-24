import 'package:flutter/material.dart';

import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.controller,
    required this.searchController,
    required this.onSearchSubmit,
  });

  final MusicalyController controller;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchSubmit;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _suggestions = [
    'öne çıkan şarkılar',
    'türkçe pop',
    'bugün trend müzik',
    'sakin akustik',
    'enerjik pop',
  ];

  @override
  void initState() {
    super.initState();
    widget.searchController.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    widget.searchController.removeListener(_onQueryChanged);
    super.dispose();
  }

  void _onQueryChanged() {
    if (mounted) setState(() {});
  }

  void _submit(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return;
    widget.searchController.text = query;
    widget.searchController.selection = TextSelection.collapsed(
      offset: query.length,
    );
    widget.onSearchSubmit(query);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final history = widget.controller.searchHistory();
    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(18, top + 16, 18, 110),
      children: [
        const Text(
          'Arama',
          style: TextStyle(
            fontSize: 28,
            height: 1,
            fontWeight: FontWeight.w900,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: widget.searchController,
          autofocus: false,
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: 'Şarkı veya sanatçı ara...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.searchController.text.trim().isNotEmpty)
                  IconButton(
                    tooltip: 'Temizle',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: widget.searchController.clear,
                  ),
                IconButton(
                  tooltip: 'Ara',
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: () => _submit(widget.searchController.text),
                ),
                const SizedBox(width: 6),
              ],
            ),
          ),
          onSubmitted: _submit,
        ),
        const SizedBox(height: 22),
        const _SearchSectionLabel('Hızlı öneriler'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in _suggestions)
              ActionChip(label: Text(q), onPressed: () => _submit(q)),
          ],
        ),
        if (history.isNotEmpty) ...[
          const SizedBox(height: 22),
          const _SearchSectionLabel('Son arananlar'),
          const SizedBox(height: 6),
          for (final q in history.take(8))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history_rounded),
              title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _submit(q),
            ),
        ],
      ],
    );
  }
}

class _SearchSectionLabel extends StatelessWidget {
  const _SearchSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}
