# Windows 可验证发布者

Windows ZIP 解压后，系统从 `flora_no_pili_plus.exe` 的 Authenticode 签名读取发布者。文件属性里的公司名称 `QcxFlora` 是产品元数据。SmartScreen 还会根据文件信誉与设备策略判断是否提示。

## 配置签名身份

1. 在 [Microsoft Artifact Signing](https://learn.microsoft.com/azure/artifact-signing/overview) 完成发布者身份验证，创建 Public Trust 证书配置。GitHub 可以通过 OIDC 登录，无需把私钥或 Azure 客户端密码上传到仓库。
2. 在仓库创建 `windows-code-signing` 环境，限制允许签名的分支并设置适合项目的审批规则。为这个环境建立 Microsoft Entra 联合凭据，主题为 `repo:QcxFlora/FloraNoPiliPlus:environment:windows-code-signing`，受众为 `api://AzureADTokenExchange`。在对应签名账户或证书配置上授予该身份 Artifact Signing Certificate Profile Signer 角色。
3. 在这个 GitHub 环境设置以下 Actions variables。

| 变量 | 值 |
| --- | --- |
| `ARTIFACT_SIGNING_ENDPOINT` | 资源所在区域的 HTTPS 签名端点 |
| `ARTIFACT_SIGNING_ACCOUNT` | 签名账户名 |
| `ARTIFACT_SIGNING_PROFILE` | Public Trust 证书配置名 |
| `ARTIFACT_SIGNING_SUBJECT` | 实际发布者证书的完整 Subject，格式与 Windows `SignerCertificate.Subject` 一致 |
| `ARTIFACT_SIGNING_CLIENT_ID` | 联合凭据所在应用的客户端 ID |
| `ARTIFACT_SIGNING_TENANT_ID` | Entra 租户 ID |
| `ARTIFACT_SIGNING_SUBSCRIPTION_ID` | Azure 订阅 ID |

## 构建和验证

在 Actions 手动运行 **Windows x64 portable ZIP**，选择目标分支并勾选 `sign`。工作流给 EXE 加 SHA-256 Authenticode 签名和 RFC 3161 时间戳，核对 Windows 信任链、时间戳、完整证书 Subject，再重新打包并校验 ZIP。只有签名验证通过才上传该次运行的成品 ZIP。第三方 DLL 保持原签名状态。

下载成品后完整解压，在解压目录运行以下命令检查签名。状态应为 `Valid`，证书 Subject 应与预期发布者一致，时间戳证书应存在。

```powershell
Get-AuthenticodeSignature -LiteralPath .\flora_no_pili_plus.exe |
    Format-List Status, SignerCertificate, TimeStamperCertificate
```

普通分支推送生成未签名的 Actions 构建产物。Public Trust 配置由发布者提供。

## 本地测试包签名

测试证书的 Subject 为 `CN=FloraNoPiliPlus Windows Test Code Signing`，使用 RSA 3072、SHA-256 及代码签名 EKU。私钥以不可导出方式保存在签名机的 `Cert:\CurrentUser\My`。`.cer` 仅含公钥和证书信息，供核对指纹。公开发行包如使用本测试证书，发行说明必须注明自签及其适用范围。

取得同一提交的 Actions ZIP 并校验 SHA-256，解压后使用本机证书签名：

```powershell
.\tools\windows_test_sign.ps1 -Launcher C:\work\flora\flora_no_pili_plus.exe -PublicCertificate C:\work\FloraNoPiliPlus-Windows-Test-Code-Signing.cer
```

脚本核对签名者指纹及文件完整性。Windows 默认不信任自签证书，本次核验结果为 `0x800B0109`。SmartScreen 仍可能提示。将签名后的 EXE 重新打入原目录结构，核对归档中的其他文件与 Actions 原件逐一一致。
