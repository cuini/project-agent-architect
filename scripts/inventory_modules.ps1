param(
    [Parameter(Mandatory = $true)][string]$Root
)

# Project Agent Architect - read-only module inventory
# Scans docs/ directories, docs/README.md module tables and AGENTS.md module index tables.
# Outputs JSON. Never writes files.

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
    @{ error = "Root not found: $Root" } | ConvertTo-Json -Depth 4
    exit 2
}

$rootFull = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\', '/')
$skipDirs = @('node_modules', 'vendor', '.git', '.svn', '.hg', 'backups', 'backup', 'test_runs', 'runs', 'uploads', 'uploadfile', 'cache', 'logs', 'dist', 'build', 'target', '__pycache__', 'venv', '.venv')

function Find-DocsRoots {
    param([string]$Start, [int]$MaxDepth = 3)
    $res = New-Object System.Collections.Generic.List[string]
    $queue = New-Object System.Collections.Generic.Queue[object]
    $queue.Enqueue(@($Start, 0))
    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        $dir = [string]$item[0]
        $d = [int]$item[1]
        if ($d -gt 0 -and ([System.IO.Path]::GetFileName($dir) -eq 'docs')) {
            $res.Add($dir)
            continue
        }
        if ($d -ge $MaxDepth) { continue }
        try {
            foreach ($sub in [System.IO.Directory]::GetDirectories($dir)) {
                $n = [System.IO.Path]::GetFileName($sub)
                if ($n.StartsWith('.')) { continue }
                if ($skipDirs -contains $n.ToLowerInvariant()) { continue }
                $queue.Enqueue(@($sub, ($d + 1)))
            }
        } catch { }
    }
    return $res
}

$docsRoots = Find-DocsRoots -Start $rootFull -MaxDepth 3
$docsInfo = @()
foreach ($dr in $docsRoots) {
    $relDocs = $dr.Substring($rootFull.Length).TrimStart('\', '/').Replace('\', '/')
    $modules = @()
    try {
        foreach ($sub in (Get-ChildItem -LiteralPath $dr -Directory -ErrorAction SilentlyContinue)) {
            $files = @(Get-ChildItem -LiteralPath $sub.FullName -File -Filter '*.md' -ErrorAction SilentlyContinue)
            $modules += [pscustomobject]@{
                name      = $sub.Name
                mdCount   = $files.Count
                mdFiles   = @($files | Sort-Object Name | ForEach-Object { $_.Name })
            }
        }
    } catch { }
    $readme = Join-Path $dr 'README.md'
    $docsInfo += [pscustomobject]@{
        docsRoot = $relDocs
        readme   = if (Test-Path -LiteralPath $readme) { $true } else { $false }
        modules  = @($modules | Sort-Object name)
    }
}

$agentTables = @()
$agentFiles = New-Object System.Collections.Generic.List[string]
foreach ($name in @('AGENTS.md', 'CLAUDE.md')) {
    $p = Join-Path $rootFull $name
    if (Test-Path -LiteralPath $p -PathType Leaf) { $agentFiles.Add($p) }
}
try {
    foreach ($sub in (Get-ChildItem -LiteralPath $rootFull -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($sub.Name.StartsWith('.') -or ($skipDirs -contains $sub.Name.ToLowerInvariant())) { continue }
        foreach ($name in @('AGENTS.md', 'CLAUDE.md')) {
            $p = Join-Path $sub.FullName $name
            if (Test-Path -LiteralPath $p -PathType Leaf) { $agentFiles.Add($p) }
        }
    }
} catch { }

foreach ($af in ($agentFiles | Select-Object -Unique)) {
    $rows = @()
    $inSection = $false
    $lineNo = 0
    foreach ($ln in (Get-Content -LiteralPath $af -TotalCount 500 -ErrorAction SilentlyContinue)) {
        $lineNo++
        $s = ([string]$ln).Trim()
        if ($s -match '^#{1,4}\s+.*(模块|模块文档索引|模块索引|module)') { $inSection = $true; continue }
        if ($inSection -and $s -match '^#{1,4}\s+' -and $s -notmatch '模块') { $inSection = $false }
        if ($s.StartsWith('|') -and ($inSection -or $s -match 'docs[/\\]')) {
            if ($s -match '^\|\s*[-: ]+\|' -or $s -match '^\|\s*模块\s*\|') { continue }
            $cells = @($s.Trim('|').Split('|') | ForEach-Object { $_.Trim() })
            if ($cells.Count -ge 3 -and ($cells -join ' ') -match '(docs[/\\]|模块|功能|module)') {
                $rows += [pscustomobject]@{ line = $lineNo; cells = $cells }
            }
        }
    }
    if ($rows.Count -gt 0) {
        $agentTables += [pscustomobject]@{
            file  = $af.Substring($rootFull.Length).TrimStart('\', '/').Replace('\', '/')
            rows  = @($rows)
        }
    }
}

[pscustomobject]@{
    root       = $rootFull
    generatedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    docsRoots  = @($docsInfo)
    agentTables = @($agentTables)
} | ConvertTo-Json -Depth 8

# Source: CClog · Project Agent Architect
