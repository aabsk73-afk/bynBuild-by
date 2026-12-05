import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

// يأتي من متغير GitHub باسم SERVER_URL، ويمكن تغييره من داخل التطبيق
const _buildServer = String.fromEnvironment('SERVER_URL');

void main() => runApp(const FileHubApp());

class FileHubApp extends StatelessWidget {
  const FileHubApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ملفاتي',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF1E88E5),
        ),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? _server;
  List<FileItem> _files = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('server') ?? _buildServer;
    if (!mounted) return;
    if (saved.isEmpty) {
      await _askServer(first: true);
    } else {
      setState(() => _server = _normalize(saved));
      _refresh();
    }
  }

  String _normalize(String v) => v.trim().replaceAll(RegExp(r'/+$'), '');

  Future<void> _askServer({bool first = false}) async {
    final ctrl = TextEditingController(text: _server ?? '');
    final value = await showDialog<String>(
      context: context,
      barrierDismissible: !first,
      builder: (ctx) => AlertDialog(
        title: const Text('رابط السيرفر 🔗'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'https://...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (value == null) return;
    final url = _normalize(value);
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      _toast('الرابط لازم يبدأ بـ https://');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server', url);
    if (!mounted) return;
    setState(() => _server = url);
    _refresh();
  }

  Future<void> _refresh() async {
    final server = _server;
    if (server == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ApiClient(server).listFiles();
      if (!mounted) return;
      setState(() => _files = items);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final server = _server;
    if (server == null) {
      await _askServer(first: true);
      return;
    }
    PlatformFile? picked;
    try {
      picked = (await FilePicker.platform.pickFiles())?.files.single;
    } catch (_) {
      _toast('تعذّر فتح مدير الملفات');
      return;
    }
    final path = picked?.path;
    if (picked == null || path == null) return;

    _showBusy('جارٍ رفع ${picked.name} ...');
    try {
      await ApiClient(server).upload(path, picked.name);
      _closeBusy();
      _toast('تم رفع ${picked.name} ✅');
      _refresh();
    } on ApiException catch (e) {
      _closeBusy();
      _toast(e.message);
    }
  }

  Future<void> _download(FileItem f) async {
    final server = _server;
    if (server == null) return;
    try {
      final ok = await launchUrl(
        ApiClient(server).downloadUri(f.id),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _toast('تعذّر فتح رابط التنزيل');
    } catch (_) {
      _toast('تعذّر فتح رابط التنزيل');
    }
  }

  void _showBusy(String text) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }

  void _closeBusy() {
    if (mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ملفاتي 📂'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _server == null ? null : _refresh,
          ),
          IconButton(
            tooltip: 'رابط السيرفر',
            icon: const Icon(Icons.settings),
            onPressed: () => _askServer(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _upload,
        icon: const Icon(Icons.upload_file),
        label: const Text('رفع ملف'),
      ),
      body: _server == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, size: 64),
                  const SizedBox(height: 12),
                  const Text('أدخل رابط السيرفر للبدء'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => _askServer(first: true),
                    child: const Text('إدخال الرابط'),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: scheme.errorContainer,
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(child: Text(_error!)),
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _loading && _files.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : RefreshIndicator(
                          onRefresh: _refresh,
                          child: _buildList(),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildList() {
    if (_files.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 300),
          Center(child: Text('ما فيه ملفات بعد، كن أول من يرفع 🚀')),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: _files.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final f = _files[i];
        return ListTile(
          leading: Icon(_iconFor(f.name)),
          title: Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text('${formatSize(f.size)} • ${formatDate(f.uploadedAt)}'),
          trailing: IconButton(
            tooltip: 'تنزيل',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => _download(f),
          ),
          onTap: () => _download(f),
        );
      },
    );
  }
}

IconData _iconFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  if (ext == 'apk') return Icons.android;
  if (const ['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)) {
    return Icons.image;
  }
  if (const ['mp4', 'mkv', 'mov', 'avi'].contains(ext)) return Icons.movie;
  if (const ['mp3', 'wav', 'm4a', 'ogg'].contains(ext)) return Icons.music_note;
  if (const ['zip', 'rar', '7z'].contains(ext)) return Icons.folder_zip;
  return Icons.insert_drive_file;
}

String formatSize(int b) {
  if (b < 1024) return '$b بايت';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024) {
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatDate(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}
