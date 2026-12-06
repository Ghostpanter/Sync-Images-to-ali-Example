import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/network_errors.dart';
import '../widgets/layout.dart';

class TagsScreen extends StatefulWidget {
  const TagsScreen({super.key});

  @override
  State<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends State<TagsScreen> {
  final _image = TextEditingController(text: 'nginx');
  List<String> _tags = const [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  Future<void> _query() async {
    setState(() {
      _loading = true;
      _error = null;
      _tags = const [];
    });
    try {
      final tags = await context.read<AppState>().queryTags(_image.text.trim());
      setState(() => _tags = tags);
    } catch (e) {
      setState(() => _error = userFacingError(e));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('查询 Docker Tag')),
      body: Column(
        children: [
          Padding(
            padding: AppLayout.of(context).pageInsets,
            child: AppLayout.of(context).width < 360
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _image,
                        decoration: const InputDecoration(
                          labelText: '镜像',
                          hintText: 'nginx / library/nginx / ghcr.io/org/name',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _query(),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _loading ? null : _query,
                        child: const Text('查询'),
                      ),
                    ],
                  )
                : Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _image,
                    decoration: const InputDecoration(
                      labelText: '镜像',
                      hintText: 'nginx / library/nginx / ghcr.io/org/name',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _query(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _loading ? null : _query,
                  child: const Text('查询'),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          if (_loading) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('共 ${_tags.length} 个 tag'),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _tags.length,
              itemBuilder: (_, i) => ListTile(
                dense: true,
                title: SelectableText(_tags[i]),
                trailing: IconButton(
                  tooltip: '填入完整引用',
                  icon: const Icon(Icons.copy_all_outlined),
                  onPressed: () {
                    final base = _image.text.trim().split(':').first;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$base:${_tags[i]}')),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
