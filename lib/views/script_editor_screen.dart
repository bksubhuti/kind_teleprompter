import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../models/script.dart';
import '../services/storage_service.dart';

class ScriptEditorScreen extends StatefulWidget {
  final Script? script;

  const ScriptEditorScreen({super.key, this.script});

  @override
  State<ScriptEditorScreen> createState() => _ScriptEditorScreenState();
}

class _ScriptEditorScreenState extends State<ScriptEditorScreen> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.script?.title ?? '');
    _contentController = TextEditingController(
      text: widget.script?.content ?? '',
    );
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    // Left empty or can load other settings if needed in the future
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _saveScript() async {
    final title = _titleController.text.trim().isEmpty
        ? 'Untitled Script'
        : _titleController.text.trim();
    final content = _contentController.text.trim();

    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter script content.')),
      );
      return;
    }

    final newScript = Script(
      id: widget.script?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      content: content,
      createdAt: widget.script?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await StorageService.saveScript(newScript);
    if (mounted) {
      Navigator.pop(context, newScript);
    }
  }

  int _getWordCount() {
    final text = _contentController.text.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).length;
  }

  String _getEstReadingTime() {
    final words = _getWordCount();
    final minutes = (words / 130)
        .ceil(); // ~130 words per minute average speaking rate
    if (minutes <= 1) return '~1 min';
    return '~$minutes mins';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E1E),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Cancel',
        ),
        title: Text(widget.script == null ? 'New Script' : 'Edit Script'),
        actions: [
          if (widget.script != null)
            IconButton(
              icon: const Icon(Icons.share, color: Colors.blueAccent),
              onPressed: () {
                Share.share(
                  '${_titleController.text}\n\n${_contentController.text}',
                  subject: _titleController.text,
                );
              },
              tooltip: 'Share Script',
            ),
          IconButton(
            icon: const Icon(Icons.check, color: Colors.amberAccent),
            onPressed: _saveScript,
            tooltip: 'Save Script',
          ),
        ],
      ),
      body: Column(
        children: [
          // Title Input
          Container(
            color: const Color(0xFF1E1E1E),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _titleController,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              decoration: const InputDecoration(
                hintText: 'Script Title',
                hintStyle: TextStyle(color: Colors.white38),
                border: InputBorder.none,
              ),
            ),
          ),

          const Divider(height: 1, color: Colors.white12),

          // Stats Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF181818),
            child: Row(
              children: [
                Text(
                  '${_getWordCount()} words • ${_getEstReadingTime()}',
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ],
            ),
          ),

          // Content Editor
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextField(
                controller: _contentController,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  height: 1.5,
                ),
                decoration: const InputDecoration(
                  hintText:
                      'Type or paste your teleprompter script here...\n\nUse clear paragraphs to make reading smooth.',
                  hintStyle: TextStyle(color: Colors.white38),
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
