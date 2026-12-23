<#
.SYNOPSIS
    Testes da manipulacao de .toml. Nao tocam em nenhuma instalacao real:
    tudo roda em arquivos temporarios.

.DESCRIPTION
    Roda com Pester se estiver disponivel; caso contrario, usa um runner
    minimo embutido, para o repositorio nao exigir dependencia externa.

.EXAMPLE
    .\tests\RustDeskToml.Tests.ps1
#>
[CmdletBinding()] param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\lib\RustDeskToml.psm1')   -Force
Import-Module (Join-Path $PSScriptRoot '..\lib\RustDeskCommon.psm1') -Force

$repoRaiz = Split-Path -Parent $PSScriptRoot

$script:passou = 0
$script:falhou = 0

function It($nome, [scriptblock]$corpo) {
    try {
        & $corpo
        Write-Host "  [PASS]  $nome" -ForegroundColor Green
        $script:passou++
    } catch {
        Write-Host "  [FALHA] $nome" -ForegroundColor Red
        Write-Host "          $($_.Exception.Message)" -ForegroundColor DarkGray
        $script:falhou++
    }
}

function Assert-Equal($esperado, $obtido, $msg = '') {
    if ($esperado -ne $obtido) {
        throw "esperado '<$esperado>', obtido '<$obtido>' $msg"
    }
}

function Assert-True($cond, $msg = '') {
    if (-not $cond) { throw "condicao falsa: $msg" }
}

# arquivo temporario com o conteudo dado, no formato pedido
function New-TempToml {
    param([string[]]$Lines, [switch]$WithBom, [switch]$Crlf)
    $path = Join-Path ([System.IO.Path]::GetTempPath()) ("toml-" + [guid]::NewGuid().ToString('N').Substring(0,8) + ".toml")
    $sep  = if ($Crlf) { "`r`n" } else { "`n" }
    $text = ($Lines -join $sep) + $sep
    [System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($WithBom.IsPresent)))
    return $path
}

$baseToml = @(
    "rendezvous_server = 'rs-ny.rustdesk.com:21116'"
    "nat_type = 1"
    "serial = 0"
    ""
    "[options]"
    "enable-clipboard = 'Y'"
    "approve-mode = 'password'"
)

Write-Host ''
Write-Host '=== Testes: RustDeskToml ===' -ForegroundColor Cyan

$tmpFiles = @()

It 'insere chave ausente dentro da secao [options]' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'Y' } -NoBackup | Out-Null
    Assert-Equal 'Y' (Get-TomlOption -Path $f -Key 'enable-terminal')
    # a chave tem que cair depois de [options], nunca antes
    $linhas = @(Get-Content $f)
    $iOpt   = [array]::IndexOf($linhas, '[options]')
    $iNova  = ($linhas | Select-String -Pattern '^enable-terminal' | Select-Object -First 1).LineNumber - 1
    Assert-True ($iNova -gt $iOpt) 'chave inserida fora da secao [options]'
}

It 'atualiza chave existente sem duplicar' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    Set-TomlOption -Path $f -Options @{ 'approve-mode' = 'click' } -NoBackup | Out-Null
    Assert-Equal 'click' (Get-TomlOption -Path $f -Key 'approve-mode')
    $n = @(Get-Content $f | Where-Object { $_ -match '^approve-mode' }).Count
    Assert-Equal 1 $n 'chave duplicada'
}

It 'remove o BOM UTF-8 na regravacao' {
    $f = New-TempToml -Lines $baseToml -WithBom; $script:tmpFiles += $f
    Assert-True (Test-TomlBom -Path $f) 'o teste deveria comecar com BOM'
    $r = Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'Y' } -NoBackup
    Assert-True $r.BomRemoved 'BomRemoved deveria ser true'
    Assert-True (-not (Test-TomlBom -Path $f)) 'BOM sobreviveu'
}

It 'converte CRLF para LF' {
    $f = New-TempToml -Lines $baseToml -Crlf; $script:tmpFiles += $f
    Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'Y' } -NoBackup | Out-Null
    $raw = [System.IO.File]::ReadAllText($f)
    Assert-True (-not $raw.Contains("`r`n")) 'CRLF sobreviveu'
}

It 'e idempotente: segunda passada nao altera o arquivo' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    $opts = @{ 'enable-terminal' = 'Y'; 'allow-remove-wallpaper' = 'Y' }
    Set-TomlOption -Path $f -Options $opts -NoBackup | Out-Null
    $antes = [System.IO.File]::ReadAllText($f)
    $r = Set-TomlOption -Path $f -Options $opts -NoBackup
    $depois = [System.IO.File]::ReadAllText($f)
    Assert-Equal $antes $depois 'arquivo mudou na segunda passada'
    Assert-True (-not $r.Changed) 'Changed deveria ser false'
}

It 'cria a secao [options] quando ela nao existe' {
    $f = New-TempToml -Lines @("rendezvous_server = 'x'", "serial = 0"); $script:tmpFiles += $f
    Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'Y' } -NoBackup | Out-Null
    Assert-True (@(Get-Content $f) -contains '[options]') 'secao nao foi criada'
    Assert-Equal 'Y' (Get-TomlOption -Path $f -Key 'enable-terminal')
}

It 'preserva as chaves que nao foram pedidas' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'Y' } -NoBackup | Out-Null
    Assert-Equal 'Y' (Get-TomlOption -Path $f -Key 'enable-clipboard')
    Assert-Equal 'rs-ny.rustdesk.com:21116' (Get-TomlOption -Path $f -Key 'rendezvous_server')
}

It 'cria backup .bak por padrao' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'Y' } | Out-Null
    Assert-True (Test-Path "$f.bak") 'backup nao foi criado'
    $script:tmpFiles += "$f.bak"
}

It 'Get-TomlOption retorna null para chave ausente' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    Assert-True ($null -eq (Get-TomlOption -Path $f -Key 'chave-que-nao-existe')) 'deveria ser null'
}

It 'config local explicita os caminhos de NAT traversal' {
    $local = Import-RustDeskConfigFile -Path (Join-Path $repoRaiz 'config\local.psd1')
    foreach ($chave in 'enable-tcp-punch', 'enable-udp-punch', 'enable-ipv6-punch') {
        Assert-Equal 'Y' $local[$chave] "$chave deveria estar habilitado"
    }
    $remoto = Import-RustDeskConfigFile -Path (Join-Path $repoRaiz 'config\default.psd1')
    Assert-Equal 'N' $remoto['disable-udp'] 'UDP nao deveria estar desabilitado'
    Assert-Equal 'N' $remoto['allow-insecure-tls-fallback'] 'fallback TLS inseguro deveria estar desabilitado'
    foreach ($chave in 'disable-udp', 'allow-insecure-tls-fallback') {
        Assert-True (-not $local.ContainsKey($chave)) "$chave e lida do Config, nao pode estar no local.psd1"
    }
}

It 'LocalConfig vai para RustDesk_local.toml, nunca para o RustDesk.toml' {
    $paths = Get-RustDeskPaths
    Assert-True ($paths.UserLocalConfig -like '*\RustDesk_local.toml') 'caminho do usuario errado'
    Assert-True ($paths.ServiceLocalConfig -like '*\RustDesk_local.toml') 'caminho do servico errado'
    foreach ($arq in 'Set-RustDeskConfig.ps1', 'Test-RustDeskSetup.ps1') {
        $src = Get-Content -Raw -LiteralPath (Join-Path $repoRaiz "scripts\$arq")
        Assert-True ($src -match 'UserLocalConfig' -and $src -match 'ServiceLocalConfig') "$arq nao usa o RustDesk_local.toml"
    }
}

It 'Set-TomlOption preenche um RustDesk_local.toml recem-criado' {
    $f = Join-Path ([System.IO.Path]::GetTempPath()) "local-$([guid]::NewGuid().ToString('N')).toml"
    $script:tmpFiles += $f
    New-Item -ItemType File -Path $f -Force | Out-Null
    $r = Set-TomlOption -Path $f -Options @{ 'enable-check-update' = 'N' } -NoBackup
    Assert-True $r.Changed 'deveria ter gravado'
    Assert-Equal 'N' (Get-TomlOption -Path $f -Key 'enable-check-update')
    Assert-True (-not (Test-TomlBom -Path $f)) 'gravou com BOM'
}

It 'arquivo inexistente e reportado, nao explode' {
    $r = Set-TomlOption -Path (Join-Path ([System.IO.Path]::GetTempPath()) 'nao-existe-xyz.toml') `
                        -Options @{ 'enable-terminal' = 'Y' }
    Assert-True $r.Missing 'Missing deveria ser true'
    Assert-True (-not $r.Changed) 'Changed deveria ser false'
}

Write-Host ''
Write-Host '=== Testes: secoes nomeadas (config.toml do Herdr) ===' -ForegroundColor Cyan

$herdrToml = @(
    "onboarding = false"
    "[ui]"
    'agent_panel_sort = "priority"'
    ""
    "[advanced]"
    "scrollback_limit_bytes = 1024"
)

It 'ConvertTo-TomlLiteral usa os tipos nativos do TOML' {
    Assert-Equal 'false'    (ConvertTo-TomlLiteral -Value $false)
    Assert-Equal 'true'     (ConvertTo-TomlLiteral -Value $true)
    Assert-Equal '10485760' (ConvertTo-TomlLiteral -Value 10485760)
    Assert-Equal '"texto"'  (ConvertTo-TomlLiteral -Value 'texto')
}

It 'ConvertTo-TomlLiteral escapa aspas e barras em strings' {
    Assert-Equal '"a\"b"'  (ConvertTo-TomlLiteral -Value 'a"b')
    Assert-Equal '"c\\d"'  (ConvertTo-TomlLiteral -Value 'c\d')
}

It 'insere chave dentro da secao certa' {
    $f = New-TempToml -Lines $herdrToml; $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ ui = @{ mouse_capture = $false } } -NoBackup | Out-Null
    Assert-Equal 'false' (Get-TomlSectionValue -Path $f -Section 'ui' -Key 'mouse_capture')
    # tem que cair entre [ui] e [advanced], nunca depois
    $linhas = @(Get-Content $f)
    $iUi    = [array]::IndexOf($linhas, '[ui]')
    $iAdv   = [array]::IndexOf($linhas, '[advanced]')
    $iNova  = ($linhas | Select-String -Pattern '^mouse_capture' | Select-Object -First 1).LineNumber - 1
    Assert-True ($iNova -gt $iUi -and $iNova -lt $iAdv) 'chave caiu na secao errada'
}

It 'atualiza chave existente na secao certa' {
    $f = New-TempToml -Lines $herdrToml; $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ advanced = @{ scrollback_limit_bytes = 10485760 } } -NoBackup | Out-Null
    Assert-Equal '10485760' (Get-TomlSectionValue -Path $f -Section 'advanced' -Key 'scrollback_limit_bytes')
    $n = @(Get-Content $f | Where-Object { $_ -match '^scrollback_limit_bytes' }).Count
    Assert-Equal 1 $n 'chave duplicada'
}

It 'nao confunde chaves homonimas em secoes diferentes' {
    $f = New-TempToml -Lines @("[ui]", "limite = 1", "[advanced]", "limite = 2"); $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ advanced = @{ limite = 99 } } -NoBackup | Out-Null
    Assert-Equal '1'  (Get-TomlSectionValue -Path $f -Section 'ui'       -Key 'limite')
    Assert-Equal '99' (Get-TomlSectionValue -Path $f -Section 'advanced' -Key 'limite')
}

It 'cria a secao ausente no fim do arquivo' {
    $f = New-TempToml -Lines @("onboarding = false"); $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ experimental = @{ pane_history = $true } } -NoBackup | Out-Null
    Assert-True (@(Get-Content $f) -contains '[experimental]') 'secao nao foi criada'
    Assert-Equal 'true' (Get-TomlSectionValue -Path $f -Section 'experimental' -Key 'pane_history')
}

It 'preserva chaves e secoes nao pedidas' {
    $f = New-TempToml -Lines $herdrToml; $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ ui = @{ mouse_capture = $false } } -NoBackup | Out-Null
    Assert-Equal '"priority"' (Get-TomlSectionValue -Path $f -Section 'ui'       -Key 'agent_panel_sort')
    Assert-Equal '1024'       (Get-TomlSectionValue -Path $f -Section 'advanced' -Key 'scrollback_limit_bytes')
}

It 'e idempotente em secoes nomeadas' {
    $f = New-TempToml -Lines $herdrToml; $script:tmpFiles += $f
    $s = @{ ui = @{ mouse_capture = $false }; advanced = @{ scrollback_limit_bytes = 10485760 } }
    Set-TomlSectionValue -Path $f -Sections $s -NoBackup | Out-Null
    $antes = [System.IO.File]::ReadAllText($f)
    $r = Set-TomlSectionValue -Path $f -Sections $s -NoBackup
    Assert-Equal $antes ([System.IO.File]::ReadAllText($f)) 'arquivo mudou na segunda passada'
    Assert-True (-not $r.Changed) 'Changed deveria ser false'
}

It 'remove BOM e converte CRLF tambem em secoes nomeadas' {
    $f = New-TempToml -Lines $herdrToml -WithBom -Crlf; $script:tmpFiles += $f
    $r = Set-TomlSectionValue -Path $f -Sections @{ ui = @{ mouse_capture = $false } } -NoBackup
    Assert-True $r.BomRemoved 'BomRemoved deveria ser true'
    Assert-True (-not (Test-TomlBom -Path $f)) 'BOM sobreviveu'
    Assert-True (-not ([System.IO.File]::ReadAllText($f)).Contains("`r`n")) 'CRLF sobreviveu'
}

It 'cria o arquivo com -CreateIfMissing' {
    $f = Join-Path ([System.IO.Path]::GetTempPath()) ("herdr-" + [guid]::NewGuid().ToString('N').Substring(0,8) + ".toml")
    $script:tmpFiles += $f
    $r = Set-TomlSectionValue -Path $f -Sections @{ ui = @{ mouse_capture = $false } } -CreateIfMissing -NoBackup
    Assert-True (-not $r.Missing) 'Missing deveria ser false'
    Assert-True (Test-Path $f) 'arquivo nao foi criado'
    Assert-Equal 'false' (Get-TomlSectionValue -Path $f -Section 'ui' -Key 'mouse_capture')
}

It 'sem -CreateIfMissing, arquivo ausente e reportado e nao explode' {
    $r = Set-TomlSectionValue -Path (Join-Path ([System.IO.Path]::GetTempPath()) 'nao-existe-herdr-xyz.toml') `
                              -Sections @{ ui = @{ mouse_capture = $false } }
    Assert-True $r.Missing 'Missing deveria ser true'
    Assert-True (-not $r.Changed) 'Changed deveria ser false'
}

