import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

/// Экран «Дома TV Pro»: что входит в подписку. Биллинг подключается
/// после одобрения аккаунта RuStore; пока экран информационный.
class ProScreen extends StatelessWidget {
  const ProScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: const Color(0xFF011526),
      body: SafeArea(
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 720),
            margin: const EdgeInsets.all(32),
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFFD54F).withOpacity(0.5)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.workspace_premium,
                      color: Color(0xFFFFD54F), size: 44),
                  const SizedBox(width: 16),
                  Text(loc.proScreen,
                      style: const TextStyle(
                          color: Color(0xFFFFD54F),
                          fontSize: 32,
                          fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 24),
                Text(loc.proIncludes,
                    style: const TextStyle(color: Colors.white, fontSize: 20)),
                const SizedBox(height: 16),
                ...[
                  [Icons.all_inclusive, loc.proFeatureAllChannels],
                  [Icons.calendar_month, loc.proFeatureEpg],
                  [Icons.wallpaper, loc.proFeatureSlideshow],
                  [Icons.block, loc.proFeatureNoAds],
                ].map((f) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Icon(f[0] as IconData,
                            color: const Color(0xFF36A0FA), size: 28),
                        const SizedBox(width: 14),
                        Expanded(
                            child: Text(f[1] as String,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 17))),
                      ]),
                    )),
                const SizedBox(height: 24),
                Text(loc.proComing,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.6), fontSize: 14)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
