import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/models.dart';
import 'common.dart';
import 'log_card.dart';

/// Incrementado quando o usuário registra/apaga um jogo, para o feed e o perfil recarregarem.
final feedVersionProvider = StateProvider<int>((ref) => 0);

/// Lista infinita de registros paginada por cursor (`next_cursor`) ou offset (`next_offset`).
class PagedLogs extends ConsumerStatefulWidget {
  const PagedLogs({super.key, required this.path, this.query = const {}, this.header, this.emptyText = 'Nada por aqui ainda.', this.onLoaded});
  final String path;
  final Map<String, dynamic> query;
  final Widget? header;
  final String emptyText;
  final void Function(Json firstPage)? onLoaded;
  @override
  ConsumerState<PagedLogs> createState() => _PagedLogsState();
}

class _PagedLogsState extends ConsumerState<PagedLogs> {
  final _items = <LogItem>[];
  final _scroll = ScrollController();
  String? _cursor;
  int? _offset;
  bool _loading = false, _done = false, _first = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _load();
    });
    _load(reset: true);
  }

  @override
  void didUpdateWidget(PagedLogs old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.query.toString() != widget.query.toString()) _load(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading || (_done && !reset)) return;
    _loading = true;
    if (reset) {
      _cursor = null;
      _offset = null;
      _done = false;
    }
    try {
      final q = {...widget.query, if (_cursor != null) 'cursor': _cursor, if (_offset != null) 'offset': _offset};
      final res = Map<String, dynamic>.from(await ref.read(apiProvider).get(widget.path, query: q) as Map);
      final page = (res['items'] as List).map((e) => LogItem.from(Map<String, dynamic>.from(e as Map))).toList();
      if (!mounted) return;
      if (_first) widget.onLoaded?.call(res);
      _first = false;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(page);
        _cursor = res['next_cursor'] as String?;
        _offset = res['next_offset'] as int?;
        _done = _cursor == null && _offset == null;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(feedVersionProvider, (_, __) => _load(reset: true));
    final hasHeader = widget.header != null;
    if (_items.isEmpty && _loading) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty && _error != null) {
      return AsyncView<void>(AsyncError(_error!, StackTrace.empty), builder: (_) => const SizedBox(), onRetry: () => _load(reset: true));
    }
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + (hasHeader ? 1 : 0) + (_items.isEmpty ? 1 : 0) + (_loading || _error != null ? 1 : 0),
        itemBuilder: (_, i) {
          if (hasHeader) {
            if (i == 0) return widget.header!;
            i--;
          }
          if (_items.isEmpty && i == 0) return Padding(padding: const EdgeInsets.only(top: 48), child: EmptyState(widget.emptyText));
          if (i >= _items.length) {
            return _error != null
                ? TextButton(onPressed: () => _load(), child: const Text('Falhou. Tentar de novo'))
                : const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          }
          return LogCard(_items[i], onDeleted: () => setState(() => _items.removeAt(i)));
        },
      ),
    );
  }
}
