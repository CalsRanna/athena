# 可选：配置 WINDOWS_CERTIFICATE（base64 pfx）与密码后为 exe 签名；未配置时跳过。
$ErrorActionPreference = "Stop"
if (-not $env:WINDOWS_CERTIFICATE) {
  Write-Host "WINDOWS_CERTIFICATE not configured; skipping Windows signing"
  exit 0
}
$signtool = Get-Command signtool.exe -ErrorAction SilentlyContinue
if (-not $signtool) {
  Write-Host "signtool.exe not found; skipping Windows signing"
  exit 0
}
$pfx = Join-Path $env:RUNNER_TEMP "athena.pfx"
[IO.File]::WriteAllBytes($pfx, [Convert]::FromBase64String($env:WINDOWS_CERTIFICATE))
$exe = Get-ChildItem "apps/desktop/build/windows/x64/runner/Release" -Filter "*.exe" | Select-Object -First 1
if (-not $exe) {
  Write-Host "No exe found"
  exit 1
}
& $signtool.Source sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /f $pfx /p $env:WINDOWS_CERTIFICATE_PASSWORD $exe.FullName
