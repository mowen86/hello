# 忆芊播放器 · Windows 一键触发 GitHub Actions 云端 Mac 构建并取回 IPA
# 用法：
#   $env:GITHUB_TOKEN = 'github_pat_xxxx'
#   powershell -ExecutionPolicy Bypass -File .\build_ipa_cloud.ps1 -Repo '你的用户名/仓库名'
# 需先在 GitHub 仓库 Settings -> Secrets and variables -> Actions 配置签名凭据（见 prepare_ios_signing.ps1 输出）

param(
    [Parameter(Mandatory = $true)][string]$Repo,
    [string]$Token = $env:GITHUB_TOKEN,
    [string]$Branch = 'main',
    [ValidateSet('development', 'ad-hoc', 'app-store')][string]$ExportMethod = 'development',
    [string]$OutDir = 'D:\音乐\苹果\输出',
    [int]$WaitMinutes = 40,
    [string]$WorkflowFile = 'build_ios_ipa.yml'
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Token)) {
    throw '未提供 GITHUB_TOKEN。请设置环境变量 $env:GITHUB_TOKEN 或传入 -Token（需 repo / workflow 权限）。'
}

$api = "https://api.github.com/repos/$Repo"
$headers = @{
    'Authorization' = "Bearer $Token"
    'Accept'        = 'application/vnd.github+json'
    'User-Agent'    = 'YiQianPlayer-CloudBuild'
    'X-GitHub-Api-Version' = '2022-11-28'
}

function Invoke-GitHub {
    param([string]$Method, [string]$Url, [object]$Body = $null)
    $params = @{ Method = $Method; Uri = $Url; Headers = $headers }
    if ($null -ne $Body) {
        $params['ContentType'] = 'application/json; charset=utf-8'
        $params['Body'] = ($Body | ConvertTo-Json -Depth 6 -Compress)
    }
    return Invoke-RestMethod @params
}

Write-Host "==> 触发云端构建: $Repo / $WorkflowFile ($ExportMethod)" -ForegroundColor Cyan
$triggeredAt = (Get-Date).ToUniversalTime().AddMinutes(-2)
$dispatch = @{
    ref    = $Branch
    inputs = @{ export_method = $ExportMethod }
}
Invoke-GitHub -Method POST -Url "$api/actions/workflows/$WorkflowFile/dispatches" -Body $dispatch | Out-Null

Write-Host '==> 等待 GitHub Actions 创建运行记录...' -ForegroundColor Cyan
$run = $null
for ($i = 0; $i -lt 20; $i++) {
    $runs = Invoke-GitHub -Method GET -Url "$api/actions/runs?event=workflow_dispatch&per_page=10"
    $run = $runs.workflow_runs | Where-Object {
        $_.created_at -and ([datetime]::Parse($_.created_at).ToUniversalTime() -ge $triggeredAt)
    } | Sort-Object created_at -Descending | Select-Object -First 1
    if ($run) { break }
    Start-Sleep -Seconds 3
}
if (-not $run) { throw '未找到刚触发的 workflow run，请检查仓库分支与 workflow 文件是否存在。' }

Write-Host "==> Run #$($run.id): $($run.html_url)" -ForegroundColor Cyan
$deadline = (Get-Date).AddMinutes($WaitMinutes)
while ($true) {
    if ((Get-Date) -gt $deadline) { throw "等待超时（$WaitMinutes 分钟），请到 $($run.html_url) 查看日志。" }
    $state = Invoke-GitHub -Method GET -Url "$api/actions/runs/$($run.id)"
    Write-Host "    状态: $($state.status) / $($state.conclusion)"
    if ($state.status -eq 'completed') {
        $run = $state
        break
    }
    Start-Sleep -Seconds 10
}

if ($run.conclusion -ne 'success') {
    throw "云端构建未成功（$($run.conclusion)），请查看日志: $($run.html_url)"
}

Write-Host '==> 查找 IPA 构建产物...' -ForegroundColor Cyan
$arts = Invoke-GitHub -Method GET -Url "$api/actions/runs/$($run.id)/artifacts?per_page=30"
$ipaArt = $arts.artifacts | Where-Object { $_.name -eq 'YiQianPlayer-iOS-IPA' } | Select-Object -First 1
if (-not $ipaArt) { throw '未找到 YiQianPlayer-iOS-IPA 产物，请检查 Actions 日志。' }

$tmp = Join-Path $env:TEMP ('yiqian_ios_artifact_' + $run.id)
if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
$zip = Join-Path $tmp 'artifact.zip'
# GitHub artifact 下载 URL 会 302 跳转到存储节点，用 curl.exe -L 跟随重定向更稳定
& curl.exe -fL --retry 3 -H "Authorization: Bearer $Token" -H 'Accept: application/vnd.github+json' -o $zip "$($ipaArt.archive_download_url)"
if ($LASTEXITCODE -ne 0) { throw "下载 Artifact 失败（curl exit $LASTEXITCODE）" }
Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'unpacked') -Force

$ipa = Get-ChildItem -LiteralPath (Join-Path $tmp 'unpacked') -Filter '*.ipa' -Recurse | Select-Object -First 1
if (-not $ipa) {
    throw '产物中没有 .ipa 文件，请查看 Actions 日志中的 Archive / Package unsigned IPA 步骤。'
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$dest = Join-Path $OutDir 'app_ios_yiqian_v1.0.0.ipa'
Copy-Item -LiteralPath $ipa.FullName -Destination $dest -Force
Write-Host "DONE: $dest ($([math]::Round($ipa.Length / 1MB, 2)) MB)" -ForegroundColor Green
if ($env:IOS_CERTIFICATE_P12 -eq $null) {
    Write-Host '提示：若该 IPA 为未签名包，请用 Sideloadly + 免费 Apple ID 拖入签名安装（7 天有效，可开启自动续签）。' -ForegroundColor Yellow
}
