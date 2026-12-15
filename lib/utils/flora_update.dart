import 'package:PiliPlus/common/constants.dart';

/// 更新检查的目标产物。
enum FloraUpdateTarget {
  /// 电视端 APK（按设备 ABI 选择）。
  androidTv,

  /// 手机上的电视测试包（`flora.remoteTest=true`）。
  androidTvTest,

  /// 手机配对端（`flora.mode=phone`）。
  androidPhone,

  /// Windows x64 免安装 ZIP。
  windowsX64,

  /// 当前没有对应的 Flora 发布产物。
  unsupported,
}

enum FloraUpdateStatus { updateAvailable, upToDate, notComparable }

/// 只比较数字主干的语义版本解析结果，完整保留 prerelease 以便同渠道修订比较。
class FloraVersion implements Comparable<FloraVersion> {
  const FloraVersion(
    this.major,
    this.minor,
    this.patch, [
    this.preRelease = const <String>[],
  ]);

  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;

  static final _pattern = RegExp(
    r'^[vV]?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$',
  );

  static FloraVersion? tryParse(String? value) {
    if (value == null) return null;
    final match = _pattern.firstMatch(value.trim());
    if (match == null) return null;
    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = int.tryParse(match.group(3)!);
    if (major == null || minor == null || patch == null) return null;
    final pre = match.group(4)?.split('.') ?? const <String>[];
    return FloraVersion(major, minor, patch, List<String>.unmodifiable(pre));
  }

  bool get hasPreRelease => preRelease.isNotEmpty;

  String get core => '$major.$minor.$patch';

  @override
  int compareTo(FloraVersion other) {
    var result = major.compareTo(other.major);
    if (result != 0) return result;
    result = minor.compareTo(other.minor);
    if (result != 0) return result;
    result = patch.compareTo(other.patch);
    if (result != 0) return result;
    if (preRelease.isEmpty && other.preRelease.isEmpty) return 0;
    if (preRelease.isEmpty) return 1;
    if (other.preRelease.isEmpty) return -1;
    final length = preRelease.length < other.preRelease.length
        ? preRelease.length
        : other.preRelease.length;
    for (var i = 0; i < length; i++) {
      result = _compareIdentifier(preRelease[i], other.preRelease[i]);
      if (result != 0) return result;
    }
    return preRelease.length.compareTo(other.preRelease.length);
  }

  static int _compareIdentifier(String a, String b) {
    final aNumber = int.tryParse(a);
    final bNumber = int.tryParse(b);
    if (aNumber != null && bNumber != null) return aNumber.compareTo(bNumber);
    if (aNumber != null) return -1;
    if (bNumber != null) return 1;
    return a.compareTo(b);
  }

  @override
  String toString() =>
      preRelease.isEmpty ? core : '$core-${preRelease.join('.')}';
}

class FloraReleaseAsset {
  const FloraReleaseAsset({
    required this.name,
    required this.downloadUrl,
    this.size,
  });

  final String name;
  final String downloadUrl;
  final int? size;

  static FloraReleaseAsset? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final url = raw['browser_download_url'];
    if (name is! String || name.isEmpty) return null;
    if (url is! String || url.isEmpty) return null;
    final state = raw['state'];
    if (state is String && state != 'uploaded') return null;
    final size = raw['size'];
    return FloraReleaseAsset(
      name: name,
      downloadUrl: url,
      size: size is int ? size : null,
    );
  }
}

class FloraRelease {
  const FloraRelease({
    required this.tagName,
    required this.version,
    required this.body,
    required this.htmlUrl,
    required this.assets,
    this.name = '',
    this.draft = false,
    this.prerelease = false,
    this.publishedAt,
    this.createdAt,
  });

  final String tagName;
  final FloraVersion version;
  final String name;
  final String body;
  final String htmlUrl;
  final List<FloraReleaseAsset> assets;
  final bool draft;
  final bool prerelease;
  final DateTime? publishedAt;
  final DateTime? createdAt;

  DateTime? get publishedTimestamp => publishedAt ?? createdAt;

  static FloraRelease? tryParse(Object? raw) {
    if (raw is! Map) return null;
    if (raw['draft'] == true || raw['prerelease'] == true) return null;
    final tagName = raw['tag_name'];
    if (tagName is! String) return null;
    final version = FloraVersion.tryParse(tagName);
    if (version == null) return null;
    final assetsRaw = raw['assets'];
    final assets = <FloraReleaseAsset>[];
    if (assetsRaw is List) {
      for (final item in assetsRaw) {
        final asset = FloraReleaseAsset.tryParse(item);
        if (asset != null) assets.add(asset);
      }
    }
    return FloraRelease(
      tagName: tagName,
      version: version,
      name: raw['name'] is String ? raw['name'] as String : '',
      body: raw['body'] is String ? raw['body'] as String : '',
      htmlUrl: raw['html_url'] is String ? raw['html_url'] as String : '',
      assets: List<FloraReleaseAsset>.unmodifiable(assets),
      draft: raw['draft'] == true,
      prerelease: raw['prerelease'] == true,
      publishedAt: _tryParseDate(raw['published_at']),
      createdAt: _tryParseDate(raw['created_at']),
    );
  }

