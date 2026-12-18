# 只读预检模板：TEST -> PROD 差异 + 风险清单
# 用法：复制到 <WS>\.<agent>\scripts\sync_precheck.ps1 后按项目实际修改参数/排除项。
# 只读：不写文件、不改库、不动 git；执行同步仍需用户单独回复口令。
param(
    [Parameter(Mandatory = $true)][string]$TestRoot,
    [Parameter(Mandatory = $true)][string]$ProdRoot,
    [string[]]$CodeExt = @('.php', '.js', '.css', '.html', '.htm', '.md', '.py', '.ts'),
    [string[]]$EnvLocalFiles = @('.env', 'config.php', 'docs\env_agents.md', 'environments.md'),
    [string[]]$TestOnlyFiles = @('docs\env_agents.md'),
    [string[]]$SkipDirs = @('.git', '.idea', '.vscode', 'node_modules', 'vendor', 'backups', 'uploads', 'uploadfile', 'runtime', 'cache', 'logs'),
    [string[]]$SkipExt = @('.sql', '.bak', '.tmp', '.log', '.zip', '.rar', '.7z'),
    [string]$EnvValuePattern = '(?i)DBName|DB_NAME|DATABASE_URL|APP_ENV|BASE_URL|WWW_ROOT|DOMAIN|HOST|localhost'
)
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

