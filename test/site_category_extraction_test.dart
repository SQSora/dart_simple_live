import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_core/simple_live_core.dart';

void main() {
  group('DouyinSite.extractCategoryName', () {
    test('prefers game_data.game_tag_info.game_tag_name over road map', () {
      final result = DouyinSite.extractCategoryName(
        {
          'game_data': {
            'game_tag_info': {'game_tag_name': ' 火影忍者手游 '},
          },
        },
        partitionRoadMap: {
          'partition': {'title': '角色扮演'},
          'sub_partition': {
            'partition': {'title': '动作格斗'},
          },
        },
      );
      expect(result, '火影忍者手游');
    });

    test('supports room.game_tag_info when game_data is absent', () {
      final result = DouyinSite.extractCategoryName({
        'game_tag_info': {'game_tag_name': ' 王者荣耀 '},
      });
      expect(result, '王者荣耀');
    });

    test('falls back to sub_partition.partition.title for non-game rooms', () {
      final result = DouyinSite.extractCategoryName(
        {'game_data': null},
        partitionRoadMap: {
          'partition': {'title': '娱乐'},
          'sub_partition': {
            'partition': {'title': ' 聊天电台 '},
          },
        },
      );
      expect(result, '聊天电台');
    });

    test('falls back to sub_partition.title when nested partition missing', () {
      final result = DouyinSite.extractCategoryName(
        {},
        partitionRoadMap: {
          'partition': {'title': '才艺'},
          'sub_partition': {'title': ' 舞蹈 '},
        },
      );
      expect(result, '舞蹈');
    });

    test(
      'falls back to partition.title when sub_partition.partition.title empty',
      () {
        final result = DouyinSite.extractCategoryName(
          {},
          partitionRoadMap: {
            'partition': {'id_str': '6', 'type': 1, 'title': ' 角色扮演 '},
            'sub_partition': {
              'partition': {'id_str': '1010042', 'type': 1, 'title': ''},
            },
          },
        );
        expect(result, '角色扮演');
      },
    );

    test('supports embedded partition_road_map and rejects invalid inputs', () {
      expect(
        DouyinSite.extractCategoryName({
          'partition_road_map': {
            'partition': {'title': '户外'},
          },
        }),
        '户外',
      );
      expect(DouyinSite.extractCategoryName(null), isNull);
      expect(DouyinSite.extractCategoryName('invalid'), isNull);
      expect(
        DouyinSite.extractCategoryName({
          'game_data': 'invalid',
        }, partitionRoadMap: []),
        isNull,
      );
      expect(
        DouyinSite.extractCategoryName(
          {
            'game_data': {
              'game_tag_info': {'game_tag_name': '   '},
            },
          },
          partitionRoadMap: {
            'partition': {'title': '  '},
            'sub_partition': {
              'partition': {'title': ''},
            },
          },
        ),
        isNull,
      );
    });
  });

  group('DouyuSite.extractCategoryName', () {
    test('extracts trimmed data.game_name', () {
      expect(
        DouyuSite.extractCategoryName({
          'data': {'game_name': ' 和平精英 '},
        }),
        '和平精英',
      );
    });

    test('returns null safely when data is missing or not a Map', () {
      expect(DouyuSite.extractCategoryName(null), isNull);
      expect(DouyuSite.extractCategoryName('oops'), isNull);
      expect(DouyuSite.extractCategoryName({'data': null}), isNull);
      expect(DouyuSite.extractCategoryName({'data': ''}), isNull);
      expect(DouyuSite.extractCategoryName({'data': []}), isNull);
      expect(DouyuSite.extractCategoryName({'data': {}}), isNull);
      expect(
        DouyuSite.extractCategoryName({
          'data': {'game_name': '   '},
        }),
        isNull,
      );
    });
  });

  group('HuyaSite.extractCategoryName', () {
    test('extracts trimmed tLiveInfo.sGameFullName', () {
      expect(
        HuyaSite.extractCategoryName({
          'roomInfo': {
            'tLiveInfo': {'sGameFullName': ' 王者荣耀 '},
            'tReplayInfo': {'sGameFullName': '户外'},
          },
        }),
        '王者荣耀',
      );
    });

    test('falls back to tReplayInfo.sGameFullName for replay rooms', () {
      expect(
        HuyaSite.extractCategoryName({
          'roomInfo': {
            'tLiveInfo': {'sGameFullName': '   '},
            'tReplayInfo': {'sGameFullName': ' 一起看 '},
          },
        }),
        '一起看',
      );
    });

    test('returns null safely on missing or non-Map fields', () {
      expect(HuyaSite.extractCategoryName(null), isNull);
      expect(HuyaSite.extractCategoryName('invalid'), isNull);
      expect(HuyaSite.extractCategoryName({'roomInfo': []}), isNull);
      expect(
        HuyaSite.extractCategoryName({
          'roomInfo': {'tLiveInfo': null, 'tReplayInfo': ''},
        }),
        isNull,
      );
    });
  });
}
