import 'package:fluent_ui/fluent_ui.dart';

/// Inline display only. The foreground service owns playback and audio.
class KeepAliveVideo extends StatelessWidget {
  const KeepAliveVideo({super.key, required this.showSurface});

  final bool showSurface;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: const Color(0xFF151518),
        child: showSurface
            ? const AndroidView(
                key: ValueKey('keepalive-video-surface'),
                viewType: 'flora.phone/video',
              )
            : Image.asset(
                'assets/baire-cover.jpg',
                fit: BoxFit.cover,
                semanticLabel: '白热封面',
              ),
      ),
    );
  }
}