  static DateTime? _tryParseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }
}

/// Flora 自身 GitHub Release 的解析、版本判定和平台资产选择。
///
/// 只接受 [Constants.sourceCodeUrl] 对应仓库的 Release / 下载链接，不读取
/// 上游仓库，也不会把不适用平台或 ABI 的附件当成当前平台的更新包。
abstract final class FloraUpdate {
  static const String _tvArm64Asset = 'FloraNoPiliPlus_TV_arm64-v8a.apk';
  static const String _tvArmv7Asset = 'FloraNoPiliPlus_TV_armeabi-v7a.apk';
  static const String _phoneAsset = 'FloraNoPiliPlus_Phone_universal.apk';
  static const String _tvTestAsset = 'FloraNoPiliPlus_Test_universal.apk';
  static const String _windowsX64Asset = 'FloraNoPiliPlus_Windows_x64.zip';

  /// 解析 GitHub Releases 列表，跳过 draft、pre-release 和无效 tag。
  static List<FloraRelease> parseReleases(Object? payload) {
    if (payload is! List) return const <FloraRelease>[];
    final releases = <FloraRelease>[];
    for (final item in payload) {
      final release = FloraRelease.tryParse(item);
      if (release != null) releases.add(release);
    }
    return List<FloraRelease>.unmodifiable(releases);
  }

  /// 在 Release 列表中按语义版本选择最高稳定版，不依赖列表顺序。
  static FloraRelease? latestRelease(Object? payload) =>
      selectLatestRelease(parseReleases(payload));

  /// 选择当前平台有适用附件的最高稳定版；无适用平台资产时返回 null。
  ///
  /// 自动检查据此不弹旧版/无包平台的通知，手动检查则另行提示。
  static FloraRelease? latestReleaseForTarget(
    Object? payload, {
    required FloraUpdateTarget target,
    List<String> androidAbis = const <String>[],
  }) => selectLatestReleaseForTarget(
    parseReleases(payload),
    target: target,
    androidAbis: androidAbis,
  );

  static FloraRelease? selectLatestRelease(Iterable<FloraRelease> releases) =>
      _pickLatest(releases, (_) => true);

  static FloraRelease? selectLatestReleaseForTarget(
    Iterable<FloraRelease> releases, {
    required FloraUpdateTarget target,
    List<String> androidAbis = const <String>[],
  }) => _pickLatest(
    releases,
    (release) =>
        selectAsset(
          release,
          target: target,
          androidAbis: androidAbis,
        ) !=
        null,
  );

  static FloraRelease? _pickLatest(
    Iterable<FloraRelease> releases,
    bool Function(FloraRelease release) accept,
  ) {
    FloraRelease? latest;
    for (final release in releases) {
      if (release.draft || release.prerelease || !accept(release)) continue;
      if (latest == null) {
        latest = release;
        continue;
      }
      final cmp = release.version.compareTo(latest.version);
      if (cmp > 0) {
        latest = release;
      } else if (cmp == 0) {
        final releaseTime = release.publishedTimestamp;
        final latestTime = latest.publishedTimestamp;
        if (releaseTime != null &&
            (latestTime == null || releaseTime.isAfter(latestTime))) {
          latest = release;
        }
      }
    }
    return latest;
  }

  /// 从 `BuildConfig.versionName` 取 Flora 自己的版本标记。
  ///
  /// 当前主工程 pubspec 曾带上游 `2.2.1`，Android AOT 为 `2.2.1-<hash>`，
  /// Windows AOT 曾为 `SNAPSHOT`；这些都不是 Flora Release 的 `0.x` 版本，
  /// 不能和 `v0.1.18-tv.1` 这类 tag 直接比较。只有 `0.x` 才按语义版本比较。
  ///
  /// Android 的 `build.ps1` 会在 Flora 版本后追加 9 位 commit hash，例如
  /// `0.1.19-1de9432b4`、`0.1.19-123456789`、`0.1.19-abcdef123`；这里从
  /// 可信构建值里明确剥掉该后缀，避免同版本被误判为需要更新。
  static final _androidCommitSuffix = RegExp(r'^[0-9a-fA-F]{9}$');

  static FloraVersion? localFloraVersion(String versionName) {
    final version = FloraVersion.tryParse(versionName);
    if (version == null || version.major != 0) return null;
    if (version.preRelease.length == 1 &&
        _androidCommitSuffix.hasMatch(version.preRelease.single)) {
      return FloraVersion(version.major, version.minor, version.patch);
    }
    return version;
  }

