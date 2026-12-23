import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../screens/catalog.dart';
import 'theme.dart';

enum PosterStyle { song, artist, result }

Future<Color?> samplePosterEdge(String? url) async {
  if (url == null || url.isEmpty) return null;
  final stream = catalogImage(url).resolve(ImageConfiguration.empty);
  final frame = Completer<ImageInfo?>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      frame.complete(info);
    },
    onError: (Object error, StackTrace? stack) {
      stream.removeListener(listener);
      frame.complete(null);
    },
  );
  stream.addListener(listener);
  final info = await frame.future;
  if (info == null) return null;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const dest = Rect.fromLTWH(0, 0, 1, 16);
  canvas.drawRect(dest, Paint()..color = panel);
  final image = info.image;
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(
      0,
      0,
      math.min(2, image.width).toDouble(),
      image.height.toDouble(),
    ),
    dest,
    Paint()..filterQuality = FilterQuality.none,
  );
  final picture = recorder.endRecording();
  final strip = picture.toImageSync(1, 16);
  picture.dispose();
  info.dispose();
  try {
    final data = await strip.toByteData();
    if (data == null) return null;
    int mean(int channel) {
      var sum = 0;
      for (var i = 0; i < 16; i++) {
        sum += data.getUint8(i * 4 + channel);
      }
      return (sum / 16).round();
    }

    return Color.fromARGB(255, mean(0), mean(1), mean(2));
  } finally {
    strip.dispose();
  }
}

/// Samples the border that touches the copy, once per displayed image.
class PosterPalette extends StatefulWidget {
  const PosterPalette({super.key, required this.url, required this.builder});
  final String? url;
  final Widget Function(Color edge) builder;

  @override
  State<PosterPalette> createState() => _PosterPaletteState();
}

class _PosterPaletteState extends State<PosterPalette> {
  late var tone = samplePosterEdge(widget.url);

  @override
  void didUpdateWidget(PosterPalette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) tone = samplePosterEdge(widget.url);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Color?>(
    future: tone,
    builder: (_, snapshot) => widget.builder(
      snapshot.connectionState == ConnectionState.done
          ? snapshot.data ?? panel
          : panel,
    ),
  );
}

/// Extends the photograph's edge colours into the empty space on a wide card.
class PosterBackdrop extends StatelessWidget {
  const PosterBackdrop({
    super.key,
    required this.url,
    required this.style,
    required this.edgeColor,
  });

  final String? url;
  final PosterStyle style;
  final Color edgeColor;

  @override
  Widget build(BuildContext context) {
    final song = style == PosterStyle.song;
    final result = style == PosterStyle.result;
    const fade = [
      Colors.transparent,
      Colors.white,
      Colors.white,
      Colors.transparent,
    ];
    final provider = url?.isNotEmpty == true ? catalogImage(url!) : null;
    final photo = provider == null
        ? null
        : Image(
            image: provider,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
    return RepaintBoundary(
      child: ClipRect(
        child: LayoutBuilder(
          builder: (_, box) {
            final w = box.maxWidth, h = box.maxHeight;
            final top = result
                ? 8.0
                : style == PosterStyle.artist
                ? -4.0
                : 0.0;
            final height = result
                ? h - top
                : style == PosterStyle.artist
                ? h * 1.27
                : h;
            final width = math.min(height, w * .56);
            final left = w * .72 - width / 2;
            final tint = song
                ? edgeColor
                : Color.lerp(edgeColor, Colors.black, .64)!;
            Widget edge(Alignment side) => FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                width: 2,
                height: height,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: side,
                    minWidth: width,
                    maxWidth: width,
                    child: Image(
                      image: provider!,
                      fit: BoxFit.fill,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: tint),
                if (photo != null) ...[
                  ClipRect(
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: 6,
                        sigmaY: 6,
                        tileMode: TileMode.clamp,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: left,
                            child: edge(Alignment.centerLeft),
                          ),
                          SizedBox(width: width, child: photo),
                          Expanded(child: edge(Alignment.centerRight)),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: left,
                    top: top,
                    width: width,
                    height: height,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: LinearGradient(
                          colors: fade,
                          stops: result
                              ? const [0, .18, .82, 1]
                              : const [0, .11, .93, 1],
                        ).createShader,
                        child: result
                            ? ShaderMask(
                                blendMode: BlendMode.dstIn,
                                shaderCallback: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: fade,
                                  stops: [0, .055, .83, 1],
                                ).createShader,
                                child: photo,
                              )
                            : photo,
                      ),
                    ),
                  ),
                ],
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        tint,
                        tint,
                        tint.withAlpha(235),
                        tint.withAlpha(65),
                        tint.withAlpha(0),
                      ],
                      stops: result
                          ? const [0, .27, .43, .56, .67]
                          : const [0, .30, .45, .55, .63],
                    ),
                  ),
                ),
                if (result)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          panel.withAlpha(0),
                          panel.withAlpha(99),
                          panel,
                        ],
                        stops: const [.74, .87, 1],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
