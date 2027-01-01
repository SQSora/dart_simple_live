import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:simple_live_core/src/common/convert_helper.dart';
import 'package:simple_live_core/src/common/core_error.dart';
import 'package:simple_live_core/src/common/core_log.dart';
import 'package:simple_live_core/src/common/http_client.dart';
import 'package:simple_live_core/src/danmaku/bilibili_danmaku.dart';
import 'package:simple_live_core/src/interface/live_danmaku.dart';
import 'package:simple_live_core/src/interface/live_site.dart';
import 'package:simple_live_core/src/model/live_anchor_item.dart';
import 'package:simple_live_core/src/model/live_category.dart';
import 'package:simple_live_core/src/model/live_message.dart';
import 'package:simple_live_core/src/model/live_play_url.dart';
import 'package:simple_live_core/src/model/live_room_item.dart';
import 'package:simple_live_core/src/model/live_room_status.dart';
import 'package:simple_live_core/src/model/live_search_result.dart';
import 'package:simple_live_core/src/model/live_room_detail.dart';
import 'package:simple_live_core/src/model/live_play_quality.dart';
import 'package:simple_live_core/src/model/live_category_result.dart';

class BiliBiliSite implements LiveSite {
  @override
  String id = "bilibili";

  @override
  String name = "哔哩哔哩直播";

  String cookie = "";
  int userId = 0;

  @override
  LiveDanmaku getDanmaku() => BiliBiliDanmaku();

  static const String kDefaultUserAgent =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36 Edg/126.0.0.0";
  static const String kDefaultReferer = "https://live.bilibili.com/";

  String buvid3 = "";
  String buvid4 = "";
  Future<Map<String, String>> getHeader() async {
    if (buvid3.isEmpty) {
      var buvidInfo = await getBuvid();
      buvid3 = buvidInfo["b_3"] ?? "";
      buvid4 = buvidInfo["b_4"] ?? "";
    }
    return cookie.isEmpty
        ? {
            "user-agent": kDefaultUserAgent,
            "referer": kDefaultReferer,
            "cookie": 'buvid3=$buvid3;buvid4=$buvid4;',
          }
        : {
            "cookie": cookie.contains("buvid3")
                ? cookie
                : "$cookie;buvid3=$buvid3;buvid4=$buvid4;",
            "user-agent": kDefaultUserAgent,
            "referer": kDefaultReferer,
          };
  }

