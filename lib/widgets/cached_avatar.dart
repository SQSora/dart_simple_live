import 'dart:io';

import 'package:flutter/material.dart';
import 'package:simple_live_app/services/avatar_cache_service.dart';
import 'package:simple_live_app/widgets/net_image.dart';

/// 主播头像：优先读取应用缓存目录，缓存不可用时回退到网络图片。
class CachedAvatar extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;

  const CachedAvatar(
    this.url, {
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    super.key,
  });

  @override
  State<CachedAvatar> createState() => _CachedAvatarState();
}

class _CachedAvatarState extends State<CachedAvatar> {
  late Future<File?> _fileFuture;

  @override
  void initState() {
    super.initState();
    _fileFuture = AvatarCacheService.instance.fileOf(widget.url);
  }

  @override
  void didUpdateWidget(CachedAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _fileFuture = AvatarCacheService.instance.fileOf(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AvatarCacheService.instance.normalizeUrl(widget.url).isEmpty) {
      return _buildPlaceholder(context);
    }
    return FutureBuilder<File?>(
      future: _fileFuture,
      builder: (context, snapshot) {
        final file = snapshot.data;
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final cacheWidth = widget.width == null
            ? null
            : (widget.width! * dpr).round();
        final cacheHeight = widget.height == null
            ? null
            : (widget.height! * dpr).round();
        final Widget child;
        if (snapshot.connectionState == ConnectionState.waiting) {
          child = _buildPlaceholder(context);
        } else if (file != null) {
          child = Image.file(
            file,
            width: widget.width,
            height: widget.height,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            fit: widget.fit,
            gaplessPlayback: true,
            errorBuilder: (context, _, _) => NetImage(
              widget.url,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
            ),
          );
        } else {
          child = NetImage(
            widget.url,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
          );
        }
        if (widget.borderRadius <= 0) {
          return child;
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: child,
        );
      },
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: widget.width,
      height: widget.height,
      color: colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.person,
        size: widget.width == null ? 18 : widget.width! * 0.55,
        color: colorScheme.outline,
      ),
    );
  }
}
