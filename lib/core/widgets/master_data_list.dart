import 'package:flutter/material.dart';
import 'app_ui.dart';

class MasterDataList<T> extends StatefulWidget {
  final String title;
  final String singular;
  final String emptyMessage;
  final IconData icon;
  final List<T> items;
  final bool loading;
  final String Function(T) idOf;
  final String Function(T) nameOf;
  final String? Function(T)? subtitleOf;
  final Color? Function(T)? colorOf;
  final VoidCallback onAdd;
  final ValueChanged<T> onEdit;
  final ValueChanged<T> onDelete;
  final ReorderCallback onReorder;
  final bool useGestureActions;
  const MasterDataList({
    super.key,
    required this.title,
    required this.singular,
    required this.emptyMessage,
    required this.icon,
    required this.items,
    required this.loading,
    required this.idOf,
    required this.nameOf,
    this.subtitleOf,
    this.colorOf,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onReorder,
    this.useGestureActions = false,
  });

  @override
  State<MasterDataList<T>> createState() => _MasterDataListState<T>();
}

class _MasterDataListState<T> extends State<MasterDataList<T>>
    with AutomaticKeepAliveClientMixin<MasterDataList<T>> {
  final _searchController = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final gestureActions = widget.useGestureActions;
    final searchText = _searchController.text;
    final query = (gestureActions ? searchText.trim() : searchText)
        .toLowerCase();
    final visible = widget.items
        .where((x) => widget.nameOf(x).toLowerCase().contains(query))
        .toList();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final addLabel = 'Add ${widget.singular}';
    final singular = widget.singular.toLowerCase();
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listPadding = gestureActions
        ? EdgeInsets.only(bottom: 88 + bottomInset)
        : null;

    Widget row(T item, int index, {required bool reorder}) {
      final dragHandle = reorder
          ? ReorderableDragStartListener(
              index: index,
              child: Container(
                color: gestureActions ? Colors.transparent : null,
                padding: EdgeInsets.all(gestureActions ? 14 : 8),
                child: const Icon(Icons.drag_handle_rounded, size: 20),
              ),
            )
          : null;
      final tile = ListTile(
        dense: !gestureActions,
        leading: widget.colorOf == null
            ? Icon(widget.icon, color: scheme.primary)
            : CircleAvatar(
                radius: 14,
                backgroundColor:
                    widget.colorOf!(item) ?? scheme.primaryContainer,
              ),
        title: Text(
          widget.nameOf(item),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: widget.subtitleOf == null
            ? null
            : Text(widget.subtitleOf!(item) ?? ''),
        onTap: () => widget.onEdit(item),
        onLongPress: gestureActions ? () => widget.onDelete(item) : null,
        trailing: gestureActions
            ? dragHandle
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit ${widget.singular}',
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => widget.onEdit(item),
                  ),
                  IconButton(
                    tooltip: 'Delete ${widget.singular}',
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    onPressed: () => widget.onDelete(item),
                  ),
                  ?dragHandle,
                ],
              ),
      );
      return Card(
        key: ValueKey(widget.idOf(item)),
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 6),
        child: gestureActions
            ? Semantics(
                onTapHint: 'edit $singular',
                onLongPressHint: 'delete $singular',
                child: tile,
              )
            : tile,
      );
    }

    final emptyState = widget.items.isEmpty
        ? AppEmptyState(
            icon: widget.icon,
            title: 'No ${widget.title.toLowerCase()} yet',
            message: widget.emptyMessage,
            actionLabel: gestureActions ? null : addLabel,
            onAction: gestureActions ? null : widget.onAdd,
          )
        : const AppEmptyState(
            icon: Icons.search_off_rounded,
            title: 'No matches',
            message: 'Try another search.',
          );

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Search ${widget.title.toLowerCase()}',
              suffixIcon: searchText.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(_searchController.clear),
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (!gestureActions) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: widget.onAdd,
                icon: const Icon(Icons.add_rounded),
                label: Text(addLabel),
              ),
            ),
            const SizedBox(height: 16),
          ] else if (!widget.loading && visible.isNotEmpty) ...[
            Text(
              'Tap to edit, drag to reorder, or touch and hold to delete.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Expanded(
            child: widget.loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                ? gestureActions
                      ? ListView(
                          primary: false,
                          padding: listPadding,
                          children: [emptyState],
                        )
                      : emptyState
                : query.isNotEmpty
                ? ListView.builder(
                    primary: false,
                    padding: listPadding,
                    keyboardDismissBehavior: gestureActions
                        ? ScrollViewKeyboardDismissBehavior.onDrag
                        : null,
                    itemCount: visible.length,
                    itemBuilder: (_, i) => row(visible[i], i, reorder: false),
                  )
                : ReorderableListView.builder(
                    primary: false,
                    padding: listPadding,
                    keyboardDismissBehavior: gestureActions
                        ? ScrollViewKeyboardDismissBehavior.onDrag
                        : ScrollViewKeyboardDismissBehavior.manual,
                    buildDefaultDragHandles: false,
                    itemCount: visible.length,
                    onReorderItem: widget.onReorder,
                    itemBuilder: (_, i) => row(visible[i], i, reorder: true),
                  ),
          ),
        ],
      ),
    );

    return Stack(
      children: [
        content,
        if (gestureActions)
          PositionedDirectional(
            start: 16,
            end: 16,
            bottom: 16 + bottomInset,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FloatingActionButton.extended(
                heroTag: null,
                onPressed: widget.onAdd,
                icon: const Icon(Icons.add_rounded),
                label: Flexible(
                  child: Text(
                    addLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