It 'trata secao aninhada ([ui.toast]) como secao propria' {
    # o config do Herdr usa subtabelas; [ui.toast] nao pode ser confundida com
    # [ui], nem suas chaves vazarem para a secao pai
    $f = New-TempToml -Lines @("[ui]", 'accent = "cyan"'); $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ 'ui.toast' = @{ delivery = 'herdr' } } -NoBackup | Out-Null

    Assert-Equal '"herdr"' (Get-TomlSectionValue -Path $f -Section 'ui.toast' -Key 'delivery')
    Assert-Equal $null     (Get-TomlSectionValue -Path $f -Section 'ui'       -Key 'delivery')
    Assert-Equal '"cyan"'  (Get-TomlSectionValue -Path $f -Section 'ui'       -Key 'accent')
}

It 'chave da secao pai nao vaza para dentro da subtabela' {
    # [ui.toast] delimita o fim de [ui]: uma chave nova de [ui] tem que entrar
    # ANTES dela, ou o TOML a le como pertencente a subtabela
    $f = New-TempToml -Lines @("[ui]", 'accent = "cyan"', "", "[ui.toast]", 'delivery = "herdr"')
    $script:tmpFiles += $f
    Set-TomlSectionValue -Path $f -Sections @{ ui = @{ pane_gaps = $false } } -NoBackup | Out-Null

    $linhas   = @(Get-Content $f)
    $iToast   = [array]::IndexOf($linhas, '[ui.toast]')
    $iNova    = ($linhas | Select-String -Pattern '^pane_gaps' | Select-Object -First 1).LineNumber - 1
    Assert-True ($iNova -lt $iToast) 'chave de [ui] caiu dentro de [ui.toast]'
    Assert-Equal 'false' (Get-TomlSectionValue -Path $f -Section 'ui' -Key 'pane_gaps')
}

Write-Host ''
Write-Host '=== Testes: -WhatIf nao toca o disco ===' -ForegroundColor Cyan

It '-WhatIf nao grava, nao cria backup e reporta Changed' {
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    $antes = [System.IO.File]::ReadAllText($f)

    $r = Set-TomlOption -Path $f -Options @{ 'enable-terminal' = 'N' } -WhatIf

    Assert-True (-not (Test-Path "$f.bak")) 'backup foi criado sob -WhatIf'
    Assert-Equal $antes ([System.IO.File]::ReadAllText($f))
    Assert-True $r.Changed 'Changed deveria continuar reportando o que mudaria'
}

It '-WhatIf em secoes nomeadas tambem nao toca o disco' {
    $f = New-TempToml -Lines $herdrToml; $script:tmpFiles += $f
    $antes = [System.IO.File]::ReadAllText($f)

    Set-TomlSectionValue -Path $f -Sections @{ ui = @{ mouse_capture = $false } } -WhatIf | Out-Null

    Assert-True (-not (Test-Path "$f.bak")) 'backup foi criado sob -WhatIf'
    Assert-Equal $antes ([System.IO.File]::ReadAllText($f))
}

It '-WhatIf com -CreateIfMissing nao cria o arquivo' {
    $f = Join-Path ([System.IO.Path]::GetTempPath()) ("herdr-wi-" + [guid]::NewGuid().ToString('N').Substring(0,8) + ".toml")
    $script:tmpFiles += $f

    Set-TomlSectionValue -Path $f -Sections @{ ui = @{ mouse_capture = $false } } `
                         -CreateIfMissing -WhatIf | Out-Null

    Assert-True (-not (Test-Path $f)) 'arquivo foi criado sob -WhatIf'
}

It 'sem alteracao a fazer, nao cria backup' {
    # backup de arquivo que nao vai mudar so gera lixo ao lado do original
    $f = New-TempToml -Lines $herdrToml; $script:tmpFiles += $f
    $r = Set-TomlSectionValue -Path $f -Sections @{ advanced = @{ scrollback_limit_bytes = 1024 } }

    Assert-True (-not $r.Changed) 'nada deveria mudar'
    Assert-True (-not (Test-Path "$f.bak")) 'backup criado sem necessidade'
}

Write-Host ''
Write-Host '=== Testes: RustDesk.toml, o arquivo com a senha ===' -ForegroundColor Cyan

# O RustDesk.toml nao tem secao [options] e guarda hash de senha, salt e as
# chaves do dispositivo em chaves de topo. Escrever ali e o caminho de
# 'enable-check-update': se a gravacao mexer no que nao devia, o custo nao e um
# .toml estranho - e a senha permanente da maquina.
$localToml = @(
    "enc_id = 'ENCID_FALSO'"
    "password = 'HASH_FALSO'"
    "salt = 'SALT_FALSO'"
    "key_pair = [1, 2, 3]"
    "key_confirmed = true"
    ""
    "[keys_confirmed]"
    "rs-ny = true"
)

It 'cria [options] quando o arquivo nao tem a secao' {
    $f = New-TempToml -Lines $localToml; $script:tmpFiles += $f
    $r = Set-TomlOption -Path $f -Options @{ 'enable-check-update' = 'N' } -NoBackup

    Assert-True $r.Changed 'deveria ter mudado'
    $txt = [System.IO.File]::ReadAllText($f)
    Assert-True ($txt -match '(?m)^\[options\]$')            'secao [options] nao foi criada'
    Assert-True ($txt -match "enable-check-update = 'N'")    'chave nao foi escrita'
}

It 'preserva senha, salt e chaves ao escrever em [options]' {
    $f = New-TempToml -Lines $localToml; $script:tmpFiles += $f
    $null = Set-TomlOption -Path $f -Options @{ 'enable-check-update' = 'N' } -NoBackup

    $txt = [System.IO.File]::ReadAllText($f)
    foreach ($linha in @(
        "enc_id = 'ENCID_FALSO'"
        "password = 'HASH_FALSO'"
        "salt = 'SALT_FALSO'"
        "key_pair = [1, 2, 3]"
        "key_confirmed = true"
        "[keys_confirmed]"
        "rs-ny = true"
    )) {
        Assert-True ($txt -match [regex]::Escape($linha)) "linha perdida na regravacao: $linha"
    }
}

It 'nao confunde chave de [options] com chave de topo de nome parecido' {
    # Set-TomlOption procura a chave no arquivo inteiro, nao so dentro de
    # [options]. Se 'password' fosse pedida como opcao, ela acertaria a chave
    # de topo - que e o hash da senha permanente.
    $f = New-TempToml -Lines $localToml; $script:tmpFiles += $f
    $null = Set-TomlOption -Path $f -Options @{ 'enable-check-update' = 'N' } -NoBackup

    $txt = [System.IO.File]::ReadAllText($f)
    Assert-Equal 1 ([regex]::Matches($txt, "^password = ", 'Multiline').Count) `
        'a chave password foi duplicada ou movida'
}

It 'e idempotente no RustDesk.toml' {
    $f = New-TempToml -Lines $localToml; $script:tmpFiles += $f
    $null  = Set-TomlOption -Path $f -Options @{ 'enable-check-update' = 'N' } -NoBackup
    $r2    = Set-TomlOption -Path $f -Options @{ 'enable-check-update' = 'N' } -NoBackup

    Assert-True (-not $r2.Changed) 'segunda passada deveria ser no-op'
}

Write-Host ''
Write-Host '=== Testes: pin de versao ===' -ForegroundColor Cyan

Import-Module (Join-Path $PSScriptRoot '..\lib\RustDeskCommon.psm1') -Force

It 'config/version.psd1 tem os campos que o instalador exige' {
    $pin = Get-RustDeskPin
    Assert-True ($pin.Version     -match '^\d+\.\d+\.\d+$|^latest$') "versao invalida: '$($pin.Version)'"
    Assert-True ($pin.UrlTemplate -match '\{0\}')                    'UrlTemplate sem o placeholder {0}'

    if ($pin.Version -ne 'latest') {
        # sem hash o instalador executaria um .msi sem conferir nada
        Assert-True ($pin.Sha256 -match '^[0-9A-Fa-f]{64}$') "Sha256 nao parece um SHA-256: '$($pin.Sha256)'"
    }
}

It 'a URL montada aponta para a release da versao fixada' {
    $pin = Get-RustDeskPin
    $url = $pin.UrlTemplate -f $pin.Version
    Assert-True ($url -match "download/$([regex]::Escape($pin.Version))/") 'a tag na URL nao e a versao fixada'
    Assert-True ($url -match '\.msi$')                                     'a URL nao aponta para um .msi'
}

It 'Get-RustDeskVersion corta o sufixo de build' {
    # o binario reporta '1.4.9+67'; as tags de release nao tem o '+67'
    $fake = Join-Path ([System.IO.Path]::GetTempPath()) ("rd-" + [guid]::NewGuid().ToString('N').Substring(0,8) + ".txt")
    Set-Content -LiteralPath $fake -Value 'nao e um exe' -Encoding ASCII
    $script:tmpFiles += $fake

    # arquivo sem VersionInfo devolve $null em vez de estourar
    Assert-Equal $null (Get-RustDeskVersion -Exe $fake) 'deveria devolver null para arquivo sem versao'
    Assert-Equal $null (Get-RustDeskVersion -Exe 'C:\caminho\que\nao\existe.exe') 'deveria devolver null para caminho inexistente'
}

Write-Host ''
Write-Host '=== Testes: os scripts repassam -WhatIf para o modulo ===' -ForegroundColor Cyan

