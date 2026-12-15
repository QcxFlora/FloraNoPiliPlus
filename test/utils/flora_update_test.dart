import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/utils/flora_update.dart';
import 'package:flutter_test/flutter_test.dart';

const _repo = 'https://github.com/QcxFlora/FloraNoPiliPlus';
const _tag = 'v0.1.18-tv.1';

Map<String, dynamic> _asset(String name, {String? tag, String? url}) => {
  'name': name,
  'state': 'uploaded',
  'browser_download_url':
      url ?? '$_repo/releases/download/${tag ?? _tag}/$name',
};

Map<String, dynamic> _release({
  String tag = _tag,
  List<Map<String, dynamic>> assets = const [],
  bool draft = false,
  bool prerelease = false,
  String? htmlUrl,
  String? createdAt,
  String? publishedAt,
}) => {
  'tag_name': tag,
  'name': tag,
  'body': 'release notes',
  'html_url': htmlUrl ?? '$_repo/releases/tag/$tag',
  'draft': draft,
  'prerelease': prerelease,
  'created_at': createdAt ?? '2026-12-12T10:45:34Z',
  'published_at': publishedAt ?? '2026-12-12T10:53:09Z',
  'assets': assets,
};

FloraRelease _latest(Map<String, dynamic> raw) =>
    FloraUpdate.latestRelease([raw])!;

List<Map<String, dynamic>> _allAssets({String tag = _tag}) => [
  _asset('FloraNoPiliPlus_TV_arm64-v8a.apk', tag: tag),
  _asset('FloraNoPiliPlus_TV_armeabi-v7a.apk', tag: tag),
  _asset('FloraNoPiliPlus_Phone_universal.apk', tag: tag),
  _asset('FloraNoPiliPlus_Test_universal.apk', tag: tag),
  _asset('FloraNoPiliPlus_Windows_x64.zip', tag: tag),
];

