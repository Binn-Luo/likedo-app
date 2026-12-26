import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../data/feed_post.dart';

/// Renders the media surface for a Home feed post without owning post actions.
class HomeFeedMediaPreview extends StatelessWidget {
  const HomeFeedMediaPreview({super.key, required this.post});

  final FeedPost post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isVideo = post.contentType == 'video' ||
        post.contentType == 'short_video';
    final isLive = post.contentType == 'live';
    final isImageText = post.contentType == 'image_text';
    final isTextOnly = post.contentType == 'text';
    final isAudio = post.contentType == 'audio';
    if (isAudio) return const SizedBox.shrink();

    final previewUrl = isVideo ? post.thumbnailUrl : post.mediaUrl;
    final hasMedia = previewUrl != null && previewUrl.isNotEmpty;
    if (!hasMedia && !isVideo && !isLive) return const SizedBox.shrink();

    final ratio = (isTextOnly || isImageText) ? 4 / 3 : 16 / 9;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: ratio,
          child: isImageText && post.mediaUrls.length > 1
              ? _ImageTextMediaCarousel(urls: post.mediaUrls)
              : !hasMedia
                  ? ColoredBox(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Center(
                        child: isLive
                            ? const _LiveBadge()
                            : const Icon(Icons.play_circle_outline, size: 44),
                      ),
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: Image.network(
                            previewUrl,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return const ColoredBox(
                                color: Color(0x11000000),
                                child: Center(child: CircularProgressIndicator()),
                              );
                            },
                            errorBuilder: (_, __, ___) => const ColoredBox(
                              color: Color(0x11000000),
                              child: Center(
                                child: Icon(Icons.broken_image_outlined, size: 38),
                              ),
                            ),
                          ),
                        ),
                        if (isVideo)
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color(0x66000000),
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 38,
                              ),
                            ),
                          ),
                        if (isLive)
                          const Positioned(left: 10, top: 10, child: _LiveBadge()),
                      ],
                    ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.red.shade700,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          isZh ? '直播' : 'LIVE',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ImageTextMediaCarousel extends StatefulWidget {
  const _ImageTextMediaCarousel({required this.urls});

  final List<String> urls;

  @override
  State<_ImageTextMediaCarousel> createState() =>
      _ImageTextMediaCarouselState();
}

class _ImageTextMediaCarouselState extends State<_ImageTextMediaCarousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.urls.length,
          onPageChanged: (index) => setState(() => _index = index),
          itemBuilder: (context, index) => Image.network(
            widget.urls[index],
            fit: BoxFit.cover,
            width: double.infinity,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const ColoredBox(
                color: Color(0x11000000),
                child: Center(child: CircularProgressIndicator()),
              );
            },
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Color(0x11000000),
              child: Center(child: Icon(Icons.broken_image_outlined, size: 38)),
            ),
          ),
        ),
        Positioned(
          right: 10,
          top: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x99000000),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Text(
                '${_index + 1}/${widget.urls.length}',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 9,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.urls.length,
              (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: index == _index ? 14 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(index == _index ? 0.95 : 0.55),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
}
