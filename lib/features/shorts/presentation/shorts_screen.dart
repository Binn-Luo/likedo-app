import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';

class ShortsScreen extends StatelessWidget {
  const ShortsScreen({super.key});
  @override Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: PageView.builder(scrollDirection: Axis.vertical, itemCount: 3, itemBuilder: (_, i) => Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Colors.black),
      Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.play_circle_outline, color: Colors.white70, size: 64),
        Text(AppStrings.of(context).isZh ? '短视频播放区域' : 'Short video player area', style: const TextStyle(color: Colors.white))])),
      Positioned(right: 14, bottom: 100, child: Column(children: const [Icon(Icons.favorite_border, color: Colors.white, size: 30), SizedBox(height: 22), Icon(Icons.comment_outlined, color: Colors.white, size: 28), SizedBox(height: 22), Icon(Icons.bookmark_border, color: Colors.white, size: 28)])),
    ])),
  );
}
