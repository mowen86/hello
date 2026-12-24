# 忆芊播放器 · iOS 签名凭据本地校验与 GitHub Secrets 生成脚本
# 用法：
#   powershell -ExecutionPolicy Bypass -File .\prepare_ios_signing.ps1 `
#       -P12Path 'D:\路径\ios.p12' -MobileProvisionPath 'D:\路径\yiqian.mobileprovision' `
#       -P12Password '导出密码'
# 说明：生成的 secrets.json 仅保存在本地，切勿提交到 Git 仓库。

param(
    [Parameter(Mandatory = $true)][string]$P12Path,
    [Parameter(Mandatory = $true)][string]$MobileProvisionPath,
    [string]$P12Password = '',
    [string]$OutDir = 'D:\音乐\苹果\签名凭据'
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $P12Path)) { throw "找不到 .p12 文件: $P12Path" }
if (-not (Test-Path -LiteralPath $MobileProvisionPath)) { throw "找不到 .mobileprovision 文件: $MobileProvisionPath" }

Write-Host '==> 校验 .p12 证书与密码...' -ForegroundColor Cyan
$openssl = (Get-Command openssl -ErrorAction SilentlyContinue).Source
if (-not $openssl) { throw '本机未找到 openssl，请先安装 OpenSSL 或 Git for Windows。' }
$p12Check = & $openssl pkcs12 -in $P12Path -info -noout -passin "pass:$P12Password" 2>&1
if ($LASTEXITCODE -ne 0) {
    throw "p12 校验失败（密码错误或文件损坏）: $($p12Check -join ' ')"
}
$p12Check | Select-String -Pattern 'subject=|issuer=|MAC:' | ForEach-Object { Write-Host "    $($_.Line.Trim())" }

Write-Host '==> 解析 .mobileprovision 描述文件...' -ForegroundColor Cyan
$py = @'
import sys, json, plistlib
raw = open(sys.argv[1], 'rb').read()
start = raw.find(b'<?xml')
end = raw.rfind(b'</plist>')
if start < 0 or end < 0:
    raise SystemExit('未在 mobileprovision 中找到 plist XML')
data = plistlib.loads(raw[start:end+8])
appid = (data.get('Entitlements') or {}).get('application-identifier', '')
print(json.dumps({
    'Name': data.get('Name', ''),
    'UUID': data.get('UUID', ''),
    'TeamIdentifier': (data.get('TeamIdentifier') or [''])[0],
    'ExpirationDate': str(data.get('ExpirationDate', '')),
    'AppID': appid,
    'ProvisionsAllDevices': bool(data.get('ProvisionsAllDevices', False)),
    'DeviceCount': len(data.get('ProvisionedDevices') or [])
}, ensure_ascii=False))
'@
$pyFile = Join-Path $env:TEMP 'yiqian_parse_mobileprovision.py'
[System.IO.File]::WriteAllText($pyFile, $py, (New-Object System.Text.UTF8Encoding($false)))
$json = & python $pyFile $MobileProvisionPath
if ($LASTEXITCODE -ne 0) { throw "mobileprovision 解析失败: $json" }
$info = $json | ConvertFrom-Json
Write-Host "    Name: $($info.Name)"
Write-Host "    UUID: $($info.UUID)"
Write-Host "    TeamID: $($info.TeamIdentifier)"
Write-Host "    AppID: $($info.AppID)"
Write-Host "    有效期至: $($info.ExpirationDate)"
Write-Host "    设备数: $($info.DeviceCount)  ProvisionsAllDevices: $($info.ProvisionsAllDevices)"

if ($info.ExpirationDate -and ([datetime]::Parse($info.ExpirationDate) -lt (Get-Date))) {
    throw '描述文件已过期，请到 Apple Developer 后台重新生成。'
}
if ($info.AppID -and (-not $info.AppID.EndsWith('.com.yiqian.player'))) {
    Write-Host "    [警告] 描述文件 AppID 为 $($info.AppID)，与工程 Bundle ID com.yiqian.player 不一致，签名可能失败。" -ForegroundColor Yellow
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$secrets = [ordered]@{
    IOS_CERTIFICATE_P12       = [Convert]::ToBase64String([IO.File]::ReadAllBytes($P12Path))
    IOS_CERTIFICATE_PASSWORD  = $P12Password
    IOS_PROVISION_PROFILE     = [Convert]::ToBase64String([IO.File]::ReadAllBytes($MobileProvisionPath))
    IOS_TEAM_ID               = $info.TeamIdentifier
    IOS_SIGNING_IDENTITY      = ''
    PROFILE_NAME              = $info.Name
}
$secretFile = Join-Path $OutDir 'secrets.json'
[System.IO.File]::WriteAllText($secretFile, ($secrets | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))

Write-Host "`n==> 校验通过。请在 GitHub 仓库 Settings -> Secrets and variables -> Actions 添加以下 Secret：" -ForegroundColor Green
Write-Host '    IOS_CERTIFICATE_P12      = secrets.json 中同名字段（.p12 的 Base64）'
Write-Host '    IOS_CERTIFICATE_PASSWORD = .p12 导出密码（无密码留空）'
Write-Host '    IOS_PROVISION_PROFILE    = secrets.json 中同名字段（.mobileprovision 的 Base64）'
Write-Host "    IOS_TEAM_ID              = $($info.TeamIdentifier)"
Write-Host '    IOS_SIGNING_IDENTITY     = 可留空（development 自动用 iPhone Developer，其余用 iPhone Distribution）'
Write-Host "`n本地凭据文件: $secretFile （切勿提交到 Git）" -ForegroundColor Yellow