void main() {
  group('source', () {
    test('update API and release links point at Flora repository', () {
      expect(
        Api.latestApp,
        startsWith(
          'https://api.github.com/repos/QcxFlora/FloraNoPiliPlus/releases',
        ),
      );
      expect(Api.latestApp, isNot(contains('bggRGjQaUbCoE')));
      expect(Constants.sourceCodeUrl, _repo);
      expect(FloraUpdate.releasePageUrl(), '$_repo/releases/latest');
      expect(
        FloraUpdate.isFloraReleaseUrl('$_repo/releases/tag/$_tag'),
        isTrue,
      );
      expect(
        FloraUpdate.isFloraDownloadUrl('$_repo/releases/download/$_tag/a.apk'),
        isTrue,
      );
      expect(
        FloraUpdate.isFloraDownloadUrl(
          'https://github.com/bggRGjQaUbCoE/PiliPlus/releases/download/x/a.apk',
        ),
        isFalse,
      );
    });
  });

  group('release parsing and semantic version', () {
    test('selects highest stable semantic version instead of first item', () {
      final latest = FloraUpdate.latestRelease([
        _release(
          tag: 'v0.1.9-tv.1',
          assets: _allAssets(tag: 'v0.1.9-tv.1'),
        ),
        _release(
          tag: 'v0.1.18-tv.1',
          assets: _allAssets(),
        ),
        _release(tag: 'v0.1.19-tv.1', draft: true),
        _release(tag: 'v0.1.20-tv.1', prerelease: true),
        _release(tag: 'not-a-tag'),
        _release(tag: 'v0.1.8-tv.1'),
      ]);
      expect(latest?.tagName, _tag);
      expect(latest?.version.core, '0.1.18');
    });

    test(
      'compares versions numerically and handles channels/hash suffixes',
      () {
        final same = _latest(_release(tag: 'v0.1.18-tv.1'));
        expect(
          FloraVersion.tryParse(
            'v0.1.18-tv.1',
          )!.compareTo(FloraVersion.tryParse('0.1.9')!),
          greaterThan(0),
        );
        expect(FloraVersion.tryParse('SNAPSHOT'), isNull);

        expect(
          FloraUpdate.compareRelease(
            same,
            localVersionName: '0.1.17',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.updateAvailable,
        );
        expect(
          FloraUpdate.compareRelease(
            same,
            localVersionName: '0.1.18',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.upToDate,
        );
        expect(
          FloraUpdate.compareRelease(
            same,
            localVersionName: '0.1.19',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.upToDate,
        );
        expect(
          FloraUpdate.compareRelease(
            same,
            localVersionName: '0.1.18-tv.1',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.upToDate,
        );

        final rev2 = _latest(_release(tag: 'v0.1.19-tv.2'));
        expect(
          FloraUpdate.compareRelease(
            rev2,
            localVersionName: '0.1.19-tv.1',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.updateAvailable,
        );
        final stable = _latest(_release(tag: 'v0.1.19'));
        expect(
          FloraUpdate.compareRelease(
            stable,
            localVersionName: '0.1.19-tv.2',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.updateAvailable,
        );
        final rev1 = _latest(_release(tag: 'v0.1.19-tv.1'));
        expect(
          FloraUpdate.compareRelease(
            rev1,
            localVersionName: '0.1.19-abc123456',
            localBuildTime: 0,
          ),
          FloraUpdateStatus.upToDate,
        );
      },
    );

    test('strips 9-char Android commit hash from trusted build version', () {
      expect(
        FloraUpdate.localFloraVersion('0.1.19-1de9432b4')?.toString(),
        '0.1.19',
      );
      expect(
        FloraUpdate.localFloraVersion('0.1.19-123456789')?.toString(),
        '0.1.19',
      );
      expect(
        FloraUpdate.localFloraVersion('0.1.19-abcdef123')?.toString(),
        '0.1.19',
      );
      final same = _latest(_release(tag: 'v0.1.19-tv.1'));
      for (final name in const [
        '0.1.19-1de9432b4',
        '0.1.19-123456789',
        '0.1.19-abcdef123',
      ]) {
        expect(
          FloraUpdate.compareRelease(
            same,
            localVersionName: name,
            localBuildTime: 0,
          ),
          FloraUpdateStatus.upToDate,
        );
      }
      final next = _latest(_release(tag: 'v0.1.20-tv.1'));
      expect(
        FloraUpdate.compareRelease(
          next,
          localVersionName: '0.1.19-123456789',
          localBuildTime: 0,
        ),
        FloraUpdateStatus.updateAvailable,
      );
    });
  });

  group('old build markers', () {
    final release = _latest(_release());

    test('does not notify old release to newer Android AOT test build', () {
      final dec15 = DateTime.utc(2026, 12, 15).millisecondsSinceEpoch ~/ 1000;
      expect(
        FloraUpdate.compareRelease(
          release,
          localVersionName: '2.2.1-1de9432b4',
          localBuildTime: dec15,
        ),
        FloraUpdateStatus.upToDate,
      );
      expect(FloraUpdate.localFloraVersion('2.2.1-1de9432b4'), isNull);
    });

    test('uses buildTime for old Android build older than the release', () {
      final dec11 = DateTime.utc(2026, 12, 11).millisecondsSinceEpoch ~/ 1000;
      expect(
        FloraUpdate.compareRelease(
          release,
          localVersionName: '2.2.1-5bd81464a',
          localBuildTime: dec11,
        ),
        FloraUpdateStatus.updateAvailable,
      );
    });

    test('unknown Windows build marker cannot notify an old release', () {
      expect(
        FloraUpdate.compareRelease(
          release,
          localVersionName: 'SNAPSHOT',
          localBuildTime: 0,
        ),
        FloraUpdateStatus.notComparable,
      );
    });
  });

  group('platform asset selection', () {
    final release = _latest(_release(assets: _allAssets()));

    test('TV selects exact ABI asset in supported ABI order', () {
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['arm64-v8a', 'armeabi-v7a'],
        )?.name,
        'FloraNoPiliPlus_TV_arm64-v8a.apk',
      );
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['armeabi-v7a', 'arm64-v8a'],
        )?.name,
        'FloraNoPiliPlus_TV_armeabi-v7a.apk',
      );
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['x86_64'],
        ),
        isNull,
      );
    });

    test('TV falls back to next supported ABI when asset missing', () {
      final only32 = _latest(
        _release(
          assets: [
            _asset('FloraNoPiliPlus_TV_armeabi-v7a.apk'),
          ],
        ),
      );
      expect(
        FloraUpdate.selectAsset(
          only32,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['arm64-v8a', 'armeabi-v7a'],
        )?.name,
        'FloraNoPiliPlus_TV_armeabi-v7a.apk',
      );
      expect(
        FloraUpdate.selectAsset(
          only32,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['arm64-v8a'],
        ),
        isNull,
      );
    });

    test('phone pairing and TV test builds select their universal APK', () {
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.androidPhone,
        )?.name,
        'FloraNoPiliPlus_Phone_universal.apk',
      );
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.androidTvTest,
        )?.name,
        'FloraNoPiliPlus_Test_universal.apk',
      );
    });

    test('Windows selects x64 zip and unsupported platforms get no asset', () {
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.windowsX64,
        )?.name,
        'FloraNoPiliPlus_Windows_x64.zip',
      );
      expect(
        FloraUpdate.selectAsset(
          release,
          target: FloraUpdateTarget.unsupported,
        ),
        isNull,
      );
    });

    test('filters releases by platform asset before choosing latest', () {
      final payload = [
        _release(
          tag: 'v0.1.20-tv.1',
          assets: [
            _asset(
              'FloraNoPiliPlus_TV_arm64-v8a.apk',
              tag: 'v0.1.20-tv.1',
            ),
          ],
        ),
        _release(
          tag: 'v0.1.19-tv.1',
          assets: _allAssets(tag: 'v0.1.19-tv.1'),
        ),
      ];
      expect(
        FloraUpdate.latestReleaseForTarget(
          payload,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['arm64-v8a'],
        )?.tagName,
        'v0.1.20-tv.1',
      );
      expect(
        FloraUpdate.latestReleaseForTarget(
          payload,
          target: FloraUpdateTarget.windowsX64,
        )?.tagName,
        'v0.1.19-tv.1',
      );
      expect(
        FloraUpdate.latestReleaseForTarget(
          payload,
          target: FloraUpdateTarget.unsupported,
        ),
        isNull,
      );
    });

    test('asset URL must identify the named file and selected release', () {
      const name = 'FloraNoPiliPlus_Windows_x64.zip';
      for (final url in const [
        '$_repo/releases/download/v0.1.18-tv.1/another.zip',
        '$_repo/releases/download/v0.1.11/FloraNoPiliPlus_Windows_x64.zip',
        '$_repo/releases/download/v0.1.18-tv.1/%2fFloraNoPiliPlus_Windows_x64.zip',
      ]) {
        final release = _latest(_release(assets: [_asset(name, url: url)]));
        expect(
          FloraUpdate.selectAsset(
            release,
            target: FloraUpdateTarget.windowsX64,
          ),
          isNull,
          reason: url,
        );
      }
    });

    test('no match never falls back to another platform or upstream URL', () {
      final androidOnly = _latest(
        _release(
          assets: [
            _asset('FloraNoPiliPlus_TV_arm64-v8a.apk'),
            _asset(
              'FloraNoPiliPlus_Windows_x64.zip',
              url: 'https://github.com/bggRGjQaUbCoE/PiliPlus/releases/download/x/FloraNoPiliPlus_Windows_x64.zip',
            ),
          ],
        ),
      );
      expect(
        FloraUpdate.selectAsset(
          androidOnly,
          target: FloraUpdateTarget.windowsX64,
        ),
        isNull,
      );
      expect(
        FloraUpdate.selectAsset(
          androidOnly,
          target: FloraUpdateTarget.androidTv,
          androidAbis: const ['armeabi-v7a'],
        ),
        isNull,
      );
      expect(
        FloraUpdate.selectAsset(
          androidOnly,
          target: FloraUpdateTarget.androidPhone,
        ),
        isNull,
      );
      expect(
        FloraUpdate.releasePageUrl(
          _latest(
            _release(
              htmlUrl:
                  'https://github.com/bggRGjQaUbCoE/PiliPlus/releases/tag/x',
            ),
          ),
        ),
        '$_repo/releases/latest',
      );
    });
  });
}
