import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';

class NetImage extends StatelessWidget {
  final String picUrl;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final double borderRadius;

  const NetImage(
    this.picUrl, {
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (picUrl.isEmpty) {
      return _buildPlaceholder(context, Icons.live_tv);
    }

    var pic = picUrl;
    if (pic.startsWith("//")) {
      pic = "https:$pic";
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = width == null ? null : (width! * dpr).round();
    final cacheHeight = height == null ? null : (height! * dpr).round();

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: ExtendedImage.network(
        pic,
        fit: fit,
        height: height,
        width: width,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(borderRadius),
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        loadStateChanged: (state) {
          if (state.extendedImageLoadState == LoadState.loading) {
            return _buildLoading(context);
          }
          if (state.extendedImageLoadState == LoadState.failed) {
            return _buildPlaceholder(context, Icons.broken_image);
          }
          return null;
        },
      ),
    );
  }

  Widget _buildLoading(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: colorScheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context, IconData icon) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: colorScheme.surfaceContainerHighest,
      child: Icon(icon, color: colorScheme.outline),
    );
  }
}