  static int _compareCore(FloraVersion a, FloraVersion b) {
    var result = a.major.compareTo(b.major);
    if (result != 0) return result;
    result = a.minor.compareTo(b.minor);
    if (result != 0) return result;
    return a.patch.compareTo(b.patch);
  }

  /// 核心版本相同时，从渠道构建可更新到同渠道的更高修订或正式版。
  ///
  /// 本地版本的构建哈希已剥离，同一核心的历史渠道附件不会触发更新。
  static bool isReleaseNewer(FloraVersion release, FloraVersion local) {
    final core = _compareCore(release, local);
    if (core != 0) return core > 0;
    final localPre = local.preRelease;
    final releasePre = release.preRelease;
    if (localPre.isEmpty) return false;
    if (releasePre.isEmpty) return true;
    return localPre.first == releasePre.first && release.compareTo(local) > 0;
  }

  /// 本地版本比较：
  /// 1. 有 Flora `0.x` 版本标记时按语义版本；
  /// 2. 否则 Android 旧包用 `BuildConfig.buildTime` 与 Release 发布时间比较；
  /// 3. 两者都没有（例如 Windows 旧包的 `buildTime=0`、`SNAPSHOT`）时
  ///    返回不可比较，避免把旧 Release 当成新版本弹给更新的测试包。
  static FloraUpdateStatus compareRelease(
    FloraRelease release, {
    required String localVersionName,
    required int localBuildTime,
    FloraVersion? localVersion,
  }) {
    final local = localVersion ?? localFloraVersion(localVersionName);
    if (local != null) {
      return isReleaseNewer(release.version, local)
          ? FloraUpdateStatus.updateAvailable
          : FloraUpdateStatus.upToDate;
    }
    if (localBuildTime <= 0) return FloraUpdateStatus.notComparable;
    final published = release.publishedTimestamp;
    if (published == null) return FloraUpdateStatus.notComparable;
    final releaseSeconds = published.millisecondsSinceEpoch ~/ 1000;
    return releaseSeconds > localBuildTime
        ? FloraUpdateStatus.updateAvailable
        : FloraUpdateStatus.upToDate;
  }

  /// 选择当前平台/ABI 的精确附件；无匹配返回 null。
  static FloraReleaseAsset? selectAsset(
    FloraRelease release, {
    required FloraUpdateTarget target,
    List<String> androidAbis = const <String>[],
  }) {
    final byName = <String, FloraReleaseAsset>{};
    for (final asset in release.assets) {
      final path = _releasePath(asset.downloadUrl);
      if (path == null ||
          path.length != 3 ||
          path[0] != 'download' ||
          path[1] != release.tagName ||
          path[2] != asset.name) {
        continue;
      }
      byName[asset.name] = asset;
    }
    FloraReleaseAsset? named(String name) => byName[name];

    switch (target) {
      case FloraUpdateTarget.androidPhone:
        return named(_phoneAsset);
      case FloraUpdateTarget.androidTvTest:
        return named(_tvTestAsset);
      case FloraUpdateTarget.androidTv:
        for (final abi in androidAbis) {
          final name = switch (abi.trim().toLowerCase()) {
            'arm64-v8a' => _tvArm64Asset,
            'armeabi-v7a' => _tvArmv7Asset,
            _ => null,
          };
          if (name == null) continue;
          final asset = named(name);
          if (asset != null) return asset;
        }
        return null;
      case FloraUpdateTarget.windowsX64:
        return named(_windowsX64Asset);
      case FloraUpdateTarget.unsupported:
        return null;
    }
  }

  static final _repoPath = Uri.parse(Constants.sourceCodeUrl).pathSegments;

  static List<String>? _releasePath(String? url) {
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final path = uri.pathSegments;
    if (path.length < 4 ||
        path[0] != _repoPath[0] ||
        path[1] != _repoPath[1] ||
        path[2] != 'releases' ||
        path.any(
          (part) =>
              part.isEmpty || part == '.' || part == '..' || part.contains('/'),
        )) {
      return null;
    }
    return path.sublist(3);
  }

  static bool isFloraReleaseUrl(String? url) {
    final path = _releasePath(url);
    return path != null &&
        ((path.length == 2 && path[0] == 'tag') ||
            (path.length == 1 && path[0] == 'latest'));
  }

  static bool isFloraDownloadUrl(String? url) {
    final path = _releasePath(url);
    return path != null && path.length == 3 && path[0] == 'download';
  }

  /// Release 页面链接；始终回退到本项目，不使用上游或未知地址。
  static String releasePageUrl([FloraRelease? release]) {
    final path = _releasePath(release?.htmlUrl);
    if (path != null &&
        path.length == 2 &&
        path[0] == 'tag' &&
        path[1] == release!.tagName) {
      return release.htmlUrl;
    }
    return '${Constants.sourceCodeUrl}/releases/latest';
  }
}
