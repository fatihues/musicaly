import 'package:flutter/material.dart';

import '../services/app_update_service.dart';
import '../state/musicaly_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_update_dialog.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final MusicalyController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late double _textScaleDraft;
  late double _crossfadeDraft;
  late int _ttlDraft;
  late int _maxDraft;
  final _updateService = AppUpdateService();
  bool _checkingUpdate = false;

  MusicalyController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _textScaleDraft = c.textScale;
    _crossfadeDraft = c.crossfadeMs.toDouble();
    _ttlDraft = c.searchCacheTtlMinutes;
    _maxDraft = c.searchCacheMaxEntriesPublic;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 48),
            children: [
              const _SettingsHeader('Görünüm'),
              const ListTile(dense: true, title: Text('Metin boyutu')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Slider(
                  value: _textScaleDraft,
                  min: 0.85,
                  max: 1.35,
                  divisions: 10,
                  label: _textScaleDraft.toStringAsFixed(2),
                  onChanged: (v) => setState(() => _textScaleDraft = v),
                  onChangeEnd: (v) => c.setTextScale(v),
                ),
              ),
              SwitchListTile(
                title: const Text('Kapaktan vurgu rengi'),
                subtitle: const Text('Kapak rengine göre sade vurgu kullan'),
                value: c.paletteFromThumb,
                onChanged: (v) => c.setPaletteFromThumb(v),
              ),
              const Divider(),
              const _SettingsHeader('Oynatma ve ağ'),
              ListTile(
                title: const Text('Ses kalitesi'),
                subtitle: Text(switch (c.streamQuality) {
                  StreamQualityPreference.high => 'Yüksek',
                  StreamQualityPreference.medium => 'Orta',
                  StreamQualityPreference.low => 'Düşük',
                }),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final next = switch (c.streamQuality) {
                    StreamQualityPreference.high =>
                      StreamQualityPreference.medium,
                    StreamQualityPreference.medium =>
                      StreamQualityPreference.low,
                    StreamQualityPreference.low => StreamQualityPreference.high,
                  };
                  await c.setStreamQuality(next);
                },
              ),
              ListTile(
                title: const Text('Offline indirme kalitesi'),
                subtitle: Text(switch (c.offlineQuality) {
                  OfflineQualityPreference.high =>
                    'Yüksek kalite, daha fazla yer',
                  OfflineQualityPreference.medium => 'Dengeli kalite',
                  OfflineQualityPreference.low =>
                    'Düşük boyut, hızlı indirme',
                }),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final next = switch (c.offlineQuality) {
                    OfflineQualityPreference.high =>
                      OfflineQualityPreference.medium,
                    OfflineQualityPreference.medium =>
                      OfflineQualityPreference.low,
                    OfflineQualityPreference.low =>
                      OfflineQualityPreference.high,
                  };
                  await c.setOfflineQuality(next);
                },
              ),
              const ListTile(dense: true, title: Text('Geçiş yumuşatma (ms)')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Slider(
                  value: _crossfadeDraft,
                  min: 0,
                  max: 2000,
                  divisions: 8,
                  label: '${_crossfadeDraft.round()} ms',
                  onChanged: (v) => setState(() => _crossfadeDraft = v),
                  onChangeEnd: (v) => c.setCrossfadeMs(v.round()),
                ),
              ),
              SwitchListTile(
                title: const Text('Wi-Fi’de favorileri otomatik indir'),
                subtitle: const Text('Sırayla indirir; ağ ve batarya kullanır'),
                value: c.wifiAutoDownload,
                onChanged: (v) => c.setWifiAutoDownload(v),
              ),
              if (c.downloadQueue.isNotEmpty ||
                  c.downloadQueueRunning ||
                  c.downloadQueueMessage != null)
                ListTile(
                  leading: c.downloadQueueRunning
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_for_offline_rounded),
                  title: Text(
                    c.downloadQueueRunning
                        ? 'İndirme kuyruğu çalışıyor'
                        : 'İndirme kuyruğu',
                  ),
                  subtitle: Text(
                    c.downloadQueueMessage ??
                        '${c.downloadQueue.length} şarkı bekliyor',
                  ),
                  trailing: c.downloadQueue.isEmpty
                      ? null
                      : TextButton(
                          onPressed: c.clearDownloadQueue,
                          child: const Text('Temizle'),
                        ),
                ),
              const Divider(),
              const _SettingsHeader('Güncellemeler'),
              ListTile(
                leading: _checkingUpdate
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.system_update_alt_rounded),
                title: const Text('Güncellemeyi kontrol et'),
                subtitle: Text(
                  _updateService.isConfigured
                      ? 'APK sunucusundan yeni sürüm aranır'
                      : 'Build için MUSICALY_UPDATE_MANIFEST_URL gerekli',
                ),
                enabled: !_checkingUpdate,
                onTap: _checkForUpdate,
              ),
              const Divider(),
              const _SettingsHeader('Önbellek (arama)'),
              ListTile(dense: true, title: Text('Süre: $_ttlDraft dk')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Slider(
                  value: _ttlDraft.toDouble(),
                  min: 5,
                  max: 120,
                  divisions: 23,
                  label: '$_ttlDraft dk',
                  onChanged: (v) => setState(() => _ttlDraft = v.round()),
                  onChangeEnd: (v) => c.setSearchCachePolicy(ttlMin: v.round()),
                ),
              ),
              ListTile(dense: true, title: Text('Kayıt sayısı: $_maxDraft')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Slider(
                  value: _maxDraft.toDouble(),
                  min: 8,
                  max: 128,
                  divisions: 15,
                  label: '$_maxDraft',
                  onChanged: (v) => setState(() => _maxDraft = v.round()),
                  onChangeEnd: (v) =>
                      c.setSearchCachePolicy(maxEntries: v.round()),
                ),
              ),
              const Divider(),
              ListTile(
                title: const Text('SAHİPLİK'),
                subtitle: Text(
                  'Musicaly bir fatihuesmedia ürünüdür.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _checkForUpdate() async {
    if (_checkingUpdate) return;
    if (!_updateService.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Güncelleme adresi ayarlı değil.')),
      );
      return;
    }

    setState(() => _checkingUpdate = true);
    try {
      final update = await _updateService.checkForUpdate();
      if (!mounted) return;
      if (update == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Musicaly zaten güncel.')));
        return;
      }

      await showAppUpdateDialog(
        context,
        update: update,
        service: _updateService,
      );
    } on AppUpdateException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Güncelleme kontrol edilemedi.')),
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      title: Text(
        title,
        style: const TextStyle(
          color: AppColors.accent,
          fontWeight: FontWeight.w900,
          letterSpacing: 0,
        ),
      ),
    );
  }
}