  @override
  Future<List<LiveCategory>> getCategores() async {
    List<LiveCategory> categories = [];
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/room/v1/Area/getList",
      queryParameters: {"need_entrance": 1, "parent_id": 0},
      header: await getHeader(),
    );
    for (var item in result["data"]) {
      List<LiveSubCategory> subs = [];
      for (var subItem in item["list"]) {
        var subCategory = LiveSubCategory(
          id: subItem["id"].toString(),
          name: asT<String?>(subItem["name"]) ?? "",
          parentId: asT<String?>(subItem["parent_id"]) ?? "",
          pic: "${asT<String?>(subItem["pic"]) ?? ""}@100w.png",
        );
        subs.add(subCategory);
      }
      var category = LiveCategory(
        children: subs,
        id: item["id"].toString(),
        name: asT<String?>(item["name"]) ?? "",
      );
      categories.add(category);
    }
    return categories;
  }

  @override
  Future<LiveCategoryResult> getCategoryRooms(
    LiveSubCategory category, {
    int page = 1,
  }) async {
    // 旧的 second/getList 接口已被风控拦截，改用分区页实际使用的接口。
    const pageSize = 30;
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/room/v1/area/getRoomList",
      queryParameters: {
        "area_id": category.id,
        "sort_type": "online",
        "page_size": pageSize,
        "page": page,
      },
      header: await getHeader(),
    );

    var list = (result["data"] as List?) ?? [];
    var hasMore = list.length >= pageSize;
    var replayRoomIds = await _getReplayRoomIds(
      list
          .map((item) => item["roomid"]?.toString() ?? "")
          .where((roomId) => roomId.isNotEmpty)
          .toList(),
    );
    var items = <LiveRoomItem>[];
    for (var item in list) {
      var cover = item["cover"]?.toString() ?? "";
      if (cover.isNotEmpty && !cover.contains("@")) {
        cover = "$cover@400w.jpg";
      }
      var roomItem = LiveRoomItem(
        roomId: item["roomid"].toString(),
        title: item["title"].toString(),
        cover: cover,
        userName: item["uname"].toString(),
        userAvatar: (item["face"] ?? item["uface"] ?? "").toString(),
        online: int.tryParse(item["online"].toString()) ?? 0,
        isReplay: replayRoomIds.contains(item["roomid"].toString()),
      );
      items.add(roomItem);
    }
    return LiveCategoryResult(hasMore: hasMore, items: items);
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualites({
    required LiveRoomDetail detail,
  }) async {
    if (detail.isRecord) {
      final round = await _getRoundPlayVideo(detail.roomId);
      return [LivePlayQuality(quality: "轮播", data: round)];
    }
    List<LivePlayQuality> qualities = [];
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/xlive/web-room/v2/index/getRoomPlayInfo",
      queryParameters: {
        "room_id": detail.roomId,
        "protocol": "0,1",
        "format": "0,1,2",
        "codec": "0,1",
        "platform": "web",
      },
      header: await getHeader(),
    );
    var qualitiesMap = <int, String>{};
    for (var item in result["data"]["playurl_info"]["playurl"]["g_qn_desc"]) {
      qualitiesMap[int.tryParse(item["qn"].toString()) ?? 0] = item["desc"]
          .toString();
    }

    for (var item
        in result["data"]["playurl_info"]["playurl"]["stream"][0]["format"][0]["codec"][0]["accept_qn"]) {
      var qualityItem = LivePlayQuality(
        quality: qualitiesMap[item] ?? "未知清晰度",
        data: item,
      );
      qualities.add(qualityItem);
    }
    return qualities;
  }

  @override
  Future<LivePlayUrl> getPlayUrls({
    required LiveRoomDetail detail,
    required LivePlayQuality quality,
  }) async {
    if (detail.isRecord) {
      final round = quality.data;
      if (round is! _BilibiliRoundPlayData) {
        throw CoreError("轮播信息已失效，请刷新后重试");
      }
      return _getRoundPlayUrl(round);
    }
    List<String> urls = [];
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/xlive/web-room/v2/index/getRoomPlayInfo",
      queryParameters: {
        "room_id": detail.roomId,
        "protocol": "0,1",
        "format": "0,2",
        "codec": "0",
        "platform": "web",
        "qn": quality.data,
      },
      header: await getHeader(),
    );
    var streamList = result["data"]["playurl_info"]["playurl"]["stream"];
    Object? appliedQualityData;
    for (var streamItem in streamList) {
      var formatList = streamItem["format"];
      for (var formatItem in formatList) {
        var codecList = formatItem["codec"];
        for (var codecItem in codecList) {
          appliedQualityData ??= codecItem["current_qn"];
          var urlList = codecItem["url_info"];
          var baseUrl = codecItem["base_url"].toString();
          for (var urlItem in urlList) {
            urls.add("${urlItem["host"]}$baseUrl${urlItem["extra"]}");
          }
        }
      }
    }
    // 对链接进行排序，包含mcdn的在后
    urls.sort((a, b) {
      final aRank = a.contains("mcdn") ? 1 : 0;
      final bRank = b.contains("mcdn") ? 1 : 0;
      return aRank.compareTo(bRank);
    });
    return LivePlayUrl(
      urls: urls,
      appliedQualityData: appliedQualityData,
      headers: {
        "referer": "https://live.bilibili.com",
        "user-agent":
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/115.0.0.0 Safari/537.36 Edg/115.0.1901.188",
      },
    );
  }

  Future<_BilibiliRoundPlayData> _getRoundPlayVideo(String roomId) async {
    final result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/live/getRoundPlayVideo",
      queryParameters: {"room_id": roomId},
      header: {
        "referer": "https://live.bilibili.com/$roomId",
        "user-agent": kDefaultUserAgent,
      },
    );
    if (result["code"] != 0) {
      throw CoreError("轮播源暂不可用，请稍后重试");
    }
    final data = result["data"];
    final bvid = data?["bvid"]?.toString() ?? "";
    final cid = int.tryParse(data?["cid"]?.toString() ?? "") ?? 0;
    if (bvid.isEmpty || cid <= 0) {
      throw CoreError("轮播源暂不可用，请稍后重试");
    }
    return _BilibiliRoundPlayData(
      bvid: bvid,
      cid: cid,
      playTime: int.tryParse(data?["play_time"]?.toString() ?? "") ?? 0,
    );
  }

  Future<LivePlayUrl> _getRoundPlayUrl(_BilibiliRoundPlayData round) async {
    final headers = {
      "referer": "https://www.bilibili.com/video/${round.bvid}",
      "user-agent": kDefaultUserAgent,
    };
    final result = await HttpClient.instance.getJson(
      "https://api.bilibili.com/x/player/playurl",
      queryParameters: {
        "bvid": round.bvid,
        "cid": round.cid,
        "qn": 64,
        "fnval": 0,
        "fnver": 0,
        "fourk": 1,
        "platform": "html5",
        "high_quality": 1,
      },
      header: headers,
    );
    final data = result["data"];
    final durl = data?["durl"];
    if (durl is! List || durl.isEmpty) {
      throw CoreError("轮播源暂不可用，请稍后重试");
    }
    final url = durl.first["url"]?.toString() ?? "";
    if (url.isEmpty) {
      throw CoreError("轮播源暂不可用，请稍后重试");
    }
    return LivePlayUrl(
      urls: [url],
      headers: headers,
      appliedQualityData: data?["quality"],
      startPosition: Duration(seconds: round.playTime),
    );
  }

  /// 批量补齐分区/推荐列表中轮播房间的状态。
  Future<Set<String>> _getReplayRoomIds(List<String> roomIds) async {
    if (roomIds.isEmpty) {
      return {};
    }
    try {
      final result = await HttpClient.instance.getJson(
        "https://api.live.bilibili.com/xlive/web-room/v1/index/getRoomBaseInfo",
        queryParameters: {
          "req_biz": "web_room_componet",
          "room_ids": roomIds.join(","),
        },
        header: await getHeader(),
      );
      final byRoomIds = result["data"]?["by_room_ids"];
      if (byRoomIds is! Map) {
        return {};
      }
      final replayIds = <String>{};
      byRoomIds.forEach((key, value) {
        if (asT<int?>(value?["live_status"]) == 2) {
          replayIds.add(key.toString());
        }
      });
      return replayIds;
    } catch (e) {
      CoreLog.error(e);
      return {};
    }
  }

  @override
  Future<LiveCategoryResult> getRecommendRooms({int page = 1}) async {
    const baseUrl =
        "https://api.live.bilibili.com/xlive/web-interface/v1/second/getListByArea";
    var url = "$baseUrl?platform=web&sort=online&page_size=30&page=$page";

    var queryParams = await getWbiSign(url);

    var result = await HttpClient.instance.getJson(
      baseUrl,
      queryParameters: queryParams,
      header: await getHeader(),
    );

    var list = result["data"]["list"] as List;
    var replayRoomIds = await _getReplayRoomIds(
      list
          .map((item) => item["roomid"]?.toString() ?? "")
          .where((roomId) => roomId.isNotEmpty)
          .toList(),
    );
    var hasMore = list.isNotEmpty;
    var items = <LiveRoomItem>[];
    for (var item in list) {
      var roomItem = LiveRoomItem(
        roomId: item["roomid"].toString(),
        title: item["title"].toString(),
        cover: "${item["cover"]}@400w.jpg",
        userName: item["uname"].toString(),
        userAvatar: (item["face"] ?? item["uface"] ?? "").toString(),
        online: int.tryParse(item["online"].toString()) ?? 0,
        isReplay: replayRoomIds.contains(item["roomid"].toString()),
      );
      items.add(roomItem);
    }
    return LiveCategoryResult(hasMore: hasMore, items: items);
  }

  @override
  Future<LiveRoomDetail> getRoomDetail({required String roomId}) async {
    var roomInfo = await getRoomInfo(roomId: roomId);
    var realRoomId = roomInfo["room_info"]["room_id"].toString();

    BiliBiliDanmakuArgs? danmakuData;
    try {
      const danmuInfoBaseUrl =
          "https://api.live.bilibili.com/xlive/web-room/v1/index/getDanmuInfo";
      var danmuInfoUrl = "$danmuInfoBaseUrl?id=$realRoomId";
      var queryParams = await getWbiSign(danmuInfoUrl);
      var roomDanmakuResult = await HttpClient.instance.getJson(
        danmuInfoBaseUrl,
        queryParameters: queryParams,
        header: await getHeader(),
      );
      List<String> serverHosts =
          (roomDanmakuResult["data"]["host_list"] as List)
              .map<String>((e) => e["host"].toString())
              .toList();
      danmakuData = BiliBiliDanmakuArgs(
        roomId: int.tryParse(realRoomId) ?? 0,
        uid: userId,
        token: roomDanmakuResult["data"]["token"].toString(),
        serverHost: serverHosts.isNotEmpty
            ? serverHosts.first
            : "broadcastlv.chat.bilibili.com",
        buvid: buvid3,
        cookie: cookie,
      );
    } catch (e) {
      // 轮播房间可能拿不到弹幕凭证，不影响房间和播放。
      CoreLog.error(e);
    }

    //var buvid = await getBuvid();
    // 从 roomInfo 中提取 live_start_time
    String? liveStartTime = roomInfo["room_info"]?["live_start_time"]
        ?.toString();

    final liveStatus = asT<int?>(roomInfo["room_info"]["live_status"]) ?? 0;
    final areaName =
        roomInfo["room_info"]["area_name"]?.toString().trim() ?? "";
    final parentAreaName =
        roomInfo["room_info"]["parent_area_name"]?.toString().trim() ?? "";
    final categoryName = areaName.isNotEmpty ? areaName : parentAreaName;

    return LiveRoomDetail(
      roomId: realRoomId,
      title: roomInfo["room_info"]["title"].toString(),
      cover: roomInfo["room_info"]["cover"].toString(),
      userName: roomInfo["anchor_info"]["base_info"]["uname"].toString(),
      userAvatar: "${roomInfo["anchor_info"]["base_info"]["face"]}@100w.jpg",
      online: asT<int?>(roomInfo["room_info"]["online"]) ?? 0,
      status: liveStatus == 1,
      isRecord: liveStatus == 2,
      url: "https://live.bilibili.com/$roomId",
      introduction: roomInfo["room_info"]["description"].toString(),
      notice: "",
      danmakuData: danmakuData,
      categoryName: categoryName.isEmpty ? null : categoryName,
      showTime: liveStartTime, // 将 liveStartTime 赋值给 showTime 字段
    );
  }

  Future<Map<String, dynamic>> getRoomInfo({required String roomId}) async {
    var url =
        "https://api.live.bilibili.com/xlive/web-room/v1/index/getInfoByRoom?room_id=$roomId";
    var queryParams = await getWbiSign(url);
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/xlive/web-room/v1/index/getInfoByRoom",
      queryParameters: queryParams,
      header: await getHeader(),
    );
    return result["data"];
  }

  @override
  Future<LiveSearchRoomResult> searchRooms(
    String keyword, {
    int page = 1,
  }) async {
    const baseUrl = "https://api.bilibili.com/x/web-interface/search/type";
    const pageSize = 30;
    final params = {
      "context": "",
      "search_type": "live",
      "cover_type": "user_cover",
      "order": "",
      "keyword": keyword,
      "category_id": "",
      "__refresh__": "",
      "_extra": "",
      "highlight": "0",
      "single_column": "0",
      "page": "$page",
      "page_size": "$pageSize",
    };
    final signed = await getWbiSign(
      Uri.parse(baseUrl).replace(queryParameters: params).toString(),
    );
    var result = await HttpClient.instance.getJson(
      baseUrl,
      queryParameters: signed,
      header: await getHeader(),
    );

    final data = result["data"];
    final resultData = data?["result"];
    final list = resultData is Map && resultData["live_room"] is List
        ? resultData["live_room"] as List
        : const [];
    var items = <LiveRoomItem>[];
    for (var item in list) {
      var title = item["title"].toString();
      //移除title中的<em></em>标签
      title = title.replaceAll(RegExp(r"<.*?em.*?>"), "");
      final cover = item["cover"]?.toString() ?? "";
      var roomItem = LiveRoomItem(
        roomId: item["roomid"].toString(),
        title: title,
        cover: cover.isEmpty
            ? ""
            : cover.startsWith("http")
            ? "$cover@400w.jpg"
            : "https:$cover@400w.jpg",
        userName: item["uname"].toString(),
        userAvatar: (item["face"] ?? item["uface"] ?? "").toString(),
        online: int.tryParse(item["online"].toString()) ?? 0,
      );
      items.add(roomItem);
    }
    return LiveSearchRoomResult(
      hasMore: _searchHasMore(data, page, pageSize, items.length),
      items: items,
    );
  }

  @override
  Future<LiveSearchAnchorResult> searchAnchors(
    String keyword, {
    int page = 1,
  }) async {
    const baseUrl = "https://api.bilibili.com/x/web-interface/search/type";
    const pageSize = 30;
    final params = {
      "context": "",
      "search_type": "live_user",
      "cover_type": "user_cover",
      "order": "",
      "keyword": keyword,
      "category_id": "",
      "__refresh__": "",
      "_extra": "",
      "highlight": "0",
      "single_column": "0",
      "page": "$page",
      "page_size": "$pageSize",
    };
    final signed = await getWbiSign(
      Uri.parse(baseUrl).replace(queryParameters: params).toString(),
    );
    var result = await HttpClient.instance.getJson(
      baseUrl,
      queryParameters: signed,
      header: await getHeader(),
    );

    final data = result["data"];
    final resultData = data?["result"];
    final list = resultData is List ? resultData : const [];
    var items = <LiveAnchorItem>[];
    for (var item in list) {
      var uname = item["uname"].toString();
      //移除title中的<em></em>标签
      uname = uname.replaceAll(RegExp(r"<.*?em.*?>"), "");
      final avatar = item["uface"]?.toString() ?? "";
      var anchorItem = LiveAnchorItem(
        roomId: item["roomid"].toString(),
        avatar: avatar.isEmpty
            ? ""
            : avatar.startsWith("http")
            ? "$avatar@400w.jpg"
            : "https:$avatar@400w.jpg",
        userName: uname,
        liveStatus: asBool(item["is_live"]),
      );
      items.add(anchorItem);
    }
    return LiveSearchAnchorResult(
      hasMore: _searchHasMore(data, page, pageSize, items.length),
      items: items,
    );
  }

  bool _searchHasMore(dynamic data, int page, int pageSize, int itemCount) {
    final numPages = asT<int?>(data?["numPages"]);
    if (numPages != null && numPages > 0) {
      return page < numPages;
    }
    final numResults = asT<int?>(data?["numResults"]);
    if (numResults != null && numResults > 0) {
      return page * pageSize < numResults;
    }
    return itemCount >= pageSize;
  }

  @override
  Future<LiveRoomStatus> getLiveStatus({required String roomId}) async {
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/room/v1/Room/get_info",
      queryParameters: {"room_id": roomId},
      header: await getHeader(),
    );
    final liveStatus = asT<int?>(result["data"]["live_status"]) ?? 0;
    return switch (liveStatus) {
      1 => LiveRoomStatus.live,
      2 => LiveRoomStatus.replay,
      _ => LiveRoomStatus.offline,
    };
  }

  @override
  Future<List<LiveSuperChatMessage>> getSuperChatMessage({
    required String roomId,
  }) async {
    var result = await HttpClient.instance.getJson(
      "https://api.live.bilibili.com/av/v1/SuperChat/getMessageList",
      queryParameters: {"room_id": roomId},
      header: await getHeader(),
    );
    List<LiveSuperChatMessage> ls = [];
    for (var item in result["data"]?["list"] ?? []) {
      var message = LiveSuperChatMessage(
        id: item["id"]?.toString() ?? "",
        backgroundBottomColor: item["background_bottom_color"].toString(),
        backgroundColor: item["background_color"].toString(),
        endTime: DateTime.fromMillisecondsSinceEpoch(item["end_time"] * 1000),
        face: "${item["user_info"]["face"]}@200w.jpg",
        message: item["message"].toString(),
        price: item["price"],
        startTime: DateTime.fromMillisecondsSinceEpoch(
          item["start_time"] * 1000,
        ),
        userName: item["user_info"]["uname"].toString(),
      );
      ls.add(message);
    }
    return ls;
  }

  /// 获取 buvid3 和 buvid4
  /// 返回buvid3和buvid4
  /// ``` json
  /// {
  ///   "b_3": "buvid3",
  ///   "b_4": "buvid4",
  /// }
  /// ```
  Future<Map> getBuvid() async {
    try {
      if (cookie.contains("buvid3")) {
        return {
          "b_3": RegExp(r"buvid3=(.*?);").firstMatch(cookie)?.group(1) ?? "",
          "b_4": RegExp(r"buvid4=(.*?);").firstMatch(cookie)?.group(1) ?? "",
        };
      }

      var result = await HttpClient.instance.getJson(
        "https://api.bilibili.com/x/frontend/finger/spi",
        queryParameters: {},
        header: {
          "user-agent": kDefaultUserAgent,
          "referer": kDefaultReferer,
          "cookie": cookie,
        },
      );
      return result["data"];
    } catch (e) {
      return {"b_3": "", "b_4": ""};
    }
  }

  static String kImgKey = '';
  static String kSubKey = '';
  static DateTime? _wbiFetchedAt;
  static const Duration _wbiTtl = Duration(hours: 12);
  static const List<int> mixinKeyEncTab = [
    46,
    47,
    18,
    2,
    53,
    8,
    23,
    32,
    15,
    50,
    10,
    31,
    58,
    3,
    45,
    35,
    27,
    43,
    5,
    49,
    33,
    9,
    42,
    19,
    29,
    28,
    14,
    39,
    12,
    38,
    41,
    13,
    37,
    48,
    7,
    16,
    24,
    55,
    40,
    61,
    26,
    17,
    0,
    1,
    60,
    51,
    30,
    4,
    22,
    25,
    54,
    21,
    56,
    59,
    6,
    63,
    57,
    62,
    11,
    36,
    20,
    34,
    44,
    52,
  ];
  Future<(String, String)> getWbiKeys() async {
    final fetchedAt = _wbiFetchedAt;
    if (kImgKey.isNotEmpty &&
        kSubKey.isNotEmpty &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _wbiTtl) {
      return (kImgKey, kSubKey);
    }
    // 获取最新的 img_key 和 sub_key
    var resp = await HttpClient.instance.getJson(
      'https://api.bilibili.com/x/web-interface/nav',
      header: await getHeader(),
    );

    var imgUrl = resp["data"]["wbi_img"]["img_url"].toString();
    var subUrl = resp["data"]["wbi_img"]["sub_url"].toString();
    var imgKey = imgUrl.substring(imgUrl.lastIndexOf('/') + 1).split('.').first;
    var subKey = subUrl.substring(subUrl.lastIndexOf('/') + 1).split('.').first;

    kImgKey = imgKey;
    kSubKey = subKey;
    _wbiFetchedAt = DateTime.now();

    return (imgKey, subKey);
  }

  String getMixinKey(String origin) {
    // 对 imgKey 和 subKey 进行字符顺序打乱编码
    return mixinKeyEncTab.fold("", (s, i) => s + origin[i]).substring(0, 32);
  }

  Future<Map<String, String>> getWbiSign(String url) async {
    var (imgKey, subKey) = await getWbiKeys();

    // 为请求参数进行 wbi 签名
    var mixinKey = getMixinKey(imgKey + subKey);
    var currentTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    var queryParams = Map<String, String>.from(Uri.parse(url).queryParameters);

    queryParams["wts"] = currentTime.toString(); // 添加 wts 字段

    //按照 key 重排参数
    Map<String, String> map = {};
    var sortedKeys = queryParams.keys.toList()..sort();
    for (var key in sortedKeys) {
      var value = queryParams[key]!;
      // 过滤 value 中的 "!'()*" 字符
      map[key] = value
          .toString()
          .split('')
          .where((c) => "!'()*".contains(c) == false)
          .join('');
    }

    var query = map.keys
        .map((key) => "$key=${Uri.encodeQueryComponent(map[key]!)}")
        .join("&");
    var wbiSign = md5.convert(utf8.encode("$query$mixinKey")).toString();
    queryParams["w_rid"] = wbiSign;
    return queryParams;
  }
}

class _BilibiliRoundPlayData {
  final String bvid;
  final int cid;
  final int playTime;

  const _BilibiliRoundPlayData({
    required this.bvid,
    required this.cid,
    required this.playTime,
  });
}
