param(
    [Parameter(Mandatory = $true)][string]$Root,
    [string]$ProdRoot = "",
    [int]$MaxDepth = 3
)

# Project Agent Architect - read-only environment detector
# Outputs JSON. Never writes files. Never prints secrets (lines with pass/secret/token are skipped).

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
    @{ error = "Root not found: $Root"; verdict = "ERROR" } | ConvertTo-Json -Depth 4
    exit 2
}

$rootFull = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\', '/')
$skipDirs = @(
    'node_modules', 'vendor', '.git', '.svn', '.hg', 'backups', 'backup', 'test_runs',
    'runs', 'uploads', 'uploadfile', 'cache', 'logs', 'log', 'dist', 'build', 'target',
    '__pycache__', 'venv', '.venv', '.idea', '.vscode', 'pics', 'screenshots', 'agent_shared'
)
$configNameRegex = '^(config(\.[\w-]+)?\.(php|json|ya?ml|ini|py|js|ts)|\.env(\..+)?|settings\.(py|json|ya?ml)|appsettings(\..+)?\.json|application(-[^.]+)?\.(ya?ml|yaml|properties)|docker-compose(\..+)?\.ya?ml|package\.json|composer\.json|web\.config)$'
$anchorNameRegex = '^(ENVIRONMENTS\.md|env_agents\.md|\.env\.(test|prod|production|staging|dev)|config\.(test|prod|production|staging|dev)\.[\w.]+)$'
$syncNameRegex = '(?i)(sync|deploy|publish|release).*\.(ps1|sh|bat|cmd|py|js|mjs)$'
$interestRegex = '(?i)\b(DBName|DB_NAME|DB_DATABASE|DATABASE|DATABASE_URL|DB_HOST|APP_ENV|NODE_ENV|ENVIRONMENT|WWW_ROOT|APP_URL|BASE_URL|SERVER_NAME|DOCUMENT_ROOT)\b'
$secretRegex = '(?i)(pass(word)?|pwd|secret|token|api[_-]?key|credential|auth[_-]?key)'
$envRegex = '(?i)(测试环境|正式环境|生产环境|测试站|正式站|TEST|PROD|production|staging|uat)'

