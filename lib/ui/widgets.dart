import 'dart:io';

import 'package:flutter/material.dart';

import '../core/image_cache.dart';
import '../core/library.dart';
import '../core/models.dart';
import '../core/tmdb.dart';
import 'details_page.dart';
import 'player_page.dart';
import 'theme.dart';

/// A TMDB image loaded through the disk cache. Shows [placeholder] while loading or if missing.
class TmdbImage extends StatefulWidget {
  final String? path;
  final String size;
  final BoxFit fit;
  final Widget? placeholder;
  final Alignment alignment;

  const TmdbImage(this.path,
      {super.key, this.size = Tmdb.posterSize, this.fit = BoxFit.cover, this.placeholder, this.alignment = Alignment.center});

  @override
  State<TmdbImage> createState() => _TmdbImageState();
}

class _TmdbImageState extends State<TmdbImage> {
  File? _file;

  String? get _url => widget.path == null ? null : Tmdb.image(widget.path!, widget.size);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TmdbImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.size != widget.size) _load();
  }

  void _load() {
    final url = _url;
    if (url == null) {
      _file = null;
      return;
    }
    _file = DiskImageCache.cachedSync(url);
    if (_file == null) {
      DiskImageCache.get(url).then((f) {
        if (mounted && url == _url) setState(() => _file = f);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = widget.placeholder ?? const ColoredBox(color: YF.surface);
    if (_file == null) return fallback;
    return LayoutBuilder(builder: (context, c) {
      // Decode at display size, not full resolution, to keep memory low.
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final w = c.maxWidth.isFinite ? (c.maxWidth * dpr).round() : null;
      return Image.file(
        _file!,
        fit: widget.fit,
        alignment: widget.alignment,
        cacheWidth: w,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, sync) => sync
            ? child
            : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 250), child: child),
        errorBuilder: (_, _, _) => fallback,
      );
    });
  }
}

/// Title on a gradient, used when there's no poster.
class TitlePlaceholder extends StatelessWidget {
  final String title;
  final IconData icon;
  const TitlePlaceholder(this.title, {super.key, this.icon = Icons.movie_outlined});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B2B36), Color(0xFF16161C)],
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: YF.textDim, size: 32),
        const SizedBox(height: 10),
        Text(title,
            textAlign: TextAlign.center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      ]),
    );
  }
}

class ThinProgress extends StatelessWidget {
  final double value;
  const ThinProgress(this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 4,
      color: const Color(0x66FFFFFF),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(widthFactor: value.clamp(0.0, 1.0), child: Container(color: YF.accent)),
    );
  }
}

/// Grows slightly and gets an outline on hover.
class HoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double radius;
  const HoverCard({super.key, required this.child, required this.onTap, this.radius = 6});

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hover ? 1.06 : 1,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: _hover ? const [BoxShadow(color: Color(0xAA000000), blurRadius: 18, offset: Offset(0, 8))] : const [],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(color: _hover ? const Color(0xCCFFFFFF) : Colors.transparent, width: 2),
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: widget.child),
          ),
        ),
      ),
    );
  }
}

void openDetails(BuildContext context, LibraryItem item) {
  Navigator.of(context).push(PageRouteBuilder(
    pageBuilder: (_, _, _) => DetailsPage(item: item),
    transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    transitionDuration: const Duration(milliseconds: 220),
  ));
}

Future<void> openPlayer(BuildContext context, PlayTarget target, {bool fromStart = false}) async {
  final music = LibraryScope.read(context).music;
  if (music.player != null) {
    await music.pauseForVideo();
    if (!context.mounted) return;
  }
  LibraryScope.read(context).removeQueued(target.path);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerPage(target: target, fromStart: fromStart)));
}

class PosterCard extends StatelessWidget {
  final LibraryItem item;
  final double width;
  const PosterCard(this.item, {super.key, this.width = 170});

  @override
  Widget build(BuildContext context) {
    final lib = LibraryScope.of(context);
    final target = item.isShow ? null : lib.playTarget(item);
    return SizedBox(
      width: width,
      child: HoverCard(
        onTap: () => openDetails(context, item),
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: Stack(fit: StackFit.expand, children: [
            TmdbImage(item.meta?.posterPath,
                placeholder: TitlePlaceholder(item.title, icon: item.isShow ? Icons.tv : Icons.movie_outlined)),
            if (target?.progress != null && !target!.progress!.finished)
              Positioned(left: 0, right: 0, bottom: 0, child: ThinProgress(target.progress!.fraction)),
          ]),
        ),
      ),
    );
  }
}

/// Wide backdrop card for the "Continue watching" row. Plays straight away.
class ContinueCard extends StatelessWidget {
  final PlayTarget target;
  const ContinueCard(this.target, {super.key});

  @override
  Widget build(BuildContext context) {
    final item = target.item;
    final ep = target.episode;
    final epName = ep == null ? null : item.meta?.episodes[ep.key]?.name;
    return SizedBox(
      width: 300,
      child: HoverCard(
        onTap: () => openPlayer(context, target),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(fit: StackFit.expand, children: [
            TmdbImage(
              (ep != null ? item.meta?.episodes[ep.key]?.stillPath : null) ?? item.meta?.backdropPath ?? item.meta?.posterPath,
              size: 'w780',
              placeholder: TitlePlaceholder(item.title),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xDD000000)],
                  stops: [0.45, 1],
                ),
              ),
            ),
            const Center(child: Icon(Icons.play_circle_outline, size: 48, color: Color(0xDDFFFFFF))),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (ep != null)
                  Text('${ep.code}${epName != null && epName.isNotEmpty ? ' · $epName' : ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: YF.textDim, fontSize: 12)),
              ]),
            ),
            Positioned(left: 0, right: 0, bottom: 0, child: ThinProgress(target.progress?.fraction ?? 0)),
          ]),
        ),
      ),
    );
  }
}

/// A titled, horizontally scrolling row.
class MediaRow extends StatefulWidget {
  final String title;
  final List<Widget> children;
  final double height;
  const MediaRow({super.key, required this.title, required this.children, this.height = 270});

  @override
  State<MediaRow> createState() => _MediaRowState();
}

class _MediaRowState extends State<MediaRow> {
  final _scroll = ScrollController();
  bool _hover = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int dir) {
    final target = (_scroll.offset + dir * (context.size!.width * 0.8)).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(YF.gutter, 24, YF.gutter, 4),
          child: Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
        SizedBox(
          height: widget.height,
          child: Stack(children: [
            ListView.separated(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              // Extra vertical padding leaves room for the hover zoom.
              padding: const EdgeInsets.symmetric(horizontal: YF.gutter, vertical: 14),
              itemCount: widget.children.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => widget.children[i],
            ),
            if (_hover) ...[
              _Arrow(left: true, onTap: () => _page(-1)),
              _Arrow(left: false, onTap: () => _page(1)),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Arrow extends StatelessWidget {
  final bool left;
  final VoidCallback onTap;
  const _Arrow({required this.left, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? 0 : null,
      right: left ? null : 0,
      top: 14,
      bottom: 14,
      width: YF.gutter - 4,
      child: Material(
        color: const Color(0x88000000),
        child: InkWell(onTap: onTap, child: Icon(left ? Icons.chevron_left : Icons.chevron_right, size: 36)),
      ),
    );
  }
}