if (-not (Test-Path -LiteralPath $TestRoot -PathType Container)) { Write-Output "!! TEST 路径不存在: $TestRoot"; exit 2 }
if (-not (Test-Path -LiteralPath $ProdRoot -PathType Container)) { Write-Output "!! PROD 路径不存在: $ProdRoot"; exit 2 }
$TestRoot = (Resolve-Path -LiteralPath $TestRoot).Path.TrimEnd('\', '/')
$ProdRoot = (Resolve-Path -LiteralPath $ProdRoot).Path.TrimEnd('\', '/')
if ($TestRoot -eq $ProdRoot) { Write-Output "!! TEST 与 PROD 是同一路径，中止"; exit 2 }

function Get-FileMap {
    param([string]$Root)
    $map = @{}
    $queue = New-Object System.Collections.Generic.Queue[object]
    $queue.Enqueue($Root)
    while ($queue.Count -gt 0) {
        $dir = $queue.Dequeue()
        try {
            foreach ($f in [System.IO.Directory]::GetFiles($dir)) {
                $fi = Get-Item -LiteralPath $f -ErrorAction SilentlyContinue
                if (-not $fi) { continue }
                if ($CodeExt -notcontains $fi.Extension.ToLowerInvariant()) { continue }
                if ($SkipExt -contains $fi.Extension.ToLowerInvariant()) { continue }
                $rel = $f.Substring($Root.Length).TrimStart('\', '/')
                if ($EnvLocalFiles -contains $rel.ToLowerInvariant()) { continue }
                $map[$rel] = [pscustomobject]@{ Rel = $rel; Len = $fi.Length; Mt = $fi.LastWriteTime; Md5 = (Get-FileHash -LiteralPath $f -Algorithm MD5).Hash }
            }
            foreach ($sub in [System.IO.Directory]::GetDirectories($dir)) {
                $n = [System.IO.Path]::GetFileName($sub).ToLowerInvariant()
                if ($n.StartsWith('.') -or ($SkipDirs -contains $n)) { continue }
                $queue.Enqueue($sub)
            }
        } catch { }
    }
    return $map
}

function Get-DbName {
    param([string]$Root)
    foreach ($rel in @('config.php', '.env', 'config\database.php', 'config/config.php')) {
        $p = Join-Path $Root $rel
        if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { continue }
        $ln = Select-String -LiteralPath $p -Pattern '(DBName|DB_NAME|DB_DATABASE|database)' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ln) {
            $m = [regex]::Match($ln.Line, '(?i)(DBName|DB_NAME|DB_DATABASE|database)\s*["'']?\s*[,:=]\s*["'']?([A-Za-z0-9_\.\-]+)')
            if ($m.Success) { return $m.Groups[2].Value }
        }
    }
    return '(未识别)'
}

function Diff-OnlyEnvValues {
    param([string]$A, [string]$B)
    $d = & git diff --no-index -U0 -- $A $B 2>$null
    if ($LASTEXITCODE -notin 0, 1) { return $false }
    $chg = @($d | Where-Object { $_ -match '^[+-]' -and $_ -notmatch '^[+-][+-][+-]' })
    if ($chg.Count -eq 0) { return $false }
    return (@($chg | Where-Object { $_ -notmatch $EnvValuePattern }).Count -eq 0)
}

Write-Output "## 1. 环境识别"
$tdb = Get-DbName $TestRoot; $pdb = Get-DbName $ProdRoot
Write-Output ("TEST: {0}  (DB={1})" -f $TestRoot, $tdb)
Write-Output ("PROD: {0}  (DB={1})" -f $ProdRoot, $pdb)
if ($tdb -eq $pdb) { Write-Output "!! 两环境库名相同，疑似锚点/配置错乱 → 阻止同步" }
foreach ($f in $TestOnlyFiles) {
    if (Test-Path -LiteralPath (Join-Path $ProdRoot $f)) {
        Write-Output ("!! PROD 存在 TEST 专属文件 {0}（可能误复制，需确认/清理）" -f $f)
    }
}

$tm = Get-FileMap $TestRoot
$pm = Get-FileMap $ProdRoot
$sync = @(); $env = @(); $prodLead = @(); $new = @(); $manual = @(); $missingInTest = @()
foreach ($k in $tm.Keys) {
    if (-not $pm.ContainsKey($k)) { $new += $k; continue }
    if ($tm[$k].Md5 -eq $pm[$k].Md5) { continue }
    if (Diff-OnlyEnvValues (Join-Path $TestRoot $k) (Join-Path $ProdRoot $k)) { $env += $k; continue }
    if ($tm[$k].Mt -gt $pm[$k].Mt) { $sync += $k }
    elseif ($tm[$k].Mt -lt $pm[$k].Mt) { $prodLead += $k }
    else { $manual += $k }
}
foreach ($k in $pm.Keys) { if (-not $tm.ContainsKey($k)) { $missingInTest += $k } }

function Show-List($title, $list, $map, $otherMap) {
    Write-Output ""
    Write-Output ("--- {0} ({1}) ---" -f $title, $list.Count)
    foreach ($f in ($list | Sort-Object)) {
        $a = $map[$f]
        $b = if ($otherMap.ContainsKey($f)) { $otherMap[$f] } else { $null }
        $bl = if ($b) { $b.Len } else { 0 }
        $bd = if ($b) { $b.Mt.ToString('MM-dd HH:mm') } else { '-' }
        Write-Output ("  {0,-50} TEST {1,8} ({2}) / PROD {3,8} ({4})" -f $f, $a.Len, $a.Mt.ToString('MM-dd HH:mm'), $bl, $bd)
    }
}

Write-Output ""
Write-Output ("## 2. 分类：SYNC {0} / ENV {1} / PROD-LEAD {2} / NEW {3} / MANUAL {4} / PROD-ONLY {5}" -f $sync.Count, $env.Count, $prodLead.Count, $new.Count, $manual.Count, $missingInTest.Count)
Show-List 'SYNC（TEST 更新，可同步）' $sync $tm $pm
Show-List 'ENV（仅环境值差异，保留 PROD）' $env $tm $pm
Show-List 'PROD-LEAD（PROD 更新，禁止覆盖）' $prodLead $tm $pm
Show-List 'NEW（PROD 缺，需点名）' $new $tm $pm
Show-List 'MANUAL（mtime 相同，人工确认）' $manual $tm $pm
Show-List 'PROD-ONLY（测试缺，不自动删除）' $missingInTest $pm $tm

Write-Output ""
Write-Output "## 3. 结论"
Write-Output ("可同步 {0} 个；保留 PROD {1} 个（ENV {2} + PROD-LEAD {3}）；需点名 {4} 个；人工确认 {5} 个。" -f $sync.Count, ($env.Count + $prodLead.Count), $env.Count, $prodLead.Count, $new.Count, $manual.Count)
Write-Output "只读预检结束，未修改任何文件。确认同步请由用户单独回复约定的执行口令。"

# Source: CClog · Project Agent Architect
