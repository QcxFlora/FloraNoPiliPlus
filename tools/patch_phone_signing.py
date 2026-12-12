# -*- coding: utf-8 -*-
"""给 `flutter create` 现场生成的手机端 Android 工程打上「固定签名」。

手机端 `phone/` 只提交 Dart 源码，Android 脚手架由 CI 用 `flutter create` 生成。
模板默认用 debug 签名，而 CI 每次都是新 runner —— 每次生成的 debug 密钥都不一样，
结果就是「新包签名和已装的不一致，不能覆盖安装」。

这里把仓库里那把固定的 release 密钥（android/app/flora-release.jks）复制进生成的
工程，并改 build.gradle.kts 让 release 用它签名。电视端工程本来就读
`android/key.properties`，两边因此共用同一把签名。

顺带注入 Maven 镜像：Maven Central 对 CI 出口 IP 限流很凶，
实测连续三次把构建打挂在 `kotlin-gradle-plugins-bom` 上（HTTP 429）。
Gradle 还会缓存这个失败，重试都在 6 秒内秒挂，所以必须换源而不是重试。
"""
from __future__ import annotations

import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PHONE = ROOT / "phone"
KEYSTORE_SRC = ROOT / "android" / "app" / "flora-release.jks"

SNIPPET = """
    // 固定签名（CI 注入）：与电视端共用 android/app/flora-release.jks，
    // 保证手机端也能覆盖升级。详见 tools/patch_phone_signing.py
    val floraKeyProps = Properties()
    val floraKeyFile = rootProject.file("key.properties")
    if (floraKeyFile.exists()) {
        floraKeyFile.inputStream().use { floraKeyProps.load(it) }
    }
    signingConfigs {
        create("floraRelease") {
            if (floraKeyProps.getProperty("storeFile") != null) {
                storeFile = file(floraKeyProps.getProperty("storeFile"))
                storePassword = floraKeyProps.getProperty("storePassword")
                keyAlias = floraKeyProps.getProperty("keyAlias")
                keyPassword = floraKeyProps.getProperty("keyPassword")
                storeType = floraKeyProps.getProperty("storeType") ?: "PKCS12"
            }
        }
    }
"""


MIRROR_BLOCK = """        // Maven Central 对 CI 出口 IP 限流（实测连续 429），
        // 阿里云镜像优先，失败再回落到官方仓库。
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
"""


def inject_maven_mirror(path: pathlib.Path) -> bool:
    """往 flutter create 生成的工程里插阿里云镜像。已插过就跳过。"""
    if not path.exists():
        return False
    text = path.read_text(encoding="utf-8")
    if "aliyun" in text:
        return True
    for original in (
        "    repositories {\n        google()\n        mavenCentral()\n    }",
        "    repositories {\n        google()\n        mavenCentral()\n        gradlePluginPortal()\n    }",
    ):
        if original in text:
            parts = original.split("\n", 1)
            text = text.replace(
                original,
                parts[0] + "\n" + MIRROR_BLOCK + parts[1],
                1,
            )
            path.write_text(text, encoding="utf-8")
            return True
    return False


def main() -> int:
    gradle = PHONE / "android" / "app" / "build.gradle.kts"
    if not gradle.exists():
        print(f"找不到 {gradle}（要先 flutter create 生成脚手架）", file=sys.stderr)
        return 1
    if not KEYSTORE_SRC.exists():
        print(f"找不到签名文件 {KEYSTORE_SRC}", file=sys.stderr)
        return 1

    shutil.copy(KEYSTORE_SRC, PHONE / "android" / "app" / "flora-release.jks")
    (PHONE / "android" / "key.properties").write_text(
        "storeFile=flora-release.jks\n"
        "storePassword=flora2026\n"
        "keyAlias=flora\n"
        "keyPassword=flora2026\n"
        "storeType=PKCS12\n",
        encoding="utf-8",
    )

    text = gradle.read_text(encoding="utf-8")
    if "floraRelease" not in text:
        marker = "android {"
        idx = text.index(marker) + len(marker)
        text = text[:idx] + SNIPPET + text[idx:]
        text = text.replace(
            'signingConfig = signingConfigs.getByName("debug")',
            'signingConfig = signingConfigs.getByName("floraRelease")',
        )
        # Kotlin DSL 里 `java` 被 JavaPluginExtension 占用了，
        # 直接写 java.util.Properties() 会报 Unresolved reference 'util'，
        # 所以在文件最前面补 import（必须在 plugins {} 之前）。
        if "import java.util.Properties" not in text:
            text = "import java.util.Properties\n\n" + text
        gradle.write_text(text, encoding="utf-8")

    # Maven 镜像：settings.gradle.kts（插件解析）与 build.gradle.kts（依赖解析）都要
    for rel in ("android/settings.gradle.kts", "android/build.gradle.kts"):
        print(f"maven mirror in {rel}:", inject_maven_mirror(PHONE / rel))

    ok = "floraRelease" in gradle.read_text(encoding="utf-8")
    print("phone signing patched:", ok)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
