String buildShortsShareText({
  required String username,
  required String title,
  required String? description,
  required bool isZh,
}) {
  final lines = <String>[];
  if (username.trim().isNotEmpty) lines.add('@${username.trim()}');
  if (title.trim().isNotEmpty) lines.add(title.trim());
  final body = description?.trim();
  if (body != null && body.isNotEmpty && body != title.trim()) {
    lines.add(body);
  }
  if (lines.isEmpty) {
    return isZh ? '看看 LikeDo 上的精彩短视频' : 'Check out this video on LikeDo';
  }
  return lines.join('\n\n');
}