function Walk-Files {
    param([string]$Start, [int]$Depth, [string]$NameRegex, [int]$Limit = 300)
    $result = New-Object System.Collections.Generic.List[object]
    $queue = New-Object System.Collections.Generic.Queue[object]
    $queue.Enqueue(@($Start, 0))
    while ($queue.Count -gt 0 -and $result.Count -lt $Limit) {
        $item = $queue.Dequeue()
        $dir = [string]$item[0]
        $d = [int]$item[1]
        try {
            $files = [System.IO.Directory]::GetFiles($dir)
            foreach ($f in $files) {
                if ($NameRegex -eq "" -or ([System.IO.Path]::GetFileName($f) -match $NameRegex)) {
                    $result.Add([pscustomobject]@{ Full = $f; Rel = $f.Substring($rootFull.Length).TrimStart('\', '/'); Depth = $d })
                    if ($result.Count -ge $Limit) { break }
                }
            }
            if ($d -lt $Depth) {
                foreach ($sub in [System.IO.Directory]::GetDirectories($dir)) {
                    $n = [System.IO.Path]::GetFileName($sub)
                    if ($n.StartsWith('.')) { continue }
                    if ($skipDirs -contains $n.ToLowerInvariant()) { continue }
                    $queue.Enqueue(@($sub, ($d + 1)))
                }
            }
        } catch { }
    }
    return $result
}

function Get-ValueFromLine {
    param([string]$Line)
    $m = [regex]::Match($Line, '(?i)(DBName|DB_NAME|DB_DATABASE|database)\s*["'']?\s*[,:=]\s*["'']?([A-Za-z0-9_\.\-]+)')
    if ($m.Success) { return $m.Groups[2].Value }
    $m2 = [regex]::Match($Line, '(?i)^\s*(?:export\s+)?(?:DB_NAME|DB_DATABASE|DATABASE)\s*=\s*["'']?([A-Za-z0-9_\.\-]+)')
    if ($m2.Success) { return $m2.Groups[1].Value }
    return $null
}

$projects = @()
try {
    foreach ($d in (Get-ChildItem -LiteralPath $rootFull -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($d.Name.StartsWith('.') -or ($skipDirs -contains $d.Name.ToLowerInvariant())) { continue }
        $projects += $d.Name
    }
} catch { }

$configFiles = Walk-Files -Start $rootFull -Depth $MaxDepth -NameRegex $configNameRegex -Limit 120
$configs = @()
$dbNames = New-Object System.Collections.Generic.List[string]
foreach ($cf in $configFiles) {
    if ((Get-Item -LiteralPath $cf.Full).Length -gt 512KB) { continue }
    $lines = @()
    try { $lines = Get-Content -LiteralPath $cf.Full -TotalCount 200 -ErrorAction SilentlyContinue } catch { }
    $hits = @()
    $keys = @()
    foreach ($ln in $lines) {
        if ($null -eq $ln) { continue }
        $s = ([string]$ln).Trim()
        if ($s.Length -eq 0 -or $s.Length -gt 300) { continue }
        if ($s -match $secretRegex) { continue }
        if ($s -match $interestRegex) {
            $hits += $s
            $v = Get-ValueFromLine $s
            if ($v) {
                if (-not ($dbNames -contains $v)) { $dbNames.Add($v) }
                $keys += $v
            }
            if ($hits.Count -ge 10) { break }
        }
    }
    if ($hits.Count -gt 0) {
        $configs += [pscustomobject]@{
            file       = $cf.Rel.Replace('\', '/')
            values     = @($keys | Select-Object -Unique)
            lines      = @($hits)
        }
    }
}

$anchors = @()
foreach ($a in (Walk-Files -Start $rootFull -Depth ($MaxDepth + 1) -NameRegex $anchorNameRegex -Limit 100)) {
    $relA = $a.Rel.Replace('\', '/')
    # Nested ENVIRONMENTS.md (e.g. inside shared docs) is documentation, not an env anchor.
    if (([System.IO.Path]::GetFileName($a.Full) -ieq 'ENVIRONMENTS.md') -and ($relA -ne 'ENVIRONMENTS.md')) { continue }
    $anchors += $relA
}

$syncHints = @()
foreach ($s in (Walk-Files -Start $rootFull -Depth ($MaxDepth + 1) -NameRegex $syncNameRegex -Limit 100)) {
    $syncHints += $s.Rel.Replace('\', '/')
}
# Also inspect .<agent>\scripts directories (skipped by the walker above).
try {
    foreach ($ad in (Get-ChildItem -LiteralPath $rootFull -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name.StartsWith('.') })) {
        $sd = Join-Path $ad.FullName 'scripts'
        if (Test-Path -LiteralPath $sd -PathType Container) {
            foreach ($f in (Get-ChildItem -LiteralPath $sd -File -ErrorAction SilentlyContinue)) {
                if ($f.Name -match $syncNameRegex) {
                    $syncHints += $f.FullName.Substring($rootFull.Length).TrimStart('\', '/').Replace('\', '/')
                }
            }
        }
    }
} catch { }
$syncHints = @($syncHints | Select-Object -Unique)

$docFiles = @()
foreach ($f in @('AGENTS.md', 'README.md', 'CLAUDE.md', 'ENVIRONMENTS.md')) {
    $p = Join-Path $rootFull $f
    if (Test-Path -LiteralPath $p -PathType Leaf) { $docFiles += $p }
}
try {
    $docs = Join-Path $rootFull 'docs'
    if (Test-Path -LiteralPath $docs -PathType Container) {
        foreach ($f in (Get-ChildItem -LiteralPath $docs -File -ErrorAction SilentlyContinue)) {
            if ($f.Extension -in '.md', '.txt' -and $f.Length -lt 1MB) { $docFiles += $f.FullName }
        }
    }
    foreach ($pdir in (Get-ChildItem -LiteralPath $rootFull -Directory -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.Name.StartsWith('.') })) {
        foreach ($name in @('AGENTS.md', 'docs\env_agents.md')) {
            $pp = Join-Path $pdir.FullName $name
            if (Test-Path -LiteralPath $pp -PathType Leaf) { $docFiles += $pp }
        }
    }
} catch { }

$docMentions = @()
$mentionedPaths = New-Object System.Collections.Generic.List[string]
foreach ($df in ($docFiles | Select-Object -Unique)) {
    try {
        $fl = Get-Item -LiteralPath $df
        if ($fl.Length -gt 1MB) { continue }
        $num = 0
        foreach ($ln in (Get-Content -LiteralPath $df -TotalCount 400 -ErrorAction SilentlyContinue)) {
            $num++
            $s = ([string]$ln).Trim()
            if ($s.Length -lt 6) { continue }
            if ($s -notmatch $envRegex) { continue }
            if ($s -notmatch '(?i)([A-Za-z]:[\\/]|localhost|database|DB|库|环境|路径|目录|测试|正式|生产)') { continue }
            $rel = $df.Substring($rootFull.Length).TrimStart('\', '/').Replace('\', '/')
            if ($docMentions.Count -lt 40) {
                $docMentions += [pscustomobject]@{ file = $rel; line = $num; text = $(if ($s.Length -gt 180) { $s.Substring(0, 180) + '…' } else { $s }) }
            }
            foreach ($m in [regex]::Matches($s, '[A-Za-z]:[\\/][^\s"''|,，。；;<>]+')) {
                $cand = $m.Value.TrimEnd('\', '/', '）', ')')
                if (($cand.Length -ge 4) -and ($cand.Length -le 120) -and -not ($mentionedPaths -contains $cand)) { $mentionedPaths.Add($cand) }
            }
        }
    } catch { }
}

$prodProvided = $false
$prodExists = $false
if ($ProdRoot -and $ProdRoot.Trim().Length -gt 0) {
    $prodProvided = $true
    $prodExists = Test-Path -LiteralPath $ProdRoot -PathType Container
}

$allEvidence = (@($anchors) + @($docMentions | ForEach-Object { $_.text }) + @($syncHints) + @($configs | ForEach-Object { $_.file + ' ' + ($_.values -join ',') })) -join "`n"
$hasTest = $allEvidence -match '(?i)(测试环境|测试站|\bTEST\b|testing)'
$hasProd = $allEvidence -match '(?i)(正式环境|生产环境|正式站|\bPROD\b|production)'
$uniqueDbs = @($dbNames | Select-Object -Unique)

$dual = $false
$reasons = @()
if ($uniqueDbs.Count -ge 2) { $dual = $true; $reasons += "发现多个数据库名: $($uniqueDbs -join ', ')" }
if ($anchors.Count -gt 0 -and ($hasTest -or $hasProd)) { $dual = $true; $reasons += "发现环境锚点文件: $($anchors -join ', ')" }
if ($syncHints.Count -gt 0 -and ($hasTest -or $hasProd)) { $dual = $true; $reasons += "发现同步/部署脚本: $($syncHints -join ', ')" }
if ($prodProvided -and $prodExists) { $dual = $true; $reasons += "用户提供了正式环境路径: $ProdRoot" }
if ($hasTest -and $hasProd -and $docMentions.Count -gt 0) { $dual = $true; $reasons += "文档同时提到测试与正式环境" }

$verdict = if ($dual) { 'DUAL_ENV' } else { 'UNDETERMINED' }
$question = if ($dual) { $null } else { '这个项目是否有测试和正式两套环境？（有 / 没有 / 暂不确定；不回答默认按没有处理）' }

[pscustomobject]@{
    root              = $rootFull
    generatedAt       = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    projects          = @($projects)
    anchors           = @($anchors)
    configs           = @($configs)
    dbNames           = @($uniqueDbs)
    syncHints         = @($syncHints)
    docMentions       = @($docMentions)
    mentionedPaths    = @($mentionedPaths)
    prodRootProvided  = $prodProvided
    prodRootExists    = $prodExists
    hasTestEvidence   = $hasTest
    hasProdEvidence   = $hasProd
    verdict           = $verdict
    reasons           = @($reasons)
    question          = $question
    defaultIfNoAnswer = 'SINGLE_ENV'
} | ConvertTo-Json -Depth 8

# Source: CClog · Project Agent Architect
