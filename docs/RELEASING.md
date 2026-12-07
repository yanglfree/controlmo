# 发布 ControlMo

发布由 [`.github/workflows/release.yml`](../.github/workflows/release.yml) 自动化：

```
打 v* tag → swift test → 导入 Developer ID 证书 → 签名 app → 制作 DMG →
notarytool 公证 → staple → spctl 校验 → 用 CHANGELOG 生成 release notes →
上传 DMG + checksums.txt 到 GitHub Release
```

没有凭据时也可以本地跑同一套脚本（见 §3）。

## 1. 一次性准备

### 1.1 Developer ID Application 证书

需要 Apple Developer Program 账号（付费）。

1. 打开「钥匙串访问 → 我的证书」，找到
   `Developer ID Application: <名字> (<TEAMID>)`。
2. 右键 → 导出，格式选 `.p12`，设置一个导出密码。
   > 必须连同私钥一起导出；只导出证书会让 `codesign` 找不到身份。
3. 转成 base64：

   ```bash
   base64 -i DeveloperID.p12 -o cert.p12.b64
   ```

4. 记下证书名括号里的 10 位 Team ID。

### 1.2 App Store Connect API Key（给 `notarytool`）

1. 登录 [App Store Connect](https://appstoreconnect.apple.com) →
   「用户和访问」→「集成」→「App Store Connect API」→「团队密钥」。
2. 生成密钥，权限选 **Developer**（公证只需要这个角色）。
3. 记下 **Key ID** 与 **Issuer ID**；下载 `AuthKey_<KEYID>.p8`
   （**只能下载一次**）。
4. 转成 base64：

   ```bash
   base64 -i AuthKey_XXXXXXXXXX.p8 -o authkey.p8.b64
   ```

> 也可以用 Apple ID + App 专用密码，但 CI 里 API Key 更稳定；本地可以用
> `xcrun notarytool store-credentials` 的 keychain profile（见 §3）。

### 1.3 配置 GitHub Secrets

仓库 → Settings → Secrets and variables → Actions → New repository secret，
或使用 `gh`：

```bash
gh secret set MACOS_CERT_P12      < cert.p12.b64
gh secret set MACOS_CERT_PASSWORD --body '导出 p12 时设置的密码'
gh secret set APPLE_TEAM_ID        --body 'ABCDE12345'
gh secret set APPLE_API_KEY_ID     --body 'ABC123DEFG'
gh secret set APPLE_API_ISSUER_ID  --body '00000000-0000-0000-0000-000000000000'
gh secret set APPLE_API_KEY_P8     < authkey.p8.b64
```

| Secret | 内容 | 格式 |
| --- | --- | --- |
| `MACOS_CERT_P12` | Developer ID Application 证书 + 私钥 | `.p12` 的 base64 |
| `MACOS_CERT_PASSWORD` | `.p12` 导出密码 | 明文 |
| `APPLE_TEAM_ID` | 10 位 Team ID | 明文 |
| `APPLE_API_KEY_ID` | API Key 的 Key ID | 明文 |
| `APPLE_API_ISSUER_ID` | API Key 的 Issuer ID | UUID |
| `APPLE_API_KEY_P8` | `AuthKey_*.p8` 私钥 | base64 |

Workflow 会核对证书身份里的 Team ID 与 `APPLE_TEAM_ID` 一致，不一致直接失败。
缺少任何一项时，「Check release secrets」步骤会列出缺失项并停止。

## 2. 发一版（GitHub Actions）

1. 更新 `VERSION`（例如 `1.2.1`）。
2. 在 `CHANGELOG.md` 顶部加 `## [1.2.1] - YYYY-MM-DD` 小节
   —— release notes 直接取这一段，缺了会失败。
3. 提交并推送 `main`。
4. 打 tag 并推送（tag 必须是 `v` + 与 `VERSION` 完全一致的版本号）：

   ```bash
   git tag -a v1.2.1 -m "ControlMo v1.2.1"
   git push origin v1.2.1
   ```

5. 打开 Actions → **Release** 观察。成功后 Release 页面会有：
   - `ControlMo-v1.2.1.dmg`（已签名、已公证、已 staple）
   - `checksums.txt`（SHA-256）
   - notes 来自 CHANGELOG 对应小节

### 重跑 / 只更新资产

在 Actions 里手动运行 **Release**，`tag` 填已存在的 tag（如 `v1.2.1`）。
若该 tag 已经有 Release，workflow 会：
`gh release upload --clobber` 覆盖资产，并用 CHANGELOG 重新生成 notes。
勾选 `draft` 只会影响**新建** Release 的情况。

> Tag 与 `VERSION` 不一致、tag 格式不对、CHANGELOG 缺小节，都会在早期步骤失败，
> 不会产生半成品 Release。

## 3. 本地手动发布（不走 CI）

先建一个 notarytool keychain profile（只需一次）：

```bash
xcrun notarytool store-credentials controlmo \
  --apple-id "you@example.com" \
  --team-id "ABCDE12345" \
  --password "app-specific-password"
```

然后：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (ABCDE12345)" \
NOTARY_PROFILE=controlmo \
  bash scripts/build-dmg.sh
```

或者直接用 API Key（与 CI 相同的路径）：

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (ABCDE12345)" \
NOTARY_KEY=AuthKey_XXXXXXXXXX.p8 \
NOTARY_KEY_ID=ABC123DEFG \
NOTARY_ISSUER=00000000-0000-0000-0000-000000000000 \
  bash scripts/build-dmg.sh
```

脚本会依次完成：签名 `.app` → 制作 DMG → 签名 DMG → 公证 → staple →
`spctl` 校验。没有 `CODESIGN_IDENTITY` 时只产出未签名的 DMG。

## 4. 校验产物

```bash
# app 签名
codesign --verify --deep --strict --verbose=2 dist/ControlMo.app

# DMG 的公证 + staple
spctl --assess --type open --context context:primary-signature -v dist/ControlMo-v1.2.1.dmg
xcrun stapler validate dist/ControlMo-v1.2.1.dmg

# 挂载后检查 app
hdiutil attach -readonly dist/ControlMo-v1.2.1.dmg
spctl --assess --type execute --verbose=4 /Volumes/ControlMo/ControlMo.app
hdiutil detach /Volumes/ControlMo

# 校验和
shasum -a 256 -c dist/checksums.txt
```

## 5. 常见问题

| 现象 | 原因 / 处理 |
| --- | --- |
| `Check release secrets` 失败 | 按提示补齐对应 secret，见 §1.3 |
| `No 'Developer ID Application' identity` | `.p12` 里没有私钥，或导出的是 Apple Distribution / 开发证书 |
| Team ID 不匹配 | `APPLE_TEAM_ID` 与证书名括号中的不一致 |
| `notarytool` 返回 Invalid | 取 submission id 看日志：`xcrun notarytool log <id> --key AuthKey.p8 --key-id … --issuer …`（或 `--keychain-profile`） |
| Gatekeeper 仍拒绝 | 确认 app 用了 hardened runtime（脚本带 `--options runtime`）、DMG 公证成功且已 staple |
| `VERSION` 与 tag 不一致 | 先改 `VERSION` 再打 tag，workflow 不会自动改版本号 |

> 离线首次启动时，Gatekeeper 可能依赖系统缓存的公证票据；联网环境一般无感。
> 若目标是完全离线分发，可以在 CI 里再加一步「先对 app 做一次公证并 staple，
> 再打包 DMG」。
