import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_core/simple_live_core.dart';

class Sites {
  static final Map<String, Site> allSites = {
    Constant.kBiliBili: Site(
      id: Constant.kBiliBili,
      name: "哔哩哔哩",
      shortName: "B站",
      liveSite: BiliBiliSite(),
    ),
    Constant.kDouyu: Site(
      id: Constant.kDouyu,
      name: "斗鱼直播",
      shortName: "斗鱼",
      liveSite: DouyuSite(),
    ),
    Constant.kHuya: Site(
      id: Constant.kHuya,
      name: "虎牙直播",
      shortName: "虎牙",
      liveSite: HuyaSite(),
    ),
    Constant.kDouyin: Site(
      id: Constant.kDouyin,
      name: "抖音直播",
      shortName: "抖音",
      liveSite: DouyinSite(),
      supportsAnchorSearch: false,
    ),
  };

  static List<Site> get supportSites => allSites.values.toList();
}

class Site {
  final String id;
  final String name;

  /// 卡片、列表等紧凑位置使用的平台简称。
  final String shortName;
  final LiveSite liveSite;

  /// 平台搜索页是否支持“主播”模式。
  final bool supportsAnchorSearch;

  Site({
    required this.id,
    required this.name,
    String? shortName,
    required this.liveSite,
    this.supportsAnchorSearch = true,
  }) : shortName = shortName ?? name;
}