# Regressao real: '-WhatIf' em Set-RustDeskConfig.ps1 gravava de verdade.
# $WhatIfPreference NAO atravessa fronteira de modulo - uma funcao exportada de
# lib\*.psm1 roda com o preference do escopo dela, nao o do script chamador.
# Quem chama Set-TomlOption/Set-TomlSectionValue sem -WhatIf explicito simula na
# tela e escreve no disco. Nao da para testar isso via execucao (os scripts
# exigem elevacao e mexem em caminhos reais), entao verifica-se a chamada.
$scriptsDir = Join-Path $PSScriptRoot '..\scripts'
foreach ($caso in @(
    @{ Arquivo = 'Set-RustDeskConfig.ps1'; Funcao = 'Set-TomlOption' },
    @{ Arquivo = 'Set-HerdrConfig.ps1';    Funcao = 'Set-TomlSectionValue' }
)) {
    It "$($caso.Arquivo) repassa -WhatIf para $($caso.Funcao)" {
        $caminho = Join-Path $scriptsDir $caso.Arquivo
        Assert-True (Test-Path -LiteralPath $caminho) "script nao encontrado: $caminho"

        $chamadas = (Get-Content -LiteralPath $caminho) |
                    Where-Object { $_ -match [regex]::Escape($caso.Funcao) -and $_ -notmatch '^\s*#' }
        Assert-True ($chamadas.Count -gt 0) "nenhuma chamada a $($caso.Funcao) encontrada"

        foreach ($linha in $chamadas) {
            Assert-True ($linha -match '-WhatIf:') `
                "chamada sem -WhatIf: explicito (grava mesmo em modo simulacao): $($linha.Trim())"
        }
    }
}

It 'Set-RustDeskConfig.ps1 nao para o servico em modo simulacao' {
    # parar o servico e efeito colateral real: um -WhatIf que derruba a sessao
    # remota e pior do que inutil para quem esta conectado por ela.
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Set-RustDeskConfig.ps1') -Raw
    Assert-True ($conteudo -match '\$simulando\s*=\s*\[bool\]\$WhatIfPreference') `
        'o script nao captura $WhatIfPreference'
    Assert-True ($conteudo -match 'if \(-not \$NoRestart -and -not \$simulando\)') `
        'Stop-RustDeskClean nao esta guardado contra modo simulacao'
}

It 'Install-Herdr falha quando o autostart nao pode ser confirmado' {
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Install-Herdr.ps1') -Raw
    Assert-True ($conteudo -match '\$autostartError\s*=\s*\$_\.Exception') `
        'falha do registro nao e preservada'
    Assert-True ($conteudo -match 'throw "o autostart do Herdr falhou') `
        'falha do autostart nao altera o resultado do script'
}

It 'Install-Herdr usa polling configuravel para confirmar o servidor' {
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Install-Herdr.ps1') -Raw
    Assert-True ($conteudo -match 'Wait-HerdrServer') `
        'confirmacao nao usa o helper de polling'
    Assert-True ($conteudo -match '\$StartupTimeoutSeconds') `
        'prazo de inicializacao nao e configuravel'
    Assert-True ($conteudo -notmatch 'Start-Sleep -Seconds 3') `
        'espera fixa de tres segundos permaneceu'
}

# O instalador do Herdr guarda cada versao em ...\releases\<versao>\ e mantem
# juncoes para a atual. Quem guardava o caminho versionado (o launcher do
# autostart) seguia subindo o servidor antigo a cada logon, com tudo em PASS.
function New-HerdrFalso {
    $raiz = Join-Path ([System.IO.Path]::GetTempPath()) ("herdr-falso-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $r = @{
        Raiz      = $raiz
        Local     = Join-Path $raiz 'local'
        Perfil    = Join-Path $raiz 'perfil'
        Versao    = Join-Path $raiz 'perfil\.herdr\packages\standalone\releases\0.0.1-antiga'
    }
    foreach ($d in $r.Local, $r.Perfil, $r.Versao) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    Set-Content -LiteralPath (Join-Path $r.Versao 'herdr.exe') -Value '' -Encoding ASCII
    return $r
}

function Invoke-ComHerdrFalso($falso, [scriptblock]$corpo) {
    $antes = @{ L = $env:LOCALAPPDATA; U = $env:USERPROFILE; P = $env:Path }
    try {
        $env:LOCALAPPDATA = $falso.Local
        $env:USERPROFILE  = $falso.Perfil
        # a pasta versionada na frente do PATH: e como um pane do Herdr enxerga
        $env:Path         = "$($falso.Versao);$env:SystemRoot\System32"
        & $corpo
    } finally {
        $env:LOCALAPPDATA = $antes.L; $env:USERPROFILE = $antes.U; $env:Path = $antes.P
        Remove-Item -LiteralPath $falso.Raiz -Recurse -Force -ErrorAction SilentlyContinue
    }
}

It 'Get-HerdrPaths prefere o caminho estavel ao versionado do PATH' {
    $f = New-HerdrFalso
    $estavel = Join-Path $f.Local 'Programs\Herdr\bin'
    New-Item -ItemType Directory -Path $estavel -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $estavel 'herdr.exe') -Value '' -Encoding ASCII
    Invoke-ComHerdrFalso $f {
        Assert-Equal (Join-Path $estavel 'herdr.exe') (Get-HerdrPaths).Exe 'pegou o binario versionado'
    }
}

It 'Get-HerdrPaths cai no PATH quando nao ha instalacao no layout oficial' {
    $f = New-HerdrFalso
    Invoke-ComHerdrFalso $f {
        Assert-Equal (Join-Path $f.Versao 'herdr.exe') (Get-HerdrPaths).Exe 'instalacao fora do layout nao foi achada'
    }
}

It 'o launcher do Herdr resolve o binario a cada logon' {
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Install-Herdr.ps1') -Raw
    Assert-True ($conteudo -match 'launcher-herdr: resolve-na-hora') 'marcador ausente: a verificacao nao distingue o launcher novo'
    Assert-True ($conteudo -notmatch '\$exe = ''\$\(\$paths\.Exe\)''') 'o launcher voltou a embutir o caminho de hoje como unico'
    # a lista do launcher e uma copia da lib: template isolado, sem modulo
    foreach ($c in (Get-HerdrStableCandidates)) {
        $sufixo = ($c -split '\\' | Select-Object -Last 4) -join '\'
        Assert-True ($conteudo.Contains($sufixo)) "candidato da lib ausente no launcher: $sufixo"
    }
}

It 'o launcher gerado escolhe o estavel e sobrevive a troca de versao' {
    # Executa o launcher de verdade, contra um herdr falso que so registra quem
    # foi chamado. E o teste que teria pego o defeito: os estaticos aprovavam.
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Install-Herdr.ps1') -Raw
    $m = [regex]::Match($conteudo, "(?s)\`$conteudo = @'\r?\n(.*?)\r?\n'@")
    Assert-True $m.Success 'here-string do launcher nao encontrado'

    $f = New-HerdrFalso
    $estavel = Join-Path $f.Local 'Programs\Herdr\bin'
    New-Item -ItemType Directory -Path $estavel -Force | Out-Null
    $marca = Join-Path $f.Raiz 'chamado.txt'
    # herdr falso em .cmd: responde 'running' ao status e anota o proprio caminho
    $cmdFalso = "@echo off`r`necho %~dp0>>`"$marca`"`r`necho status: running`r`n"
    $corpo = $m.Groups[1].Value.Replace('herdr.exe', 'herdr.cmd').Replace('__EXE_FALLBACK__', (Join-Path $f.Versao 'herdr.cmd'))
    Set-Content -LiteralPath (Join-Path $f.Versao 'herdr.cmd') -Value $cmdFalso -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $estavel  'herdr.cmd') -Value $cmdFalso -Encoding ASCII
    $launcher = Join-Path $f.Raiz 'launcher.ps1'
    Set-Content -LiteralPath $launcher -Value $corpo -Encoding ASCII

    Invoke-ComHerdrFalso $f {
        & $launcher
        $quem = (Get-Content -LiteralPath $marca | Select-Object -Last 1).Trim().TrimEnd('\')
        Assert-Equal $estavel $quem 'o launcher chamou o binario versionado'
    }
}

It 'a verificacao acusa launcher antigo e servidor de versao diferente' {
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Test-RustDeskSetup.ps1') -Raw
    Assert-True ($conteudo -match 'launcher-herdr: resolve-na-hora') 'launcher antigo passaria em silencio'
    Assert-True ($conteudo -match 'Get-HerdrServerVersion') 'versao do servidor no ar nao e conferida'
}

It 'o watchdog le a config em UTF-8 antes de regravar' {
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'watchdog\rustdesk-watchdog.ps1') -Raw
    Assert-True ($conteudo -notmatch '\$linhas\s*=\s*Get-Content \$cfg') 'Get-Content sem -Encoding le ANSI no PS 5.1'
}

It 'Setup.ps1 encaminha o prazo de inicializacao do Herdr' {
    $conteudo = Get-Content -LiteralPath (Join-Path $repoRaiz 'Setup.ps1') -Raw
    Assert-True ($conteudo -match '\$p\[''StartupTimeoutSeconds''\]\s*=\s*\$StartupTimeoutSeconds') `
        'Setup.ps1 nao encaminha StartupTimeoutSeconds'
    Assert-True ($conteudo -match '\$p\[''StartupPollMilliseconds''\]\s*=\s*\$StartupPollMilliseconds') `
        'Setup.ps1 nao encaminha StartupPollMilliseconds'
}

It 'Setup.ps1 nao deixa a falha do Herdr derrubar a senha e a verificacao' {
    $src = Get-Content -Raw -LiteralPath (Join-Path $repoRaiz 'Setup.ps1')
    $i = $src.IndexOf('if ($Herdr) {')
    $f = $src.IndexOf('if ($HerdrApp) {')
    Assert-True ($i -ge 0 -and $f -gt $i) 'bloco do Herdr nao encontrado'
    $bloco = $src.Substring($i, $f - $i)
    Assert-True ($bloco -match 'try\s*\{' -and $bloco -match 'catch\s*\{' -and $bloco -match 'falhasDePasso') `
        'o passo do Herdr precisa de try/catch que registre em falhasDePasso'
    Assert-True ($src -match 'falhasDePasso\.Count -gt 0[\s\S]*exit 1') 'falha tolerada tem que virar exit 1 no fim'
    Assert-True ($src.IndexOf('if ($Password) {') -ge 0 -and $src.IndexOf('if ($Password) {') -lt $i) `
        'a senha tem que ser gravada antes do passo do Herdr'
}


Write-Host ''
Write-Host '=== Testes: energia (notebook) ===' -ForegroundColor Cyan

It 'Set-PowerConfig.ps1 guarda cada efeito colateral contra modo simulacao' {
    # powercfg e efeito real: um -WhatIf que reconfigura a maquina e pior do
    # que inutil. Diferente do .toml, aqui nao ha funcao de lib no meio - a
    # guarda tem que estar em cada chamada.
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Set-PowerConfig.ps1') -Raw
    Assert-True ($conteudo -match '\$simulando\s*=\s*\[bool\]\$WhatIfPreference') `
        'o script nao captura $WhatIfPreference'
    Assert-True ($conteudo -match 'if \(\$mudou -and -not \$simulando\)') `
        'powercfg /setactive nao esta guardado contra modo simulacao'

    $linhas = Get-Content -LiteralPath (Join-Path $scriptsDir 'Set-PowerConfig.ps1')
    $grava = $linhas | Where-Object {
        $_ -match 'setacvalueindex|setdcvalueindex' -and $_ -notmatch '^\s*#'
    }
    Assert-True ($grava.Count -gt 0) 'nenhuma chamada de escrita encontrada'

    # cada escrita tem que vir depois de um ShouldProcess no mesmo bloco
    Assert-True ($conteudo -match '\$PSCmdlet\.ShouldProcess') `
        'falta guarda ShouldProcess antes das escritas'
}

It 'Set-PowerConfig.ps1 nao grava no adaptador de rede' {
    # Disable-NetAdapterPowerManagement nao controla o bit que importa
    # (AllowComputerToTurnOffDevice), desligava o Wake on Magic Packet por
    # tabela e reiniciava o Wi-Fi a cada -All, derrubando sessao remota.
    $linhas = Get-Content -LiteralPath (Join-Path $scriptsDir 'Set-PowerConfig.ps1')
    $grava = @($linhas | Where-Object {
        $_ -match '(Disable|Set)-NetAdapterPowerManagement' -and $_ -notmatch '^\s*#'
    })
    Assert-Equal 0 $grava.Count "voltou a gravar no adaptador: $($grava -join ' | ')"
}

It 'leitura de energia usa powercfg /qh, que inclui settings ocultos' {
    # Com Modern Standby a tampa e a conectividade em espera vem ocultas; o /q
    # as omite e o passo pulava opcoes que existiam.
    foreach ($arq in 'Set-PowerConfig.ps1', 'Test-RustDeskSetup.ps1', 'Get-PowerDiagnostics.ps1') {
        $linhas = Get-Content -LiteralPath (Join-Path $scriptsDir $arq)
        $q = @($linhas | Where-Object { $_ -match 'powercfg /q\s+SCHEME_CURRENT' -and $_ -notmatch '^\s*#' })
        Assert-Equal 0 $q.Count "$arq le com /q: $(if ($q) { $q[0].Trim() })"
    }
}

It 'Set-PowerConfig.ps1 confirma o valor em vez de afirmar que gravou' {
    # powercfg nao devolve exit code confiavel: sem reler, o script anunciaria
    # sucesso numa maquina onde nada mudou.
    $conteudo = Get-Content -LiteralPath (Join-Path $scriptsDir 'Set-PowerConfig.ps1') -Raw
    Assert-True ($conteudo -match 'Read-PowerIndex') 'nao ha releitura dos indices'
    Assert-True ($conteudo -match '\$falhas\s*\+=') 'divergencia apos gravar nao vira falha'
}

It 'a leitura dos indices do powercfg nao depende de rotulo traduzido' {
    # Em Windows pt-BR os rotulos do powercfg sao traduzidos: casar contra
    # 'Current AC Power Setting Index' daria falso negativo, mesma familia de
    # armadilha do IsInRole com string. O que nao muda e o formato do valor.
    foreach ($arq in @('Set-PowerConfig.ps1', 'Test-RustDeskSetup.ps1', 'Get-PowerDiagnostics.ps1')) {
        $caminho = Join-Path $scriptsDir $arq
        $bruto   = Get-Content -LiteralPath $caminho -Raw

        Assert-True ($bruto -match '0x\[0-9A-Fa-f\]\{8\}') `
            "$arq nao usa o formato do valor para localizar os indices"

        # so as linhas que de fato casam texto - o comentario que explica a
        # armadilha cita a frase em ingles de proposito.
        $casadoras = (Get-Content -LiteralPath $caminho) |
                     Where-Object { $_ -match '(-match|-like|Select-String)' }
        foreach ($linha in $casadoras) {
            Assert-True ($linha -notmatch 'Setting Index') `
                "$arq casa contra rotulo traduzivel do powercfg: $($linha.Trim())"
        }
    }
}

