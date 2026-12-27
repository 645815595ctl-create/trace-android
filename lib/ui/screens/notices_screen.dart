import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_info.dart';

class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('隐私与许可')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
          children: [
            Text('你的记录保存在这台设备上', style: text.titleMedium),
            const SizedBox(height: 10),
            const Text('本应用无需账号。日程、课表、想法、图片和草稿保存在应用私有空间，未另加密。应用关闭了 Android 自动备份，卸载或清除存储会丢失记录。清空本地记录会保留设置和草稿。'),
            const SizedBox(height: 14),
            const Text('导入系统日历时才请求读取权限，读取近 30 天到未来 366 天的事件标题、时间及日历名称。系统通知与全屏闹钟可能在锁屏上显示内容，请按需开启。'),
            const SizedBox(height: 14),
            const Text('课表截图由 Google ML Kit 在本机识别，图片及识别结果不发送给 Google。SDK 可处理设备、应用、标识符和性能等诊断指标，详见下方第三方声明。发行版未申请联网权限。选图时可能产生本机临时缓存。'),
            const SizedBox(height: 24),
            Text('使用与分发', style: text.titleMedium),
            const SizedBox(height: 10),
            const Text('原创部分仅限许可允许的非商业用途。分发时须保留许可条款或官方地址及必需声明。第三方组件适用各自的条款。'),
            const SizedBox(height: 12),
            for (final item in const {
              'NOTICE': '必需声明',
              'LICENSE': 'PolyForm Noncommercial 1.0.0',
              'THIRD_PARTY_NOTICES.md': '第三方声明与识别隐私',
              'third_party/android/NOTICES.txt': '依赖清单与许可原文',
            }.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.value),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => _Document(item.key, item.value)),
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Flutter 组件许可'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: AppInfo.name,
                applicationVersion: AppInfo.version,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Document extends StatelessWidget {
  _Document(String key, this.title)
      : contents = rootBundle.loadString(key).then((raw) {
          // Bound the layout work for long, bundled third-party notices.
          final lines = raw.split('\n');
          return [for (var i = 0; i < lines.length; i += 48)
            lines.sublist(i, (i + 48).clamp(0, lines.length)).join('\n')];
        });

  final String title;
  final Future<List<String>> contents;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: FutureBuilder<List<String>>(
        future: contents,
        builder: (_, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('无法读取随附文档'));
          final blocks = snapshot.data;
          if (blocks == null) return const Center(child: CircularProgressIndicator());
          return SelectionArea(child: ListView.builder(
            padding: const EdgeInsets.all(22),
            itemCount: blocks.length,
            itemBuilder: (_, i) => Text(blocks[i]),
          ));
        },
      ),
    ),
  );
}
