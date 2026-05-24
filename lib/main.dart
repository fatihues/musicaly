// Giris
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'screens/app_shell.dart';
import 'state/musicaly_controller.dart';
import 'theme/app_theme.dart';

// Islem
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootstrapMusicaly();
}

// Islem
Future<void> _bootstrapMusicaly() async {
  await runZonedGuarded(
    () async {
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
        if (kDebugMode) {
          debugPrint(details.exceptionAsString());
        }
      };

      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.musicaly.app.channel.audio',
        androidNotificationChannelName: 'Musicaly',
        androidNotificationOngoing: true,
        androidShowNotificationBadge: true,
        notificationColor: AppColors.accent,
        preloadArtwork: true,
        artDownscaleWidth: 512,
        artDownscaleHeight: 512,
      );

      if (!kIsWeb) {
        await FlutterDownloader.initialize(debug: kDebugMode);
      }

      final controller = MusicalyController();
      await controller.initHive();
      await controller.configureAudioSession();
      controller.startBackgroundServices();

      runApp(MusicalyApp(controller: controller));
    },
    (error, stack) {
      if (kDebugMode) {
        debugPrint('Musicaly zone error: $error\n$stack');
      }
    },
  );
}

// Sinif
class MusicalyApp extends StatelessWidget {
  // Kurucu
  const MusicalyApp({super.key, required this.controller});

  final MusicalyController controller;

  @override
  // Arayuz
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Musicaly',
          debugShowCheckedModeBanner: false,
          theme: buildMusicalyTheme(),
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(controller.textScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: AppShell(controller: controller),
        );
      },
    );
  }
}
