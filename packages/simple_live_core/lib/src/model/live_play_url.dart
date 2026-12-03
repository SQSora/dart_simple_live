import 'dart:convert';

class LivePlayUrl {
  /// 播放地址
  final List<String> urls;

  /// 请求头
  final Map<String, String>? headers;

  /// 服务端实际应用的画质标识。
  ///
  /// 部分平台会接受高画质请求但匿名降级返回低画质，UI 需要用这个值
  /// 校正当前画质，而不是一直显示用户点选的标签。
  final dynamic appliedQualityData;

  /// 起播位置，轮播视频需要从平台给出的进度开始播放。
  final Duration? startPosition;

  LivePlayUrl({
    required this.urls,
    this.headers,
    this.appliedQualityData,
    this.startPosition,
  });

  @override
  String toString() {
    return json.encode({
      "urls": urls,
      "headers": headers.toString(),
      "appliedQualityData": appliedQualityData?.toString(),
      "startPosition": startPosition?.inSeconds,
    });
  }
}
