import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/services/link_parser.dart';

void main() {
  test("parses supported live links", () async {
    final parser = LinkParser();

    final bilibili = await parser.parse("https://live.bilibili.com/12345");
    expect(bilibili?.site.id, Constant.kBiliBili);
    expect(bilibili?.roomId, "12345");

    final douyu = await parser.parse("https://www.douyu.com/67890");
    expect(douyu?.site.id, Constant.kDouyu);
    expect(douyu?.roomId, "67890");

    final douyuTopic = await parser.parse(
      "https://www.douyu.com/topic/abc?rid=24680",
    );
    expect(douyuTopic?.site.id, Constant.kDouyu);
    expect(douyuTopic?.roomId, "24680");

    final huya = await parser.parse("https://www.huya.com/54321");
    expect(huya?.site.id, Constant.kHuya);
    expect(huya?.roomId, "54321");

    final douyin = await parser.parse("https://live.douyin.com/98765");
    expect(douyin?.site.id, Constant.kDouyin);
    expect(douyin?.roomId, "98765");

    final webcast = await parser.parse(
      "https://webcast.amemv.com/webcast/reflow/13579",
    );
    expect(webcast?.site.id, Constant.kDouyin);
    expect(webcast?.roomId, "13579");
  });

  test("resolves short links before parsing", () async {
    final parser = LinkParser(
      redirectResolver: (url) async {
        if (url.contains("b23.tv")) {
          return "https://live.bilibili.com/111";
        }
        if (url.contains("v.douyin.com")) {
          return "https://live.douyin.com/222";
        }
        return "";
      },
    );

    final bilibili = await parser.parse("https://b23.tv/abc123");
    expect(bilibili?.site.id, Constant.kBiliBili);
    expect(bilibili?.roomId, "111");

    final douyin = await parser.parse("https://v.douyin.com/xyz/");
    expect(douyin?.site.id, Constant.kDouyin);
    expect(douyin?.roomId, "222");
  });

  test("returns null for unsupported or non-live page links", () async {
    final parser = LinkParser();
    expect(await parser.parse(""), isNull);
    expect(await parser.parse("https://example.com/123"), isNull);
    expect(await parser.parse("https://www.douyu.com/topic/abc"), isNull);
    expect(
      await parser.parse("https://www.bilibili.com/video/BV1xx411c7mD"),
      isNull,
    );
    expect(await parser.parse("https://space.bilibili.com/123456"), isNull);
    expect(
      await parser.parse("https://www.bilibili.com/read/cv123456"),
      isNull,
    );
    expect(await parser.parse("https://www.huya.com/g/1"), isNull);
    expect(await parser.parse("https://www.douyu.com/directory/all"), isNull);
  });

  test("short video links stay unsupported", () async {
    final parser = LinkParser(
      redirectResolver: (url) async {
        if (url.contains("b23.tv")) {
          return "https://www.bilibili.com/video/BV1xx411c7mD";
        }
        return "";
      },
    );
    expect(await parser.parse("https://b23.tv/abc123"), isNull);
  });
}
