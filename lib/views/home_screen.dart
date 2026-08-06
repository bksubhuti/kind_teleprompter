import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:share_plus/share_plus.dart';
import '../models/script.dart';
import '../services/document_parser_service.dart';
import '../services/storage_service.dart';
import 'script_editor_screen.dart';
import 'prompter_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Script> _scripts = [];
  bool _isLoading = true;
  String _searchQuery = '';
  StreamSubscription? _intentSub;

  @override
  void initState() {
    super.initState();
    _loadData();

    if (Platform.isAndroid || Platform.isIOS) {
      // Listen to media sharing coming from outside the app while the app is in the memory.
      _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen(
        (List<SharedMediaFile> value) {
          _handleSharedText(value);
        },
        onError: (err) {
          debugPrint("getIntentDataStream error: $err");
        },
      );

      // Get the media sharing coming from outside the app while the app is closed.
      ReceiveSharingIntent.instance.getInitialMedia().then((
        List<SharedMediaFile> value,
      ) {
        _handleSharedText(value);
      });
    }
  }

  void _handleSharedText(List<SharedMediaFile> value) {
    if (value.isNotEmpty) {
      final sharedMedia = value.first;
      String text = '';
      String title = 'Shared Script';

      if (sharedMedia.type == SharedMediaType.file ||
          sharedMedia.path.endsWith('.docx') ||
          sharedMedia.path.endsWith('.txt') ||
          sharedMedia.path.endsWith('.md')) {
        final file = File(sharedMedia.path);
        text = DocumentParserService.parseFile(file);
        final baseName = p.basenameWithoutExtension(sharedMedia.path);
        if (baseName.isNotEmpty) title = baseName;
      } else {
        text = sharedMedia.path;
      }

      if (text.trim().isNotEmpty) {
        final now = DateTime.now();
        final newScript = Script(
          id: now.millisecondsSinceEpoch.toString(),
          title: title,
          content: text.trim(),
          createdAt: now,
          updatedAt: now,
        );
        ReceiveSharingIntent.instance.reset();
        _openScriptEditor(newScript);
      }
    }
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    final scripts = await StorageService.loadScripts();
    setState(() {
      _scripts = scripts;
      _isLoading = false;
    });
  }

  List<Script> get _filteredScripts {
    if (_searchQuery.trim().isEmpty) return _scripts;
    final query = _searchQuery.toLowerCase();
    return _scripts.where((s) {
      return s.title.toLowerCase().contains(query) ||
          s.content.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _openScriptEditor([Script? script]) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ScriptEditorScreen(script: script),
      ),
    );
    if (result != null) {
      _loadData();
    }
  }

  Future<void> _openPrompter(Script script) async {
    try {
      await Permission.microphone.request();
    } catch (_) {}

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PrompterScreen(script: script)),
    );
  }

  Future<void> _deleteScript(Script script) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text(
          'Delete Script?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Are you sure you want to delete "${script.title}"?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white54),
            ),
            onPressed: () => Navigator.pop(ctx, false),
          ),
          TextButton(
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.redAccent),
            ),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await StorageService.deleteScript(script.id);
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        toolbarHeight: 80,
        leadingWidth: 80,
        backgroundColor: const Color(0xFF1E1E1E),
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16.0, top: 12.0, bottom: 12.0),
          child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
        ),
        title: const Text(
          'Kind Teleprompter',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white70),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
              _loadData();
            },
            tooltip: 'Settings & Gemini Key',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Search Bar
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: TextField(
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search scripts...',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: Colors.white38,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF1E1E1E),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _searchQuery = val;
                      });
                    },
                  ),
                ),

                // Script List
                Expanded(
                  child: _filteredScripts.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(
                                Icons.description_outlined,
                                size: 64,
                                color: Colors.white24,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'No scripts found',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 16,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Tap + to create a new teleprompter script',
                                style: TextStyle(
                                  color: Colors.white38,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _filteredScripts.length,
                          itemBuilder: (context, index) {
                            final script = _filteredScripts[index];
                            final wordCount = script.content.trim().isEmpty
                                ? 0
                                : script.content
                                      .trim()
                                      .split(RegExp(r'\s+'))
                                      .length;

                            return Card(
                              color: const Color(0xFF1E1E1E),
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            script.title,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.share,
                                            size: 18,
                                            color: Colors.blueAccent,
                                          ),
                                          onPressed: () {
                                            Share.share(
                                              '${script.title}\n\n${script.content}',
                                              subject: script.title,
                                            );
                                          },
                                        ),
                                        if (script.id != '1' &&
                                            script.id != '2')
                                          IconButton(
                                            icon: const Icon(
                                              Icons.edit,
                                              size: 18,
                                              color: Colors.white54,
                                            ),
                                            onPressed: () =>
                                                _openScriptEditor(script),
                                          ),
                                        if (script.id != '1' &&
                                            script.id != '2')
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 18,
                                              color: Colors.redAccent,
                                            ),
                                            onPressed: () =>
                                                _deleteScript(script),
                                          ),
                                      ],
                                    ),
                                    Text(
                                      script.content,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        Text(
                                          '$wordCount words',
                                          style: const TextStyle(
                                            color: Colors.amberAccent,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            ElevatedButton.icon(
                                              onPressed: () =>
                                                  _openPrompter(script),
                                              icon: const Icon(
                                                Icons.play_arrow,
                                                size: 14,
                                              ),
                                              label: const Text(
                                                'Start Teleprompter',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    Colors.amberAccent,
                                                foregroundColor: Colors.black,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openScriptEditor(),
        backgroundColor: Colors.amberAccent,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text(
          'New Script',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