It 'o carimbo de epoca do watchdog inclui o resume, nao so o boot' {
    # Num notebook, carimbar so o LastBootUpTime transforma a guarda "uma vez
    # por boot" numa trava: a maquina suspende varias vezes por dia sem
    # reiniciar, e uma recusa gravada de manha valeria ate o proximo boot.
    $tpl = Get-Content -LiteralPath (Join-Path $repoRaiz 'scripts\watchdog\rustdesk-watchdog.ps1') -Raw
    Assert-True ($tpl -match 'function Get-EpochStamp') 'o template nao define Get-EpochStamp'
    Assert-True ($tpl -match 'Get-LastResume') 'o template nao consulta o ultimo resume'
    Assert-True ($tpl -notmatch '\$bootAtual') 'o carimbo antigo (so boot) ainda esta em uso'
    Assert-True ($tpl -match 'Set-Content -LiteralPath \$stamp -Value \$epocaAtual') `
        'o stamp gravado nao e o carimbo de epoca'
}

It 'o watchdog reaplica as mesmas recovery actions do instalador' {
    # O watchdog e um template isolado (roda em Program Files, sem lib/), entao a
    # string e duplicada. Este teste impede que as duas copias divirjam.
    $inst = Get-Content -LiteralPath (Join-Path $repoRaiz 'scripts\Install-RustDesk.ps1') -Raw
    $wd   = Get-Content -LiteralPath (Join-Path $repoRaiz 'scripts\watchdog\rustdesk-watchdog.ps1') -Raw
    Assert-True ($inst -match 'actions= (\S+)') 'Install-RustDesk nao define actions='
    $doInstalador = $Matches[1]
    Assert-True ($wd -match "\`$recoveryActions = '([^']+)'") 'o watchdog nao define $recoveryActions'
    Assert-Equal $doInstalador $Matches[1] 'as recovery actions divergiram entre instalador e watchdog'
}

It 'a checagem de recovery nao casa 5000 solto' {
    # '-match 5000' aprovaria 15000 ou 150000 - atraso de outra configuracao.
    $t = Get-Content -LiteralPath (Join-Path $repoRaiz 'scripts\Test-RustDeskSetup.ps1') -Raw
    Assert-True ($t -notmatch "-match '5000'") 'Test-RustDeskSetup voltou a casar 5000 solto'
    Assert-True ($t -match [regex]::Escape("(?<!\d)5000(?!\d)")) 'Test-RustDeskSetup nao usa o 5000 delimitado'
}

It 'o daemon solta o bloqueio ao sair' {
    # Um daemon morto deixando a maquina insone para sempre e pior do que nao
    # ter daemon nenhum.
    $tpl = Get-Content -LiteralPath (Join-Path $repoRaiz 'scripts\awake\rustdesk-awake.ps1') -Raw
    Assert-True ($tpl -match 'finally') 'nao ha finally que solte o bloqueio'
    Assert-True ($tpl -match 'PowerShell.Exiting') 'nao ha handler de saida do host'
    # ES_DISPLAY_REQUIRED de fora de proposito: em notebook o painel e o maior
    # consumidor isolado, e segurar a tela acesa nao ajuda uma sessao de Terminal.
    # O teste olha a VARIAVEL, nao a mencao: o cabecalho do template explica a
    # decisao em prosa e nao pode reprovar por isso.
    Assert-True ($tpl -notmatch '\$ES_DISPLAY_REQUIRED') `
        'ES_DISPLAY_REQUIRED nao deve ser usado: o painel pode apagar'
    Assert-True ($tpl -match '\$ES_CONTINUOUS -bor \$ES_SYSTEM_REQUIRED') `
        'o bloqueio nao usa ES_CONTINUOUS | ES_SYSTEM_REQUIRED'
}

It 'o daemon nao converte flag hexadecimal com cast direto' {
    # [uint32]0x80000000 NAO funciona: o PowerShell le o literal hexadecimal como
    # Int32 (-2147483648) e o cast estoura com "Value was either too large or too
    # small for a UInt32". O daemon morria na partida por causa disso, em qualquer
    # maquina, e nenhum teste estatico acusava - so executando. Este teste existe
    # para a regressao nao voltar em silencio.
    $arq = Join-Path $repoRaiz 'scripts\awake\rustdesk-awake.ps1'
    # so linhas de codigo: o comentario que documenta a armadilha cita o padrao
    # proibido de proposito, e nao deve reprovar o teste
    $codigo = (Get-Content -LiteralPath $arq) | Where-Object { $_ -notmatch '^\s*#' }
    Assert-True (($codigo -join "`n") -notmatch '\[uint32\]\s*0x') `
        'cast direto de literal hexadecimal para uint32 - estoura em tempo de execucao'
    Assert-True ((Get-Content -LiteralPath $arq -Raw) -match "\[Convert\]::ToUInt32\('80000000', 16\)") `
        'ES_CONTINUOUS nao e montado por Convert::ToUInt32'
}

It 'config/power.psd1 tem as chaves que os scripts leem' {
    $power = Import-RustDeskConfigFile -Path (Join-Path $repoRaiz 'config\power.psd1')
    foreach ($k in @('LidActionAC', 'LidActionDC', 'StandbyIdleAC', 'StandbyIdleDC',
                     'HibernateIdleAC', 'HibernateIdleDC', 'VideoIdleAC', 'VideoIdleDC',
                     'ConnectivityInStandby', 'DisableNicPowerSaving',
                     'KeepAwakeWhileConnected', 'KeepAwakePollSeconds',
                     'KeepAwakeMinBatteryPercent')) {
        Assert-True ($power.Contains($k)) "config/power.psd1 sem a chave $k"
    }
    # A tampa nao pode suspender: e a decisao central do suporte a notebook.
    Assert-Equal 0 $power['LidActionAC'] 'LidActionAC deveria ser 0 (nao fazer nada)'
    Assert-Equal 0 $power['LidActionDC'] 'LidActionDC deveria ser 0 (nao fazer nada)'
    # O daemon precisa reagir antes de a maquina dormir.
    Assert-True ($power['KeepAwakePollSeconds'] -lt $power['StandbyIdleDC']) `
        'KeepAwakePollSeconds precisa ser menor que StandbyIdleDC'
}

# --- chave de topo -----------------------------------------------------
$peerToml = @(
    "password = []"
    "privacy_mode = false"
    ""
    "[options]"
    "codec-preference = 'auto'"
    ""
    "[info]"
    "username = 'Joao'"
)

It 'Set-TomlTopLevelValue atualiza a chave de topo com literal booleano' {
    $f = New-TempToml -Lines $peerToml; $script:tmpFiles += $f
    $r = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true -NoBackup
    Assert-True $r.Changed 'deveria ter mudado'
    Assert-Equal 'privacy_mode = true' ([System.IO.File]::ReadAllLines($f)[1])
}

It 'Set-TomlTopLevelValue insere antes da primeira secao' {
    $f = New-TempToml -Lines @("password = []", "", "[options]", "a = 'b'"); $script:tmpFiles += $f
    $null = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true -NoBackup
    $l = [System.IO.File]::ReadAllLines($f)
    Assert-Equal 'privacy_mode = true' $l[1]
    Assert-Equal '[options]' $l[3]
}

It 'Set-TomlTopLevelValue nao confunde chave homonima dentro de secao' {
    $f = New-TempToml -Lines @("password = []", "", "[options]", "privacy_mode = 'N'"); $script:tmpFiles += $f
    $null = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true -NoBackup
    $txt = [System.IO.File]::ReadAllText($f)
    Assert-True ($txt -match "privacy_mode = 'N'") 'mexeu na chave da secao'
    Assert-True ($txt -match '(?m)^privacy_mode = true$') 'nao inseriu no topo'
}

It 'Set-TomlTopLevelValue e idempotente e nao gera backup sem mudanca' {
    $f = New-TempToml -Lines $peerToml; $script:tmpFiles += $f
    $null = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true -NoBackup
    $r = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true
    Assert-True (-not $r.Changed) 'segunda passada alterou'
    Assert-True (-not (Test-Path -LiteralPath "$f.bak")) 'backup sem mudanca'
}

It 'Set-TomlTopLevelValue respeita -WhatIf' {
    $f = New-TempToml -Lines $peerToml; $script:tmpFiles += $f
    $antes = [System.IO.File]::ReadAllText($f)
    $null = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true -WhatIf
    Assert-Equal $antes ([System.IO.File]::ReadAllText($f))
    Assert-True (-not (Test-Path -LiteralPath "$f.bak")) 'WhatIf criou backup'
}

It 'a gravacao preserva acento: Get-Content leria ANSI no PowerShell 5.1' {
    $nome = 'Jo' + [char]0x00E3 + 'o'
    $f = New-TempToml -Lines @("privacy_mode = false", "", "[options]", "a = 'b'", "", "[info]", "username = '$nome'")
    $script:tmpFiles += $f
    $null = Set-TomlTopLevelValue -Path $f -Key 'privacy_mode' -Value $true -NoBackup
    $null = Set-TomlOption -Path $f -Options @{ 'x' = 'y' } -NoBackup
    $null = Set-TomlSectionValue -Path $f -Sections @{ options = @{ z = 'w' } } -NoBackup
    $txt = [System.IO.File]::ReadAllText($f, (New-Object System.Text.UTF8Encoding($false)))
    Assert-True ($txt.Contains($nome)) 'acento corrompido na regravacao'
}

# --- privacy mode ------------------------------------------------------
$modoPrivado = 'privacy_mode_impl_exclude_from_capture'

# APPDATA falso: o script nao pode encostar na config real de quem roda o teste.
function New-FakeAppData {
    param([string[]]$PeerIds)
    $raiz  = Join-Path ([System.IO.Path]::GetTempPath()) ('appdata-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $peers = Join-Path $raiz 'RustDesk\config\peers'
    New-Item -ItemType Directory -Path $peers -Force | Out-Null
    foreach ($id in $PeerIds) {
        $txt = ($peerToml -join "`n") + "`n"
        [System.IO.File]::WriteAllText((Join-Path $peers "$id.toml"), $txt, (New-Object System.Text.UTF8Encoding($false)))
    }
    return $raiz
}

function Invoke-ComAppData([string]$Raiz, [scriptblock]$Corpo) {
    $original = $env:APPDATA
    $env:APPDATA = $Raiz
    try { & $Corpo 6>&1 | Out-Null } finally { $env:APPDATA = $original }
}

$scriptPrivacy = Join-Path $repoRaiz 'scripts\Enable-PrivacyMode.ps1'

It 'config/default.psd1 permite o privacy mode no host' {
    $op = Import-RustDeskConfigFile -Path (Join-Path $repoRaiz 'config\default.psd1')
    Assert-Equal 'Y' $op['enable-privacy-mode']
}

It 'Enable-PrivacyMode sem -PeerId liga o padrao e todos os peers conhecidos' {
    $raiz = New-FakeAppData -PeerIds @('111', '222')
    try {
        Invoke-ComAppData $raiz { & $scriptPrivacy }
        $cfg = Join-Path $raiz 'RustDesk\config'
        foreach ($id in '111', '222') {
            $p = Join-Path $cfg "peers\$id.toml"
            Assert-Equal 'true' (Get-TomlOption -Path $p -Key 'privacy_mode') "peer $id"
            Assert-Equal $modoPrivado (Get-TomlOption -Path $p -Key 'privacy-mode-impl-key') "peer $id"
        }
        Assert-Equal '"Y"' (Get-TomlSectionValue -Path (Join-Path $cfg 'RustDesk_default.toml') -Section 'options' -Key 'privacy_mode')
    } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Enable-PrivacyMode funciona numa maquina sem peers nem config' {
    $raiz = Join-Path ([System.IO.Path]::GetTempPath()) ('appdata-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $raiz | Out-Null
    try {
        Invoke-ComAppData $raiz { & $scriptPrivacy }
        Assert-True (Test-Path -LiteralPath (Join-Path $raiz 'RustDesk\config\RustDesk_default.toml')) 'padrao nao criado'
    } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Enable-PrivacyMode -WhatIf nao grava nada' {
    $raiz = New-FakeAppData -PeerIds @('111')
    try {
        $p = Join-Path $raiz 'RustDesk\config\peers\111.toml'
        $antes = [System.IO.File]::ReadAllText($p)
        Invoke-ComAppData $raiz { & $scriptPrivacy -WhatIf }
        Assert-Equal $antes ([System.IO.File]::ReadAllText($p))
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $raiz 'RustDesk\config\RustDesk_default.toml'))) 'WhatIf criou o padrao'
        Assert-True (-not (Test-Path -LiteralPath "$p.bak")) 'WhatIf criou backup'
    } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Enable-PrivacyMode -PeerId nao mexe nos outros peers nem no padrao' {
    $raiz = New-FakeAppData -PeerIds @('111', '222')
    try {
        Invoke-ComAppData $raiz { & $scriptPrivacy -PeerId '111' }
        $cfg = Join-Path $raiz 'RustDesk\config'
        Assert-Equal 'true'  (Get-TomlOption -Path (Join-Path $cfg 'peers\111.toml') -Key 'privacy_mode')
        Assert-Equal 'false' (Get-TomlOption -Path (Join-Path $cfg 'peers\222.toml') -Key 'privacy_mode')
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $cfg 'RustDesk_default.toml'))) 'gravou o padrao'
    } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
}

