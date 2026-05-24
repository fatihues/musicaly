import 'package:flutter/material.dart';

import '../services/app_update_service.dart';
import '../theme/app_theme.dart';

Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdateInfo update,
  required AppUpdateService service,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: !update.mandatory,
    builder: (_) => AppUpdateDialog(update: update, service: service),
  );
}

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({
    super.key,
    required this.update,
    required this.service,
  });

  final AppUpdateInfo update;
  final AppUpdateService service;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _busy = false;
  double? _progress;
  String? _error;

  Future<void> _downloadAndInstall() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = null;
      _error = null;
    });

    try {
      final path = await widget.service.downloadUpdate(
        widget.update,
        onProgress: (received, total) {
          if (!mounted || total <= 0) return;
          setState(() => _progress = (received / total).clamp(0.0, 1.0));
        },
      );
      await widget.service.installApk(path);
      if (mounted) Navigator.of(context).maybePop();
    } on AppUpdateException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            'Güncelleme indirilemedi. Bağlantıyı kontrol edip tekrar deneyin.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = widget.update.releaseNotes;
    final progressLabel = _progress == null
        ? 'İndiriliyor...'
        : 'İndiriliyor %${(_progress! * 100).round()}';

    return PopScope(
      canPop: !widget.update.mandatory && !_busy,
      child: AlertDialog(
        icon: const Icon(Icons.system_update_alt_rounded),
        title: Text('Yeni sürüm hazır: ${widget.update.versionName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Musicaly güncellemesi indirilebilir.'),
            if (notes != null && notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                notes,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 18),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 8),
              Text(
                progressLabel,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
            ],
          ],
        ),
        actions: [
          if (!widget.update.mandatory && !_busy)
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Daha sonra'),
            ),
          FilledButton.icon(
            onPressed: _busy ? null : _downloadAndInstall,
            icon: const Icon(Icons.download_rounded),
            label: Text(_busy ? 'Bekleyin' : 'Güncelle'),
          ),
        ],
      ),
    );
  }
}
