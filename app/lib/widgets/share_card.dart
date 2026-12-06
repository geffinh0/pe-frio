import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/config.dart';
import '../core/pe_frio.dart';
import 'common.dart';

/// Card compartilhável (Stories / WhatsApp). Gerado no próprio app: widget -> imagem -> share_plus.
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.child});
  final Widget child;

  /// Card do Índice Pé-Frio: "Quando você assiste, o Corinthians vence 31% das vezes..."
  factory ShareCard.index({Key? key, required String team, required int? indice, required int? aprovViu, required int? aprovNaoViu, int? indicePresenca, int? indicePalpite, required String username}) {
    final v = indice == null ? null : verdictFor(indice);
    return ShareCard(
      key: key,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('ÍNDICE PÉ-FRIO', style: _s(14, w: FontWeight.w800, spacing: 3)),
        const SizedBox(height: 16),
        Text(indice == null ? '—' : signed(indice), style: _s(96, w: FontWeight.w900)),
        Text(v == null ? 'Amostra pequena' : '${v.emoji} ${v.label}', style: _s(22, w: FontWeight.w700)),
        const SizedBox(height: 24),
        if (aprovViu != null && aprovNaoViu != null)
          Text('Quando eu assisto, o $team vence $aprovViu%.\nQuando não assisto, $aprovNaoViu%.', textAlign: TextAlign.center, style: _s(17)),
        if (indicePresenca != null || indicePalpite != null) ...[
          const SizedBox(height: 16),
          Text('👀 assistindo ${indicePresenca == null ? '—' : signed(indicePresenca)}   🎯 palpitando ${indicePalpite == null ? '—' : signed(indicePalpite)}', style: _s(16, w: FontWeight.w700)),
        ],
        const SizedBox(height: 24),
        Text('@$username', style: _s(16, w: FontWeight.w700)),
      ]),
    );
  }

  factory ShareCard.rating({Key? key, required String match, required double? rating, required String? review, required String username}) => ShareCard(
        key: key,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('EU VI', style: _s(14, w: FontWeight.w800, spacing: 3)),
          const SizedBox(height: 16),
          Text(match, textAlign: TextAlign.center, style: _s(34, w: FontWeight.w900)),
          const SizedBox(height: 16),
          Stars(rating, size: 36),
          if (review != null && review.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('“${review.length > 140 ? '${review.substring(0, 140)}…' : review}”', textAlign: TextAlign.center, style: _s(17, italic: true)),
          ],
          const SizedBox(height: 24),
          Text('@$username', style: _s(16, w: FontWeight.w700)),
        ]),
      );

  static TextStyle _s(double size, {FontWeight w = FontWeight.w500, double spacing = 0, bool italic = false}) =>
      TextStyle(color: Colors.white, fontSize: size, fontWeight: w, letterSpacing: spacing, fontStyle: italic ? FontStyle.italic : null, decoration: TextDecoration.none);

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 9 / 16,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0B3D2E), Color(0xFF1B6B4F), Color(0xFF0B3D2E)]),
          ),
          child: Column(children: [
            Expanded(child: Center(child: child)),
            Text('⚽ ${Config.appName}', style: _s(20, w: FontWeight.w900)),
            Text(Config.shareLink.replaceFirst('https://', ''), style: _s(13)),
          ]),
        ),
      );
}

/// Mostra o card, com botão de compartilhar.
class ShareCardPreview extends StatefulWidget {
  const ShareCardPreview({super.key, required this.card, required this.caption});
  final Widget card;
  final String caption;
  @override
  State<ShareCardPreview> createState() => _ShareCardPreviewState();
}

class _ShareCardPreviewState extends State<ShareCardPreview> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/pe-frio-card.png');
      await file.writeAsBytes(data!.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: '${widget.caption}\n${Config.shareLink}');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: ClipRRect(borderRadius: BorderRadius.circular(16), child: RepaintBoundary(key: _key, child: widget.card)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: _busy ? null : _share, icon: const Icon(Icons.ios_share), label: const Text('Compartilhar')),
      ]);
}
