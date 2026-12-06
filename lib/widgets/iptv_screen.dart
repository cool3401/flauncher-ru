import 'package:flauncher/providers/iptv_service.dart';
import 'package:flauncher/widgets/iptv_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transparent_image/transparent_image.dart';

/// Full-screen channel browser: category chips on top, channel grid below.
/// Opened from the "ТВ Каналы" card on the home screen.
class IptvScreen extends StatefulWidget {
  const IptvScreen({super.key});

  @override
  State<IptvScreen> createState() => _IptvScreenState();
}

class _IptvScreenState extends State<IptvScreen> {
  /// null = «Федеральные» (дефолт), иначе — имя группы.
  static const _federalTab = '__federal__';
  String? _selectedGroup = _federalTab;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // ignore: use_build_context_synchronously
      context.readIptv().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = context.readIptv();
    final loc = AppLocalizations.of(context)!;
    final channels = service.channels;
    final groups = service.groups;
    final federal = service.federalChannels;

    var visible = channels.where((c) => c.playable).toList();
    if (_selectedGroup == _federalTab) {
      visible = federal;
    } else if (_selectedGroup != null) {
      visible = visible.where((c) => c.group == _selectedGroup).toList();
    }
    if (_query.isNotEmpty) {
      visible = visible
          .where((c) => c.name.toLowerCase().contains(_query.toLowerCase()))
          .toList();
    }

    return Scaffold(
      backgroundColor: const Color(0xFF011526),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    loc.tvChannels,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => service.load(forceReload: true),
                    icon: const Icon(Icons.refresh, color: Colors.white70),
                    tooltip: loc.refreshList,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: loc.searchChannel,
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon:
                            const Icon(Icons.search, color: Colors.white38),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                ],
              ),
            ),
            if (service.loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(color: Colors.white),
              )
            else if (service.error != null && channels.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  service.error!,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              )
            else
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  children: [
                    _groupChip(_federalTab, 'Федеральные (${federal.length})'),
                    _groupChip(null, '${loc.allChannels} (${channels.length})'),
                    for (final g in groups) _groupChip(g, g),
                  ],
                ),
              ),
            Expanded(
              child: visible.isEmpty
                  ? const Center(
                      child: Text('Каналы не найдены',
                          style: TextStyle(color: Colors.white54)))
                  : GridView.builder(
                      padding: const EdgeInsets.all(24),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 260,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.6,
                      ),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final channel = visible[index];
                        return _ChannelCard(
                          channel: channel,
                          onTap: () => _openPlayer(visible, index),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupChip(String? group, String label) {
    final selected = _selectedGroup == group;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _selectedGroup = group),
        selectedColor: const Color(0xFF36A0FA),
        backgroundColor: Colors.white.withOpacity(0.08),
        labelStyle: TextStyle(color: selected ? Colors.black : Colors.white70),
      ),
    );
  }

  void _openPlayer(List<IptvChannel> channels, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IptvPlayerScreen(channels: channels, initialIndex: index),
      ),
    );
  }
}

class _ChannelCard extends StatelessWidget {
  final IptvChannel channel;
  final VoidCallback onTap;

  const _ChannelCard({required this.channel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: channel.logo != null
                  ? Center(
                      child: FadeInImage.memoryNetwork(
                        placeholder: kTransparentImage,
                        image: channel.logo!,
                        fit: BoxFit.contain,
                        imageErrorBuilder: (_, __, ___) =>
                            const Icon(Icons.tv, color: Colors.white38, size: 40),
                      ),
                    )
                  : const Icon(Icons.tv, color: Colors.white38, size: 40),
            ),
            const SizedBox(height: 8),
            Text(
              channel.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

extension _IptvContext on BuildContext {
  IptvService readIptv() => IptvService.instance;
}
