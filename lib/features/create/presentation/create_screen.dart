import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';

class CreateScreen extends StatelessWidget {
  const CreateScreen({super.key});
  @override Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final options = s.isZh ? ['短视频','长视频','图文','文字动态','作品集','开启直播','草稿箱'] : ['Short video','Long video','Image & text','Text post','Collection','Go live','Drafts'];
    final icons = [Icons.video_library_outlined,Icons.movie_outlined,Icons.photo_library_outlined,Icons.edit_note,Icons.collections_outlined,Icons.wifi_tethering,Icons.drafts_outlined];
    return Scaffold(appBar: AppBar(title: Text(s.create)), body: ListView(padding: const EdgeInsets.all(16), children: List.generate(options.length, (i) => Card(
      child: ListTile(leading: Icon(icons[i]), title: Text(options[i]), trailing: const Icon(Icons.chevron_right), onTap: () async {
        final ok = await requireSignIn(context, reason: 'create');
        if (!context.mounted || !ok) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.isZh ? '创作流程将在下一模块接入' : 'Creation workflow is scheduled for the next module.')));
      }),
    ))));
  }
}
