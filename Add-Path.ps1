param (
    [string]$TargetDir = (Get-Location).Path
)

# OSごとのパス区切り文字とスラッシュの定義
# Windows: ';' と '\' / Linux・Mac: ':' と '/'
$pathSeparator = [IO.Path]::PathSeparator
$dirSeparator  = [IO.Path]::DirectorySeparatorChar

# パスの末尾のスラッシュを削除して統一（重複チェックの精度向上）
$TargetDir = $TargetDir.TrimEnd($dirSeparator)
if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    $TargetDir = $dirSeparator.ToString()
}

# 指定されたパスが存在するか確認
if (-not (Test-Path -LiteralPath $TargetDir -PathType Container)) {
    Write-Error "指定されたディレクトリが存在しません: $TargetDir"
    exit
}

# --- Windows の場合の処理 ---
if ($IsWindows) {
    $registryPath = "HKCU:\Environment"
    $oldPath = (Get-ItemProperty -Path $registryPath).Path
    $pathArray = ($oldPath -split $pathSeparator).TrimEnd('\')

    if ($pathArray -contains $TargetDir) {
        Write-Host "既に追加されています (Windowsレジストリ): $TargetDir" -ForegroundColor Yellow
    } else {
        $newPath = [string]::IsNullOrEmpty($oldPath) ? $TargetDir : "$oldPath$pathSeparator$TargetDir"
        Set-ItemProperty -Path $registryPath -Name "Path" -Value $newPath
        Write-Host "WindowsレジストリのPATHに追加しました: $TargetDir" -ForegroundColor Green
    }
}
# --- Linux / macOS の場合の処理 ---
elseif ($IsLinux -or $IsMacOS) {
    # 現在のセッションのPATH配列を取得（空要素・末尾スラッシュを除外）
    $currentPaths = ($env:PATH -split $pathSeparator) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        ForEach-Object { $_.TrimEnd($dirSeparator) }

    if ($currentPaths -contains $TargetDir) {
        Write-Host "既に追加されています (現在のPATH): $TargetDir" -ForegroundColor Yellow
    } else {
        # PowerShellのプロファイルファイルが存在しない場合は作成
        if (-not (Test-Path -LiteralPath $PROFILE)) {
            New-Item -ItemType File -Path $PROFILE -Force | Out-Null
            Write-Host "プロファイルファイルを作成しました: $PROFILE" -ForegroundColor Cyan
        }

        # シングルクォート内をエスケープして起動時に評価される記述を作成
        $escapedTargetDir = $TargetDir -replace "'", "''"
        $profileLine = "`$env:PATH += '$pathSeparator$escapedTargetDir'"

        # 既存内容を行単位で読み込み、重複と末尾改行不足を防ぐ
        $existingLines = @(Get-Content -LiteralPath $PROFILE -ErrorAction SilentlyContinue)
        if ($existingLines -contains $profileLine) {
            Write-Host "プロファイルには既に記述が存在します。" -ForegroundColor Yellow
        } else {
            # 既存ファイルがあり末尾が改行でない場合、先に改行を入れて連結を防止
            if ((Test-Path -LiteralPath $PROFILE) -and ((Get-Item -LiteralPath $PROFILE).Length -gt 0)) {
                $rawBytes = [IO.File]::ReadAllBytes($PROFILE)
                if ($rawBytes[-1] -ne 10 -and $rawBytes[-1] -ne 13) {
                    [IO.File]::AppendAllBytes($PROFILE, [byte[]]@(10))
                }
            }

            Add-Content -LiteralPath $PROFILE -Value $profileLine
            # 現在のセッションにも即時反映
            $env:PATH = "$($env:PATH.TrimEnd($pathSeparator))$pathSeparator$TargetDir"
            Write-Host "PowerShellプロファイルにPATHを追加しました: $TargetDir" -ForegroundColor Green
            Write-Host "（次回のPowerShell起動時にも自動で有効になります）" -ForegroundColor Gray
        }
    }
}