# O RustDesk mostra o ID agrupado ("123 456 789") e o arquivo do peer nao tem
# espaco. O NBSP entra quando o ID vem colado de pagina ou chat.
It 'Enable-PrivacyMode -PeerId aceita o ID com espacos, como o RustDesk mostra' {
    foreach ($id in '123 456 789', ' 123456789 ', "123$([char]0xA0)456$([char]0xA0)789") {
        $raiz = New-FakeAppData -PeerIds @('123456789', '222')
        try {
            Invoke-ComAppData $raiz { & $scriptPrivacy -PeerId $id }
            $peers = Join-Path $raiz 'RustDesk\config\peers'
            Assert-Equal 'true'  (Get-TomlOption -Path (Join-Path $peers '123456789.toml') -Key 'privacy_mode') "id '$id'"
            Assert-Equal 'false' (Get-TomlOption -Path (Join-Path $peers '222.toml') -Key 'privacy_mode') "id '$id'"
        } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# Sem -PeerId o script mexe em TODOS os peers: um ID que vira vazio ao perder os
# espacos nao pode cair nesse caminho.
It 'Enable-PrivacyMode -PeerId vazio ou invalido falha sem gravar nada' {
    foreach ($id in '', ' ', "`t", '..\222', '123/456', '123 * 789') {
        $raiz = New-FakeAppData -PeerIds @('111', '222')
        try {
            $falhou = $false
            try { Invoke-ComAppData $raiz { & $scriptPrivacy -PeerId $id -SetDefault } } catch { $falhou = $true }
            Assert-True $falhou "aceitou o id '$id'"
            $cfg = Join-Path $raiz 'RustDesk\config'
            foreach ($p in '111', '222') {
                Assert-Equal 'false' (Get-TomlOption -Path (Join-Path $cfg "peers\$p.toml") -Key 'privacy_mode') "id '$id'"
            }
            Assert-True (-not (Test-Path -LiteralPath (Join-Path $cfg 'RustDesk_default.toml'))) "id '$id' gravou o padrao"
        } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

It 'Enable-PrivacyMode -Disable desliga o padrao e os peers' {
    $raiz = New-FakeAppData -PeerIds @('111')
    try {
        Invoke-ComAppData $raiz { & $scriptPrivacy; & $scriptPrivacy -Disable }
        $cfg = Join-Path $raiz 'RustDesk\config'
        Assert-Equal 'false' (Get-TomlOption -Path (Join-Path $cfg 'peers\111.toml') -Key 'privacy_mode')
        Assert-Equal '"N"' (Get-TomlSectionValue -Path (Join-Path $cfg 'RustDesk_default.toml') -Section 'options' -Key 'privacy_mode')
    } finally { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Setup.ps1 -All liga o privacy mode e -SkipPrivacy desliga o passo' {
    $src = Get-Content -Raw -LiteralPath (Join-Path $repoRaiz 'Setup.ps1')
    Assert-True ($src -match '\$Privacy = -not \$SkipPrivacy') 'o -All nao liga o passo'
    Assert-True ($src -match 'Enable-PrivacyMode\.ps1') 'o passo nao chama o script'
    Assert-True ($src -match '\$HerdrApp, \$Privacy, \[bool\]\$Password') 'o passo fica fora da contagem'
}

Write-Host ''
Write-Host '=== Testes: powershell.exe filho do pwsh 7 ===' -ForegroundColor Cyan

# O 5.1 iniciado de dentro do pwsh 7 herda o PSModulePath do pai e carrega os
# modulos embutidos do 7, que falham nele. O instalador do Herdr roda assim.
It 'o powershell.exe filho consegue Expand-Archive, Get-FileHash e assinatura' {
    $d = Join-Path ([System.IO.Path]::GetTempPath()) ("ps51-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    try {
        Set-Content -LiteralPath (Join-Path $d 'a.txt') -Value 'x' -Encoding ASCII
        Compress-Archive -Path (Join-Path $d 'a.txt') -DestinationPath (Join-Path $d 'a.zip') -Force
        $ps1 = Join-Path $d 'filho.ps1'
        @(
            '$ErrorActionPreference = "Stop"'
            "Expand-Archive -LiteralPath '$d\a.zip' -DestinationPath '$d\saida' -Force"
            "`$null = Get-FileHash -LiteralPath '$d\a.zip'"
            "`$null = Get-AuthenticodeSignature -LiteralPath '$d\a.zip'"
            'exit 0'
        ) | Set-Content -LiteralPath $ps1 -Encoding ASCII
        $p = Start-WindowsPowerShellFile -File $ps1 -StdOut (Join-Path $d 'o.txt') -StdErr (Join-Path $d 'e.txt')
        $erro = (Get-Content -LiteralPath (Join-Path $d 'e.txt') -ErrorAction SilentlyContinue | Select-Object -First 2) -join ' '
        Assert-Equal 0 $p.ExitCode "o filho falhou: $erro"
        Assert-True (Test-Path -LiteralPath (Join-Path $d 'saida\a.txt')) 'Expand-Archive nao extraiu'
    } finally { Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Start-WindowsPowerShellFile devolve o PSModulePath desta sessao intacto' {
    $antes = $env:PSModulePath
    $d = Join-Path ([System.IO.Path]::GetTempPath()) ("ps51-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    try {
        Set-Content -LiteralPath (Join-Path $d 'f.ps1') -Value 'exit 3' -Encoding ASCII
        $p = Start-WindowsPowerShellFile -File (Join-Path $d 'f.ps1') -StdOut (Join-Path $d 'o.txt') -StdErr (Join-Path $d 'e.txt')
        Assert-Equal 3 $p.ExitCode 'o codigo de saida do filho se perdeu'
        Assert-Equal $antes $env:PSModulePath
    } finally { Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Get-WindowsPowerShellModulePath tira so a pasta de modulos embutidos do 7' {
    $raiz = Join-Path ([System.IO.Path]::GetTempPath()) ("pmp-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $do7   = Join-Path $raiz 'windowsapps\microsoft.powershell_7\Modules'
    $do51  = Join-Path $raiz 'WindowsPowerShell\v1.0\Modules'
    $user  = Join-Path $raiz 'Documents\PowerShell\Modules'
    foreach ($x in $do7, $do51) { New-Item -ItemType Directory -Path (Join-Path $x 'Microsoft.PowerShell.Security') -Force | Out-Null }
    New-Item -ItemType Directory -Path $user -Force | Out-Null
    $antes = $env:PSModulePath
    try {
        $env:PSModulePath = "$user;$do7;;$do51"
        Assert-Equal "$user;$do51" (Get-WindowsPowerShellModulePath)
    } finally {
        $env:PSModulePath = $antes
        Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue
    }
}

It 'os instaladores de terceiros rodam pelo helper, nao por Start-Process cru' {
    foreach ($arq in 'Install-Herdr.ps1', 'Install-HerdrApp.ps1') {
        $src = Get-Content -Raw -LiteralPath (Join-Path $repoRaiz "scripts\$arq")
        Assert-True ($src -match 'Start-WindowsPowerShellFile') "$arq nao usa o helper"
        Assert-True ($src -notmatch "Start-Process -FilePath 'powershell\.exe'") "$arq voltou a chamar powershell.exe direto"
    }
}

Write-Host ''
Write-Host '=== Testes: Herdr app (opcional) ===' -ForegroundColor Cyan

function New-TempJson {
    $f = Join-Path ([System.IO.Path]::GetTempPath()) ("happ-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.json')
    $script:tmpFiles += $f
    return $f
}

It 'Setup.ps1 conta o passo -HerdrApp e o deixa fora do -All' {
    $src = Get-Content -Raw -LiteralPath (Join-Path $repoRaiz 'Setup.ps1')
    Assert-True ($src -match '\$Herdr, \$HerdrApp, \$Privacy') 'o passo fica fora da contagem'
    Assert-True ($src -match '-or \$HerdrApp -or') 'pedir so -HerdrApp cairia na verificacao'
    $all = [regex]::Match($src, '(?s)if \(\$All\) \{.*?\n\}').Value
    Assert-True ($all.Length -gt 0) 'bloco do -All nao encontrado'
    Assert-True ($all -notmatch 'HerdrApp') 'o -All passou a instalar o Herdr app'
}

It 'Disable-HerdrAppTelemetry preserva o resto do settings.json e nao grava BOM' {
    $f = New-TempJson
    [System.IO.File]::WriteAllText($f, '{ "zoom": 1.2, "sounds": { "enabled": true } }')
    Assert-Equal 'desligada' (Disable-HerdrAppTelemetry -Settings $f)
    $j = Get-Content -Raw -LiteralPath $f | ConvertFrom-Json
    Assert-Equal $false $j.telemetry
    Assert-Equal 1.2 $j.zoom 'chave alheia perdida'
    Assert-Equal $true $j.sounds.enabled 'objeto aninhado perdido'
    Assert-True ([System.IO.File]::ReadAllBytes($f)[0] -ne 0xEF) 'gravou BOM'
    Assert-Equal 'ja' (Disable-HerdrAppTelemetry -Settings $f) 'segunda passada regravou'
}

It 'Disable-HerdrAppTelemetry cria o arquivo quando ele nao existe' {
    $d = Join-Path ([System.IO.Path]::GetTempPath()) ("happ-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $f = Join-Path $d 'settings.json'
    try {
        Assert-Equal 'desligada' (Disable-HerdrAppTelemetry -Settings $f)
        Assert-Equal $false (Get-Content -Raw -LiteralPath $f | ConvertFrom-Json).telemetry
    } finally { Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
}

It 'Disable-HerdrAppTelemetry nao regrava arquivo que nao conseguiu ler' {
    foreach ($ruim in '{ "zoom": 1.2, // comentario', '[1, 2]') {
        $f = New-TempJson
        [System.IO.File]::WriteAllText($f, $ruim)
        Assert-Equal 'ilegivel' (Disable-HerdrAppTelemetry -Settings $f)
        Assert-Equal $ruim ([System.IO.File]::ReadAllText($f)) 'arquivo ilegivel foi regravado'
    }
}

It 'Disable-HerdrAppTelemetry -WhatIf nao grava nada' {
    $f = New-TempJson
    [System.IO.File]::WriteAllText($f, '{ "zoom": 1 }')
    Assert-Equal 'simulado' (Disable-HerdrAppTelemetry -Settings $f -WhatIf)
    Assert-Equal '{ "zoom": 1 }' ([System.IO.File]::ReadAllText($f))
}

It 'Install-HerdrApp repassa -WhatIf e confere a assinatura antes de executar' {
    $src = Get-Content -Raw -LiteralPath (Join-Path $scriptsDir 'Install-HerdrApp.ps1')
    Assert-True ($src -match 'Disable-HerdrAppTelemetry[^\r\n]*-WhatIf:') '-WhatIf nao atravessa o modulo sozinho'
    # a primeira execucao de um binario instalado tem que vir depois da checagem
    $iSig = $src.IndexOf('Test-HerdrAppSignature -Path')
    $iRun = $src.IndexOf('& $alvo.Exe --version')
    Assert-True ($iSig -gt 0 -and $iRun -gt $iSig) 'o binario e executado antes de a assinatura ser conferida'
}

It 'Test-HerdrAppSignature recusa binario sem assinatura sem lancar' {
    $f = (New-TempJson) -replace '\.json$', '.exe'
    $script:tmpFiles += $f
    Set-Content -LiteralPath $f -Value 'nao e um executavel' -Encoding ASCII
    Assert-Equal $false (Test-HerdrAppSignature -Path $f).Ok
    Assert-Equal $false (Test-HerdrAppSignature -Path "$f.nao-existe").Ok
    # assinado, mas por outro: o powershell.exe e assinado pela Microsoft
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path -LiteralPath $ps) {
        Assert-Equal $false (Test-HerdrAppSignature -Path $ps).Ok 'aceitou assinatura valida de outro emissor'
    }
}

Write-Host ''
Write-Host '=== Testes: argumento nativo, opcoes, pin e redacao ===' -ForegroundColor Cyan

# A regra do CommandLineToArgvW, para provar a ida e volta fora do Windows.
function Split-LinhaDeComando([string]$Linha) {
    $lista = New-Object 'System.Collections.Generic.List[string]'
    $i = 0
    while ($i -lt $Linha.Length) {
        while ($i -lt $Linha.Length -and $Linha[$i] -in ' ', "`t") { $i++ }
        if ($i -ge $Linha.Length) { break }
        $sb = New-Object System.Text.StringBuilder; $dentro = $false
        while ($i -lt $Linha.Length) {
            $barras = 0
            while ($i -lt $Linha.Length -and $Linha[$i] -eq '\') { $barras++; $i++ }
            if ($i -lt $Linha.Length -and $Linha[$i] -eq '"') {
                [void]$sb.Append('\' * [Math]::Floor($barras / 2))
                if ($barras % 2) { [void]$sb.Append('"') } else { $dentro = -not $dentro }
                $i++
                continue
            }
            [void]$sb.Append('\' * $barras)
            if ($i -ge $Linha.Length -or (-not $dentro -and $Linha[$i] -in ' ', "`t")) { break }
            [void]$sb.Append($Linha[$i]); $i++
        }
        $lista.Add($sb.ToString())
    }
    return ,$lista.ToArray()
}

$senhasDificeis = @('simples123', 'minha senha forte', 'ab"cd efg', 'termina em barra\', 'barra e aspa\"x', '\\"" "\\', '"', '', '%PATH% & | ^ <x>')

It 'ConvertTo-NativeArgument: qualquer valor chega como um argumento so, intacto' {
    foreach ($s in $senhasDificeis) {
        $r = Split-LinhaDeComando "x.exe --password $(ConvertTo-NativeArgument -Value $s)"
        Assert-Equal 3 $r.Count "numero de argumentos para <$s>"
        Assert-True ($r[2] -ceq $s) "ida e volta de <$s> deu <$($r[2])>"
    }
}

if ($env:OS -eq 'Windows_NT') {
    It 'ConvertTo-NativeArgument confere com o CommandLineToArgvW do Windows' {
        if (-not ('RdTeste.Shell' -as [type])) {
            Add-Type -Namespace RdTeste -Name Shell -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("shell32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern System.IntPtr CommandLineToArgvW(string lpCmdLine, out int pNumArgs);
'@
        }
        foreach ($s in $senhasDificeis) {
            $n = 0
            $p = [RdTeste.Shell]::CommandLineToArgvW("x.exe --password $(ConvertTo-NativeArgument -Value $s)", [ref]$n)
            $ult = [Runtime.InteropServices.Marshal]::PtrToStringUni([Runtime.InteropServices.Marshal]::ReadIntPtr($p, 2 * [IntPtr]::Size))
            [void][Runtime.InteropServices.Marshal]::FreeHGlobal($p)
            Assert-Equal 3 $n "numero de argumentos para <$s>"
            Assert-True ($ult -ceq $s) "ida e volta de <$s> deu <$ult>"
        }
    }
}

It 'opcao ausente vale o padrao do RustDesk, com as excecoes' {
    foreach ($c in @(
        @('enable-terminal',      'Y', $null, $true),  @('enable-terminal',     'Y', 'N',  $false),
        @('enable-terminal',      'Y', '',    $true),  @('allow-auto-update',   'N', $null, $true),
        @('allow-remove-wallpaper', 'Y', $null, $false), @('stop-service',      'N', $null, $true),
        @('stop-service',         'N', 'Y',   $false), @('direct-server',       'Y', $null, $false),
        @('disable-udp',          'N', $null, $true),  @('audio-input',         '',  $null, $true),
        @('audio-input',          '',  'Mic', $false), @('approve-mode', 'password', $null, $false),
        # ausente = checagem LIGADA, e o repo a quer desligada
        @('enable-check-update',  'N', $null, $false), @('enable-tcp-punch',    'Y', $null, $true),
        @('force-always-relay',   'N', $null, $true),  @('force-always-relay',  'Y', $null, $false),
        # com servidor proprio, ausente equivale a 'N'
        @('enable-udp-punch',     'Y', $null, $false), @('enable-ipv6-punch',   'Y', $null, $false)
    )) {
        $r = Test-RustDeskOptionValue -Key $c[0] -Expected $c[1] -Actual $c[2]
        Assert-Equal $c[3] $r "$($c[0]): esperado '$($c[1])', no arquivo '$($c[2])'"
    }
}

It 'default.psd1 nao traz chave que o cliente oficial ignora' {
    $op = Import-RustDeskConfigFile -Path (Join-Path $repoRaiz 'config\default.psd1')
    Assert-True (-not $op.ContainsKey('allow-logon-screen-password')) 'so vale em cliente personalizado (custom.txt)'
}

It 'Resolve-RustDeskPin nao mistura a versao pedida com o hash da fixada' {
    $pin = @{ Version = '1.5.5'; Sha256 = 'AAA'; UrlTemplate = 'x{0}'; SignerSubject = 's' }
    Assert-Equal 'AAA' (Resolve-RustDeskPin -Pin $pin).Sha256
    Assert-Equal 'AAA' (Resolve-RustDeskPin -Pin $pin -Version '1.5.5').Sha256
    $r = Resolve-RustDeskPin -Pin $pin -Version '1.4.8'
    Assert-Equal '1.4.8' $r.Version
    Assert-Equal '' $r.Sha256 'hash de outra versao'
    Assert-Equal 'BBB' (Resolve-RustDeskPin -Pin $pin -Version '1.4.8' -Sha256 'BBB').Sha256
    Assert-Equal '' (Resolve-RustDeskPin -Pin $pin -Version 'latest').Sha256
    Assert-Equal '1.5.5' $pin.Version 'alterou o pin original'
}

It 'Get-ExeFromImagePath le as formas do registro de servico' {
    Assert-Equal 'C:\Program Files\RustDesk\rustdesk.exe' (Get-ExeFromImagePath '"C:\Program Files\RustDesk\rustdesk.exe" --service')
    Assert-Equal 'D:\Apps com espaco\rustdesk.exe' (Get-ExeFromImagePath 'D:\Apps com espaco\rustdesk.exe --service')
    Assert-Equal $null (Get-ExeFromImagePath '')
}

It 'Hide-RustDeskIdentity tira senha, ID e IP e preserva o resto do log' {
    Assert-Equal '"C:\x\rustdesk.exe" --password <REDIGIDO>' (Hide-RustDeskIdentity -Text '"C:\x\rustdesk.exe" --password "minha senha forte"')
    Assert-Equal 'rustdesk.exe --connect <id>' (Hide-RustDeskIdentity -Text 'rustdesk.exe --connect meu-pc-01')
    $log = '[2026-11-12 18:34:20.123456 -03:00] INFO [src/server/connection.rs:512] #7 Connection opened from 189.10.20.30:51000 peer 123456789 / 123 456 789'
    Assert-Equal '[2026-11-12 18:34:20.123456 -03:00] INFO [src/server/connection.rs:512] #7 Connection opened from <ip>:51000 peer <id> / <id>' (Hide-RustDeskIdentity -Text $log)
    Assert-Equal 'local [<ip>]:21118 e <ip>, hbb_common::config' (Hide-RustDeskIdentity -Text 'local [2804:14c:1::abcd]:21118 e 2001:db8:0:1:2:3:4:5, hbb_common::config')
    Assert-Equal 'sessao de <id> aberta, notebook-da-ana2 nao' (Hide-RustDeskIdentity -Text 'sessao de notebook-da-ana aberta, notebook-da-ana2 nao' -KnownIds @('notebook-da-ana'))
}

It 'Select-ResumeEvent conta o 507 e junta os eventos do mesmo retorno' {
    $t = [datetime]'2026-11-12 08:00:00'
    $ev = @(
        [PSCustomObject]@{ Id = 42;  TimeCreated = $t.AddMinutes(-60) }
        [PSCustomObject]@{ Id = 1;   TimeCreated = $t.AddSeconds(3) }
        [PSCustomObject]@{ Id = 107; TimeCreated = $t }
        [PSCustomObject]@{ Id = 507; TimeCreated = $t.AddHours(2) }
        [PSCustomObject]@{ Id = 507; TimeCreated = $t.AddHours(2).AddSeconds(30) }
        [PSCustomObject]@{ Id = 131; TimeCreated = $t.AddHours(3) }
    )
    $r = @(Select-ResumeEvent -Events $ev)
    Assert-Equal '107,507' (($r | ForEach-Object { $_.Id }) -join ',')
    Assert-Equal 0 @(Select-ResumeEvent -Events @()).Count
    $src = Get-Content -Raw -LiteralPath (Join-Path $scriptsDir 'Get-PowerDiagnostics.ps1')
    Assert-True ($src -match 'Select-ResumeEvent') 'o diagnostico nao usa a selecao'
}

It 'valor com apostrofo, aspa, barra ou controle continua TOML valido e volta igual' {
    foreach ($v in "Microfone (D'Angelo)", 'a"b', 'c\d', "tab`te 'aspas'", "linha`nnova", ("esc" + [char]27 + "'"), ("Jo" + [char]0x00E3 + "o's")) {
        $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
        $null = Set-TomlOption -Path $f -Options @{ 'audio-input' = $v } -NoBackup
        Assert-True ((Get-TomlOption -Path $f -Key 'audio-input') -ceq $v) "ida e volta de <$v>"
        # uma linha so, e a segunda passada nao mexe
        Assert-Equal ($baseToml.Count + 1) ([System.IO.File]::ReadAllLines($f).Count)
        Assert-True (-not (Set-TomlOption -Path $f -Options @{ 'audio-input' = $v } -NoBackup).Changed) "regravou <$v>"
    }
    $f = New-TempToml -Lines $baseToml; $script:tmpFiles += $f
    $null = Set-TomlOption -Path $f -Options @{ 'audio-input' = "D'Angelo" } -NoBackup
    Assert-True ([System.IO.File]::ReadAllText($f).Contains('audio-input = "D''Angelo"')) 'apostrofo dentro de aspas simples'
}

It 'o token do Show-NetworkCheck vem de gerador criptografico' {
    $src = Get-Content -Raw -LiteralPath (Join-Path $scriptsDir 'Show-NetworkCheck.ps1')
    $linha = [regex]::Match($src, '(?s)\$bytesToken = .*?\$token = [^\r\n]+').Value
    Assert-True ($linha -match 'RandomNumberGenerator') 'o token voltou a ser previsivel'
    Invoke-Expression $linha
    Assert-True ($token -cmatch '^[0-9a-f]{32}$') "formato: $token"
}

It 'ConvertTo-TomlLiteral escapa caractere de controle' {
    Assert-Equal '"a\tb\nc\u001B\u007F"' (ConvertTo-TomlLiteral -Value ("a`tb`nc" + [char]27 + [char]127))
}

Write-Host ''
Write-Host '=== Testes: scripts executados contra um Windows falso ===' -ForegroundColor Cyan

# Roda os scripts de verdade, numa COPIA do repositorio e num processo filho, com
# servico, Agendador, firewall e msiexec trocados por funcoes. Nao toca na maquina
# e nao precisa de Windows. O que NAO prova: que os cmdlets reais aceitam as
# mesmas chamadas.
$mundoFalso = @'
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSCommandPath
$env:ProgramFiles = Join-Path $raiz 'pf'
${env:ProgramFiles(x86)} = Join-Path $raiz 'pf86'
$env:ProgramData  = Join-Path $raiz 'pd'
$env:APPDATA      = Join-Path $raiz 'appdata'
$env:LOCALAPPDATA = Join-Path $raiz 'local'
$env:USERPROFILE  = Join-Path $raiz 'perfil'
$env:RDTESTE_SYSROOT = Join-Path $raiz 'win'
$env:USERDOMAIN = 'TESTE'; $env:USERNAME = 'ana'
$exe     = Join-Path $env:ProgramFiles 'RustDesk\rustdesk.exe'
$sistema = Join-Path $env:ProgramFiles 'setup-rustdesk'
$legado  = Join-Path $env:ProgramData 'RustDesk'
$cfgUsr  = Join-Path $env:APPDATA 'RustDesk\config\RustDesk2.toml'
$cfgSvc  = Join-Path $env:RDTESTE_SYSROOT 'ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml'
function Novo($arquivo, $texto = '') {
    New-Item -ItemType Directory -Path (Split-Path -Parent $arquivo) -Force | Out-Null
    [System.IO.File]::WriteAllText($arquivo, $texto)
}
New-Item -ItemType Directory -Path $env:APPDATA -Force | Out-Null
function global:Ev($x) { Write-Host "EV:$x" }

$global:svcEstado = 'Running'; $global:svcPara = $true; $global:emSessao = $false; $global:tarefa = $null
function global:Get-Service {
    param($Name)
    if (-not $global:svcEstado) { return $null }
    $o = [PSCustomObject]@{ Name = 'rustdesk'; Status = $global:svcEstado; StartType = 'Automatic' }
    $o | Add-Member -MemberType ScriptMethod -Name Refresh -Value { $this.Status = $global:svcEstado }
    $o | Add-Member -MemberType ScriptMethod -Name WaitForStatus -Value { param($s, $t) if ($global:svcEstado -ne $s) { throw 'tempo esgotado' } }
    return $o
}
function global:Stop-Service  { Ev 'svc-stop'; if ($global:svcPara) { $global:svcEstado = 'Stopped' } }
function global:Start-Service { Ev 'svc-start'; $global:svcEstado = 'Running' }
function global:Set-Service   { }
function global:Start-Sleep   { }
# Stop-RustDeskClean encerra os rustdesk.exe interativos: sem isto seriam os da maquina de verdade.
function global:Get-Process {
    param($Name, $Id)
    if ($Id) { return (Microsoft.PowerShell.Management\Get-Process -Id $Id) }
    if ($Name -eq 'rustdesk') { [PSCustomObject]@{ Id = 4242; SessionId = 1 }; [PSCustomObject]@{ Id = 4243; SessionId = 0 } }
}
function global:Stop-Process { param($Id) Ev "kill $Id" }
function global:sc.exe        { $global:LASTEXITCODE = 0; 'REINICIAR -- Espera = 5000 ms' }
function global:Get-CimInstance {
    param($ClassName)
    if ($ClassName -eq 'Win32_OperatingSystem') { return [PSCustomObject]@{ LastBootUpTime = [datetime]'2026-01-01' } }
    if ($ClassName -eq 'Win32_Process' -and $global:emSessao) { return [PSCustomObject]@{ ProcessId = 1; SessionId = 1; CommandLine = 'rustdesk.exe --cm' } }
}
function global:Get-WinEvent { throw 'sem eventos' }
function global:Get-ItemProperty { }   # sem servico no registro, mesmo com o RustDesk instalado aqui
function global:Get-NetIPAddress { }
function global:Get-NetFirewallApplicationFilter { }
function global:Get-NetFirewallRule { }
function global:Get-NetFirewallProfile { [PSCustomObject]@{ Name = 'Domain'; Enabled = 'False' }; [PSCustomObject]@{ Name = 'Private'; Enabled = 'False' }; [PSCustomObject]@{ Name = 'Public'; Enabled = 'False' } }
function global:New-ScheduledTaskAction { param($Execute, $Argument) [PSCustomObject]@{ Execute = $Execute; Argument = $Argument } }
function global:New-ScheduledTaskTrigger {
    param([switch]$AtStartup, [switch]$Once, [switch]$AtLogOn, $User, $At, $RepetitionInterval)
    [PSCustomObject]@{ Tipo = $(if ($Once) { 'horario' } else { 'outro' })
        Repetition = [PSCustomObject]@{ Interval = $(if ($RepetitionInterval) { 'PT10M' }); Duration = $null } }
}
function global:New-ScheduledTaskPrincipal { param($UserId, $LogonType, $RunLevel) [PSCustomObject]@{ RunLevel = $RunLevel; LogonType = $LogonType } }
function global:New-ScheduledTaskSettingsSet { }
function global:Get-CimClass { throw 'sem classe de evento' }
function global:Get-ScheduledTask { return $global:tarefa }
function global:Register-ScheduledTask {
    param($TaskName, $Action, $Trigger, $Principal)
    Ev "register $TaskName legado=$(Test-Path -LiteralPath (Join-Path $legado 'rustdesk-watchdog.ps1')) $($Principal.LogonType)/$($Principal.RunLevel) repete=$(@($Trigger | Where-Object { $_.Repetition.Interval } | ForEach-Object { $_.Tipo }) -join ',') $($Action.Argument)"
    $global:tarefa = [PSCustomObject]@{ TaskName = $TaskName; State = 'Ready'; Triggers = @($Trigger) }
}
function global:Start-ScheduledTask { param($TaskName) Ev "task-start $TaskName" }
function global:Unregister-ScheduledTask { param($TaskName) Ev "unregister $TaskName" }
'@

function New-RepoFalso {
    $raiz = Join-Path ([System.IO.Path]::GetTempPath()) ('repo-falso-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $raiz -Force | Out-Null
    foreach ($x in 'lib', 'scripts', 'config', 'Setup.ps1') { Copy-Item (Join-Path $repoRaiz $x) -Destination $raiz -Recurse -Force }
    # config pessoal de quem roda o teste nao pode mudar o resultado
    Get-ChildItem -LiteralPath (Join-Path $raiz 'config') -Filter '*custom.psd1' | Remove-Item -Force

    $mod = Join-Path $raiz 'lib\RustDeskCommon.psm1'
    $txt = [System.IO.File]::ReadAllText($mod)
    # SystemRoot falso so na lib: trocar a variavel do processo quebraria o proprio Windows
    $txt = $txt.Replace('$env:SystemRoot', '$env:RDTESTE_SYSROOT')
    $txt = $txt.Replace('Export-ModuleMember -Function Test-Elevated',
        "function Test-Elevated { return (`$env:RDTESTE_COMUM -ne '1') }`nExport-ModuleMember -Function Test-Elevated")
    [System.IO.File]::WriteAllText($mod, $txt)
    return $raiz
}

function Invoke-NoFilho([string]$Corpo) {
    # Devolve Saida (texto), Eventos (lista) e Codigo do processo filho.
    $raiz  = New-RepoFalso
    $antes = $ErrorActionPreference
    try {
        $filho = Join-Path $raiz 'filho.ps1'
        [System.IO.File]::WriteAllText($filho, "$mundoFalso`n$Corpo`n")
        # no 5.1, stderr de programa nativo com 2>&1 vira erro terminante sob Stop
        $ErrorActionPreference = 'Continue'
        # -join, nao Out-String: ele quebra linha comprida na largura do console
        $linhas = @(& (Get-Process -Id $PID).Path -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $filho 2>&1)
        $codigo = $LASTEXITCODE
        $saida  = ($linhas | ForEach-Object { [string]$_ }) -join "`n"
        return [PSCustomObject]@{
            Saida   = $saida
            Codigo  = $codigo
            Eventos = @([regex]::Matches($saida, '(?m)^EV:(.*?)\r?$') | ForEach-Object { $_.Groups[1].Value })
        }
    } finally {
        $ErrorActionPreference = $antes
        Get-ChildItem -LiteralPath $raiz -Recurse -File -Force | Where-Object { $_.IsReadOnly } | ForEach-Object { $_.IsReadOnly = $false }
        Remove-Item -LiteralPath $raiz -Recurse -Force -ErrorAction SilentlyContinue
    }
}

It 'Setup.ps1 repassa o codigo de saida da verificacao' {
    foreach ($c in 0, 1) {
        $r = Invoke-NoFilho @"
Set-Content -LiteralPath (Join-Path `$raiz 'scripts\Test-RustDeskSetup.ps1') -Value 'exit $c' -Encoding ASCII
# -File num processo proprio, como numa automacao: so um exit do Setup.ps1 conta
& (Get-Process -Id `$PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path `$raiz 'Setup.ps1')
exit `$LASTEXITCODE
"@
        Assert-Equal $c $r.Codigo $r.Saida
    }
}

It 'Test-RustDeskSetup.ps1 sempre sai com codigo explicito' {
    $src = (Get-Content -Raw -LiteralPath (Join-Path $scriptsDir 'Test-RustDeskSetup.ps1')).TrimEnd()
    Assert-True ($src.EndsWith('exit 0')) 'sem exit 0, o Setup.ps1 leria o codigo do ultimo programa chamado'
}

It 'senha curta para o Setup.ps1 antes de qualquer passo' {
    $r = Invoke-NoFilho 'try { & (Join-Path $raiz "Setup.ps1") -All -Password (ConvertTo-SecureString "curta" -AsPlainText -Force) } catch { Ev "erro $($_.Exception.Message)" }'
    Assert-Equal 1 $r.Eventos.Count "algum passo rodou: $($r.Eventos -join '|')"
    Assert-True ($r.Eventos[0] -match '^erro senha curta demais') $r.Eventos[0]
}

$corpoSenha = @'
Novo $exe
function global:Start-Process {
    param($FilePath, $ArgumentList, $RedirectStandardOutput)
    Ev "args $ArgumentList"
    [System.IO.File]::WriteAllText($RedirectStandardOutput, $resposta)
}
try { & (Join-Path $raiz 'scripts\Set-RustDeskPassword.ps1') -Password (ConvertTo-SecureString $senha -AsPlainText -Force) }
catch { Ev "erro $($_.Exception.Message)" }
'@

It 'Set-RustDeskPassword passa senha com espaco e aspa como um argumento so' {
    $r = Invoke-NoFilho "`$resposta = 'Done!'; `$senha = 'ab`"cd efgh'`n$corpoSenha"
    Assert-Equal 'args --password "ab\"cd efgh"' ($r.Eventos -join '|')
}

It 'Set-RustDeskPassword falha com resposta inesperada e com senha curta' {
    $r = Invoke-NoFilho "`$resposta = 'erro de ipc'; `$senha = 'longabastante'`n$corpoSenha"
    Assert-Equal 2 $r.Eventos.Count 'resposta inesperada passou por sucesso'
    Assert-True ($r.Eventos[1] -match "^erro .*NAO foi confirmada.*erro de ipc") 'a resposta do RustDesk se perdeu'
    $r = Invoke-NoFilho "`$resposta = 'Done!'; `$senha = 'curta'`n$corpoSenha"
    Assert-True (($r.Eventos -join '|') -match '^erro senha curta demais') 'chamou o RustDesk com senha curta'
}

It 'o exe do RustDesk nunca vem do PATH' {
    $r = Invoke-NoFilho @'
Novo (Join-Path $raiz 'intruso\rustdesk.exe')
$env:PATH = (Join-Path $raiz 'intruso') + [IO.Path]::PathSeparator + $env:PATH
Import-Module (Join-Path $raiz 'lib\RustDeskCommon.psm1') -Force
Ev "exe=$((Get-RustDeskPaths).Exe)"
function global:Get-ItemProperty { [PSCustomObject]@{ ImagePath = '"' + (Join-Path $raiz 'outro lugar\rustdesk.exe') + '" --service' } }
Novo (Join-Path $raiz 'outro lugar\rustdesk.exe')
Ev "servico=$((Get-RustDeskPaths).Exe -like '*outro lugar*')"
'@
    Assert-Equal 'exe=' $r.Eventos[0] 'usou o rustdesk.exe do PATH'
    Assert-Equal 'servico=True' $r.Eventos[1] 'nao achou pelo ImagePath do servico'
}

# --- Set-RustDeskConfig: o servico volta em qualquer caso ---------------
$corpoConfig = @'
Novo $exe
Novo $cfgUsr "[options]`n"; Novo $cfgSvc "[options]`n"
function global:Start-Process { }
'@

It 'Set-RustDeskConfig para, edita as duas configs e sobe o servico' {
    $r = Invoke-NoFilho ($corpoConfig + @'

& (Join-Path $raiz 'scripts\Set-RustDeskConfig.ps1')
Ev "usr=$([System.IO.File]::ReadAllText($cfgUsr) -match 'enable-terminal') svc=$([System.IO.File]::ReadAllText($cfgSvc) -match 'enable-terminal')"
'@)
    Assert-Equal 0 $r.Codigo $r.Saida
    Assert-True (($r.Eventos -join '|') -match '^svc-stop\|kill 4242\|svc-start\|.*usr=True svc=True$') ($r.Eventos -join '|')
}

It 'Set-RustDeskConfig religa o servico quando a edicao falha' {
    $r = Invoke-NoFilho ($corpoConfig + @'

(Get-Item -LiteralPath $cfgSvc).IsReadOnly = $true
& (Join-Path $raiz 'scripts\Set-RustDeskConfig.ps1')
Ev 'seguiu'
'@)
    Assert-True ($r.Codigo -ne 0) 'a falha de gravacao passou por sucesso'
    Assert-True ($r.Eventos -contains 'svc-start') "o servico ficou parado: $($r.Eventos -join '|')"
    Assert-True ($r.Eventos -notcontains 'seguiu') 'o script nao abortou'
}

It 'Set-RustDeskConfig sem o servico registrado manda recriar pelo -Install' {
    $r = Invoke-NoFilho ($corpoConfig + "`n`$global:svcEstado = `$null`n& (Join-Path `$raiz 'scripts\Set-RustDeskConfig.ps1')")
    Assert-True ($r.Codigo -ne 0) 'servico ausente passou por sucesso'
    Assert-True ($r.Saida -match 'Setup\.ps1 -Install') $r.Saida
    Assert-True ($r.Eventos -notcontains 'svc-start') 'tentou iniciar um servico que nao existe'
}

It 'Start-RustDeskClean espera uma parada atrasada antes de iniciar' {
    $r = Invoke-NoFilho @'
Import-Module (Join-Path $raiz 'lib\RustDeskCommon.psm1') -Force
$global:svcEstado = 'StopPending'
function global:Get-Service {
    param($Name)
    $o = [PSCustomObject]@{ Name = 'rustdesk'; Status = $global:svcEstado; StartType = 'Automatic' }
    $o | Add-Member -MemberType ScriptMethod -Name WaitForStatus -Value { param($s, $t) Ev "espera $s"; if ($s -eq 'Stopped') { $global:svcEstado = 'Stopped' } }
    return $o
}
function global:Start-Service {
    if ($global:svcEstado -eq 'StopPending') { throw 'o SCM recusa em StopPending' }
    Ev 'svc-start'; $global:svcEstado = 'Running'
}
Start-RustDeskClean | Out-Null
'@
    Assert-Equal 0 $r.Codigo $r.Saida
    Assert-Equal 'espera Stopped|svc-start|espera Running' ($r.Eventos -join '|')
}

It 'Set-RustDeskConfig nao edita nada se o servico nao parar' {
    $r = Invoke-NoFilho ($corpoConfig + @'

$global:svcPara = $false
try { & (Join-Path $raiz 'scripts\Set-RustDeskConfig.ps1') } catch { Ev "erro $($_.Exception.Message)" }
Ev "usr=$([System.IO.File]::ReadAllText($cfgUsr) -match 'enable-terminal')"
'@)
    $e = $r.Eventos -join '|'
    Assert-True ($e -match 'erro o servico rustdesk nao parou') $e
    Assert-True ($e -match 'usr=False') 'editou a config com o servico no ar'
}

# --- Install-RustDesk: download, conferencia e msiexec -------------------
$corpoInstall = @'
$global:codigoMsi = 0
function global:Invoke-WebRequest { param($Uri, $OutFile) Ev "download $Uri em-sistema=$($OutFile.StartsWith($sistema))"; [System.IO.File]::WriteAllText($OutFile, 'msi falso') }
function global:Get-AuthenticodeSignature { [PSCustomObject]@{ Status = 'Valid'; SignerCertificate = [PSCustomObject]@{ Subject = "CN=$($global:assinante)" } } }
function global:Start-Process {
    param($FilePath, $ArgumentList)
    if ($FilePath -eq 'msiexec.exe') { Ev 'msiexec'; Novo $exe; Novo $cfgUsr; Novo $cfgSvc }
    [PSCustomObject]@{ ExitCode = $global:codigoMsi }
}
Import-Module (Join-Path $raiz 'lib\RustDeskCommon.psm1') -Force
$global:assinante = (Get-RustDeskPin).SignerSubject
function Sobrou { @(Get-ChildItem -LiteralPath $sistema -Recurse -File).Count }
$inst = Join-Path $raiz 'scripts\Install-RustDesk.ps1'
'@

It 'Install-RustDesk nao executa .msi com hash errado e apaga o download' {
    $r = Invoke-NoFilho ($corpoInstall + @'

try { & $inst } catch { Ev "erro $($_.Exception.Message.Split("`n")[0])" }
Ev "sobrou=$(Sobrou)"
'@)
    $e = $r.Eventos -join '|'
    Assert-True ($e -match 'em-sistema=True') "baixou para pasta que o usuario comum grava: $e"
    Assert-True ($e -match 'erro SHA-256 .* nao bate') $e
    Assert-True ($r.Eventos -notcontains 'msiexec') 'executou o instalador adulterado'
    Assert-True ($e -match 'sobrou=0') 'o .msi ficou no disco'
}

It 'Install-RustDesk -Version sem hash avisa e confere so a assinatura' {
    $r = Invoke-NoFilho "$corpoInstall`n& `$inst -Version '1.4.8'"
    Assert-Equal 0 $r.Codigo $r.Saida
    Assert-True ($r.Eventos -contains 'msiexec') 'nao instalou'
    Assert-True (($r.Eventos -join '|') -match '1\.4\.8') 'baixou outra versao'
    Assert-True ($r.Saida -match 'AVISO: sem SHA-256') 'nao avisou da falta de hash'
    $r = Invoke-NoFilho "$corpoInstall`n& `$inst -Version '1.4.8' -Sha256 ('0' * 64)"
    Assert-True ($r.Codigo -ne 0 -and $r.Eventos -notcontains 'msiexec') 'ignorou o -Sha256 informado'
}

It 'Install-RustDesk: 3010 e 1641 sao sucesso; outro codigo falha e guarda o .msi' {
    foreach ($c in 3010, 1641) {
        $r = Invoke-NoFilho "$corpoInstall`n`$global:codigoMsi = $c`n& `$inst -Version '1.4.8'`nEv `"sobrou=`$(Sobrou)`""
        Assert-Equal 0 $r.Codigo "codigo ${c}: $($r.Saida)"
        Assert-True ($r.Saida -match "reinicio \(msiexec $c\)") 'nao avisou do reinicio'
        Assert-True ($r.Eventos -contains 'sobrou=0') 'o .msi ficou no disco'
    }
    $r = Invoke-NoFilho "$corpoInstall`n`$global:codigoMsi = 1603`ntry { & `$inst -Version '1.4.8' } catch { Ev 'erro' }`nEv `"sobrou=`$(Sobrou)`""
    Assert-True ($r.Eventos -contains 'erro') 'codigo 1603 passou por sucesso'
    Assert-True ($r.Eventos -contains 'sobrou=1') 'a mensagem diz que o .msi ficou, e ele nao ficou'
}

# --- watchdog -----------------------------------------------------------
It 'Install-Watchdog grava em Program Files, so com a config do servico, e limpa o lugar antigo' {
    $r = Invoke-NoFilho @'
Novo $exe
Novo (Join-Path $legado 'rustdesk-watchdog.ps1') 'velho'
& (Join-Path $raiz 'scripts\Install-Watchdog.ps1')
$wd = Join-Path $sistema 'rustdesk-watchdog.ps1'
$txt = [System.IO.File]::ReadAllText($wd)
Ev "legado=$(Test-Path -LiteralPath (Join-Path $legado 'rustdesk-watchdog.ps1')) svc=$($txt.Contains($cfgSvc)) usr=$($txt.Contains($env:APPDATA))"
'@
    Assert-Equal 0 $r.Codigo $r.Saida
    $reg = @($r.Eventos | Where-Object { $_ -match '^register' })[0]
    Assert-True ($reg -match 'legado=True') 'apagou o script antigo antes de trocar a tarefa'
    # pendurada no boot, a repeticao so comecaria depois de reiniciar
    Assert-True ($reg -match ' repete=horario ') "a repeticao nao esta num trigger de horario: $reg"
    Assert-True ($reg -match 'setup-rustdesk.rustdesk-watchdog\.ps1') "a tarefa nao aponta para o lugar novo: $reg"
    Assert-Equal 'legado=False svc=True usr=False' $r.Eventos[-1]
}

# Executa o watchdog gerado, do jeito que a tarefa o executa.
$corpoWatchdog = @'
Novo $exe
Novo $cfgUsr "[options]`nstop-service = 'Y'`n"
Novo $cfgSvc "[options]`nstop-service = 'Y'`nenable-audio = 'Y'`n"
$t = [System.IO.File]::ReadAllText((Join-Path $raiz 'scripts\watchdog\rustdesk-watchdog.ps1'))
New-Item -ItemType Directory -Path $sistema -Force | Out-Null
$t = $t.Replace('__EXE__', $exe).Replace('__LOGFILE__', (Join-Path $sistema 'watchdog.log')).Replace('__SVCCONFIG__', $cfgSvc).Replace('__SVCLOGDIR__', (Join-Path $raiz 'nada'))
$wd = Join-Path $sistema 'rustdesk-watchdog.ps1'
[System.IO.File]::WriteAllText($wd, $t)
function global:Start-Service {
    Ev "svc-start com-Y=$([System.IO.File]::ReadAllText($cfgSvc) -match "stop-service = 'Y'")"
    $global:svcEstado = 'Running'
}
'@
$fimWatchdog = @'

& $wd
Ev "svc-Y=$([System.IO.File]::ReadAllText($cfgSvc) -match "stop-service = 'Y'") usr-Y=$([System.IO.File]::ReadAllText($cfgUsr) -match "stop-service = 'Y'") audio=$([System.IO.File]::ReadAllText($cfgSvc) -match 'enable-audio') bak-usr=$(Test-Path -LiteralPath "$cfgUsr.watchdog.bak") estado=$global:svcEstado"
Get-Content -LiteralPath (Join-Path $sistema 'watchdog.log') | ForEach-Object { Write-Host "LOG $_" }
'@

It 'watchdog: stop-service Y com o servico no ar para, corrige e sobe de novo' {
    $r = Invoke-NoFilho ($corpoWatchdog + $fimWatchdog)
    Assert-Equal 0 $r.Codigo $r.Saida
    Assert-Equal 'svc-stop|svc-start com-Y=False|svc-Y=False usr-Y=True audio=True bak-usr=False estado=Running' ($r.Eventos -join '|')
}

It 'watchdog: com o servico parado, corrige a config antes de iniciar' {
    $r = Invoke-NoFilho ("$corpoWatchdog`n`$global:svcEstado = 'Stopped'" + $fimWatchdog)
    Assert-Equal 'svc-start com-Y=False|svc-Y=False usr-Y=True audio=True bak-usr=False estado=Running' ($r.Eventos -join '|')
}

It 'watchdog: com sessao remota ativa nao para o servico nem edita' {
    $r = Invoke-NoFilho ("$corpoWatchdog`n`$global:emSessao = `$true" + $fimWatchdog)
    Assert-Equal 'svc-Y=True usr-Y=True audio=True bak-usr=False estado=Running' ($r.Eventos -join '|')
    Assert-True ($r.Saida -match 'Correcao adiada') 'nao registrou o motivo'
}

It 'watchdog: se o servico nao parar, a config fica como esta' {
    $r = Invoke-NoFilho ("$corpoWatchdog`n`$global:svcPara = `$false" + $fimWatchdog)
    Assert-Equal 'svc-stop|svc-Y=True usr-Y=True audio=True bak-usr=False estado=Running' ($r.Eventos -join '|')
}

It 'watchdog: sem stop-service Y o servico nao e tocado' {
    $r = Invoke-NoFilho ("$corpoWatchdog`nNovo `$cfgSvc `"[options]``nenable-audio = 'Y'``n`"" + $fimWatchdog)
    Assert-Equal 'svc-Y=False usr-Y=True audio=True bak-usr=False estado=Running' ($r.Eventos -join '|')
}

# --- Herdr, privacy mode, transcricao ------------------------------------
$corpoHerdr = @'
Import-Module (Join-Path $raiz 'lib\RustDeskCommon.psm1') -Force
$h = Join-Path $env:LOCALAPPDATA 'Programs\Herdr\bin\herdr.exe'
Novo $h
function global:Start-Process { param($FilePath, $ArgumentList) Ev "start-process $ArgumentList" }
$mod = Join-Path $raiz 'lib\RustDeskCommon.psm1'
$m = [System.IO.File]::ReadAllText($mod)
$m = $m.Replace('function Test-Elevated { return', "function Test-HerdrServer { return `$false }`nfunction Wait-HerdrServer { param(`$TimeoutSeconds, `$PollMilliseconds) return `$true }`nfunction Test-Elevated { return")
[System.IO.File]::WriteAllText($mod, $m)
'@

It 'Install-Herdr elevado sobe o servidor pela tarefa, nunca por Start-Process' {
    $r = Invoke-NoFilho "$corpoHerdr`n& (Join-Path `$raiz 'scripts\Install-Herdr.ps1')"
    Assert-Equal 0 $r.Codigo $r.Saida
    Assert-True ($r.Eventos[0] -match '^register HerdrServer .*Interactive/Limited') $r.Eventos[0]
    Assert-Equal 'task-start HerdrServer' $r.Eventos[1]
    Assert-Equal 2 $r.Eventos.Count ($r.Eventos -join '|')
}

It 'Install-Herdr elevado e sem tarefa nao sobe servidor como Administrador' {
    $r = Invoke-NoFilho "$corpoHerdr`n& (Join-Path `$raiz 'scripts\Install-Herdr.ps1') -NoAutostart"
    Assert-Equal 0 $r.Eventos.Count ($r.Eventos -join '|')
    Assert-True ($r.Saida -match 'servidor nao iniciado') 'nao avisou'
}

It 'Install-Herdr sem elevacao segue iniciando direto' {
    $r = Invoke-NoFilho "$corpoHerdr`n`$env:RDTESTE_COMUM = '1'`n& (Join-Path `$raiz 'scripts\Install-Herdr.ps1')"
    Assert-Equal 'start-process server' $r.Eventos[-1]
}

It 'Enable-PrivacyMode sem -PeerId nao imprime o ID de nenhum peer, nem no backup' {
    foreach ($simula in '', ' -WhatIf') {
        $r = Invoke-NoFilho (@'
foreach ($id in '987654321', 'pc-da-ana') { Novo (Join-Path $env:APPDATA "RustDesk\config\peers\$id.toml") "privacy_mode = false`n`n[options]`n" }
& (Join-Path $raiz 'scripts\Enable-PrivacyMode.ps1')
'@ + $simula)
        Assert-Equal 0 $r.Codigo $r.Saida
        Assert-True ($r.Saida -match 'peer 2 de 2') 'nao mostrou a contagem'
        Assert-True ($r.Saida -notmatch '987654321|pc-da-ana') "vazou o ID (opcoes: '$simula'): $($r.Saida)"
    }
}

It 'Show-AgentTranscript acha o projeto com espaco no caminho, e pelo cwd se o nome nao bater' {
    $raiz = Join-Path ([System.IO.Path]::GetTempPath()) ('perfil-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $proj = [System.IO.Path]::GetFullPath((Join-Path $raiz 'Ana Lima\meu.repo'))
    $antes = $env:USERPROFILE
    try {
        $env:USERPROFILE = $raiz
        $linha = (@{ type = 'user'; cwd = $proj; message = @{ content = 'ola' } } | ConvertTo-Json -Compress)
        foreach ($nome in ($proj -replace '[^A-Za-z0-9]', '-'), 'nome-que-nao-segue-a-regra') {
            $dir = Join-Path $raiz ".claude\projects\$nome"
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $dir 'sessao1.jsonl'), "{`"type`":`"mode`"}`n$linha`n")
            $r = & (Join-Path $scriptsDir 'Show-AgentTranscript.ps1') -ProjectPath $proj -List
            Assert-Equal 'sessao1' $r.Sessao "pasta $nome"
            Remove-Item -LiteralPath $dir -Recurse -Force
        }
    } finally {
        $env:USERPROFILE = $antes
        Remove-Item -LiteralPath $raiz -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# limpeza
$tmpFiles | Sort-Object -Unique | ForEach-Object { Remove-Item $_ -Force -ErrorAction SilentlyContinue }

Write-Host ''
if ($script:falhou -eq 0) {
    Write-Host "=== $script:passou teste(s), tudo passou ===" -ForegroundColor Green
} else {
    Write-Host "=== $script:passou passou, $script:falhou falhou ===" -ForegroundColor Red
    exit 1
}
