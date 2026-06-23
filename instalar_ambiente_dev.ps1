#Requires -RunAsAdministrator
# ==============================================================
#   INSTALADOR DE AMBIENTE DE DESENVOLVIMENTO - SENAI
#   Programas: VSCode, PyCharm, Notepad++, Python, MySQL,
#              .NET SDK, Java JDK/JRE, PuTTY, VirtualBox,
#              Bruno, Git, Power BI + Extensoes VS Code
# ==============================================================

$ErrorActionPreference = "Continue"
$ProgressPreference    = "SilentlyContinue"
$resultado = [ordered]@{}

function Atualizar-Path {
    $env:PATH = [System.Environment]::GetEnvironmentVariable("PATH","Machine") + ";" +
                [System.Environment]::GetEnvironmentVariable("PATH","User")
}

function Instalar-Winget {
    param([string]$Nome, [string]$Id, [string]$Args = "")

    Write-Host "`n  Instalando $Nome..." -ForegroundColor Cyan

    $saida = winget install "$Id" --silent --accept-package-agreements --accept-source-agreements $Args 2>&1
    $saidaStr = $saida -join " "

    if ($LASTEXITCODE -eq 0 -or $saidaStr -match "already installed|No available upgrade") {
        Write-Host "  [OK] $Nome instalado com sucesso." -ForegroundColor Green
        $script:resultado[$Nome] = "OK"
    } else {
        Write-Host "  [ERRO] Falha ao instalar $Nome." -ForegroundColor Red
        $script:resultado[$Nome] = "ERRO"
    }
}

# --------------------------------------------------------------
Clear-Host
Write-Host "==============================================================" -ForegroundColor Yellow
Write-Host "     INSTALADOR DE AMBIENTE DE DESENVOLVIMENTO - SENAI        " -ForegroundColor Yellow
Write-Host "==============================================================" -ForegroundColor Yellow
Write-Host " Este script instala todos os programas necessarios.           " -ForegroundColor White
Write-Host " Isso pode levar de 10 a 30 minutos. Nao feche esta janela.   " -ForegroundColor White
Write-Host "==============================================================" -ForegroundColor Yellow
Start-Sleep -Seconds 2

# ==============================================================
# [1] CHOCOLATEY - necessario para instalacao do MySQL
# ==============================================================
Write-Host "`n[PASSO 1/5] Verificando Chocolatey (gerenciador para MySQL)..." -ForegroundColor Magenta

if (!(Get-Command choco -ErrorAction SilentlyContinue)) {
    Write-Host "  Instalando Chocolatey..." -ForegroundColor Yellow
    Set-ExecutionPolicy Bypass -Scope Process -Force
    [System.Net.ServicePointManager]::SecurityProtocol = `
        [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
    Invoke-Expression ((New-Object System.Net.WebClient).DownloadString(
        'https://community.chocolatey.org/install.ps1'))
    Atualizar-Path
    Write-Host "  [OK] Chocolatey instalado." -ForegroundColor Green
} else {
    Write-Host "  [OK] Chocolatey ja esta instalado." -ForegroundColor Green
}

# ==============================================================
# [2] FERRAMENTAS VIA WINGET
# ==============================================================
Write-Host "`n[PASSO 2/5] Instalando programas via winget..." -ForegroundColor Magenta

Instalar-Winget "Git"                  "Git.Git"
Instalar-Winget "Visual Studio Code"   "Microsoft.VisualStudioCode"
Instalar-Winget "PyCharm Community"    "JetBrains.PyCharm.Community"
Instalar-Winget "Notepad++"            "Notepad++.Notepad++"
Instalar-Winget "Python 3"             "Python.Python.3.13"        "--scope machine"
Instalar-Winget ".NET SDK 8"           "Microsoft.DotNet.SDK.8"
Instalar-Winget "Java JDK 21"          "EclipseAdoptium.Temurin.21.JDK"
Instalar-Winget "Java JRE 21"          "EclipseAdoptium.Temurin.21.JRE"
Instalar-Winget "PuTTY"                "PuTTY.PuTTY"
Instalar-Winget "VirtualBox"           "Oracle.VirtualBox"
Instalar-Winget "Bruno API"            "Bruno.Bruno"
Instalar-Winget "Power BI Desktop"     "Microsoft.PowerBIDesktop"

# ==============================================================
# [3] MYSQL SERVER + WORKBENCH (via Chocolatey)
# ==============================================================
Write-Host "`n[PASSO 3/5] Instalando MySQL Server e MySQL Workbench..." -ForegroundColor Magenta

Write-Host "  Instalando MySQL Server..." -ForegroundColor Cyan
choco install mysql -y 2>&1 | Out-Null

Write-Host "  Instalando MySQL Workbench..." -ForegroundColor Cyan
choco install mysql.workbench -y 2>&1 | Out-Null

# Aguardar servico MySQL iniciar
Write-Host "  Aguardando servico MySQL iniciar..." -ForegroundColor Yellow
Atualizar-Path
$servicoMysql = $null
for ($i = 1; $i -le 15; $i++) {
    Start-Sleep -Seconds 3
    $servicoMysql = Get-Service -Name "MySQL*" -ErrorAction SilentlyContinue |
                    Where-Object { $_.Status -eq "Running" } |
                    Select-Object -First 1
    if ($servicoMysql) { break }
    Write-Host "  Tentativa $i/15 - aguardando MySQL..." -ForegroundColor DarkYellow
}

# Configurar senha root
if ($servicoMysql) {
    Write-Host "  Configurando usuario root e senha..." -ForegroundColor Yellow

    $sqlCmd = "ALTER USER 'root'@'localhost' IDENTIFIED BY 'senai105'; FLUSH PRIVILEGES;"

    # Tentar com senha vazia (padrao do Chocolatey)
    $r1 = echo $sqlCmd | mysql -u root 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] MySQL configurado: usuario=root | senha=senai105" -ForegroundColor Green
        $resultado["MySQL"] = "OK - root/senai105"
    } else {
        # Tentar lendo a senha temporaria do log de erro do MySQL
        $logDir = "C:\ProgramData\MySQL\MySQL Server*\Data"
        $logFile = Get-ChildItem $logDir -Filter "*.err" -ErrorAction SilentlyContinue |
                   Select-Object -First 1
        $senhaTmp = ""
        if ($logFile) {
            $linha = Get-Content $logFile.FullName |
                     Select-String "temporary password" |
                     Select-Object -Last 1
            if ($linha) {
                $senhaTmp = ($linha -split "root@localhost: ")[-1].Trim()
            }
        }

        if ($senhaTmp) {
            Write-Host "  Senha temporaria encontrada. Alterando para senai105..." -ForegroundColor Yellow
            $r2 = echo $sqlCmd | mysql -u root -p"$senhaTmp" --connect-expired-password 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Host "  [OK] MySQL configurado: usuario=root | senha=senai105" -ForegroundColor Green
                $resultado["MySQL"] = "OK - root/senai105"
            } else {
                Write-Host "  [AVISO] Nao foi possivel configurar a senha automaticamente." -ForegroundColor Yellow
                Write-Host "          Execute manualmente: mysql -u root -p" -ForegroundColor Yellow
                Write-Host "          Depois: ALTER USER 'root'@'localhost' IDENTIFIED BY 'senai105';" -ForegroundColor Yellow
                $resultado["MySQL"] = "AVISO - Configurar senha manualmente"
            }
        } else {
            Write-Host "  [AVISO] MySQL instalado. Configure a senha manualmente." -ForegroundColor Yellow
            Write-Host "          Conecte como: mysql -u root" -ForegroundColor Yellow
            Write-Host "          Execute: ALTER USER 'root'@'localhost' IDENTIFIED BY 'senai105'; FLUSH PRIVILEGES;" -ForegroundColor Yellow
            $resultado["MySQL"] = "AVISO - Configurar senha manualmente"
        }
    }
} else {
    Write-Host "  [AVISO] Servico MySQL nao iniciou automaticamente." -ForegroundColor Yellow
    Write-Host "          Verifique em Servicos do Windows (services.msc) apos reiniciar." -ForegroundColor Yellow
    $resultado["MySQL"] = "AVISO - Servico nao iniciado, verificar apos reinicio"
}

# ==============================================================
# [4] EXTENSOES DO VISUAL STUDIO CODE
# ==============================================================
Write-Host "`n[PASSO 4/5] Instalando extensoes do VS Code..." -ForegroundColor Magenta

Atualizar-Path

# Localizar o executavel 'code' caso nao esteja no PATH
$codeCli = "code"
if (!(Get-Command code -ErrorAction SilentlyContinue)) {
    $possiveis = @(
        "$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin\code.cmd",
        "$env:ProgramFiles\Microsoft VS Code\bin\code.cmd",
        "${env:ProgramFiles(x86)}\Microsoft VS Code\bin\code.cmd"
    )
    foreach ($p in $possiveis) {
        if (Test-Path $p) { $codeCli = $p; break }
    }
}

$extensoes = [ordered]@{
    "Live Server" = "ritwickdey.LiveServer"
    "GitLens"     = "eamodio.gitlens"
    "Error Lens"  = "usernamehw.errorlens"
}

foreach ($ext in $extensoes.GetEnumerator()) {
    Write-Host "  Instalando extensao: $($ext.Key)..." -ForegroundColor Cyan
    $r = & $codeCli --install-extension $ext.Value 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] $($ext.Key)" -ForegroundColor Green
        $resultado[$ext.Key] = "OK"
    } else {
        Write-Host "  [ERRO] $($ext.Key) - Verifique se o VS Code foi instalado." -ForegroundColor Red
        $resultado[$ext.Key] = "ERRO"
    }
}

# ==============================================================
# [5] RELATORIO FINAL
# ==============================================================
Write-Host "`n[PASSO 5/5] Gerando relatorio..." -ForegroundColor Magenta
Start-Sleep -Seconds 1

Write-Host "`n==============================================================" -ForegroundColor Yellow
Write-Host "                    RELATORIO DE INSTALACAO                    " -ForegroundColor Yellow
Write-Host "==============================================================" -ForegroundColor Yellow

foreach ($item in $resultado.GetEnumerator()) {
    if ($item.Value -like "OK*") {
        Write-Host "  [OK]     $($item.Key)" -ForegroundColor Green
    } elseif ($item.Value -like "AVISO*") {
        Write-Host "  [AVISO]  $($item.Key) - $($item.Value)" -ForegroundColor Yellow
    } else {
        Write-Host "  [ERRO]   $($item.Key)" -ForegroundColor Red
    }
}

Write-Host "`n==============================================================" -ForegroundColor Yellow
Write-Host " MySQL  : usuario = root  |  senha = senai105                  " -ForegroundColor Cyan
Write-Host " Java   : JDK 21 + JRE 21 (Eclipse Temurin / OpenJDK)         " -ForegroundColor Cyan
Write-Host " Python : instalado para todos os usuarios (scope machine)     " -ForegroundColor Cyan
Write-Host "==============================================================" -ForegroundColor Yellow
Write-Host " IMPORTANTE: Reinicie o computador para aplicar todas as       " -ForegroundColor Red
Write-Host "             configuracoes de PATH e variaveis de ambiente.     " -ForegroundColor Red
Write-Host "==============================================================" -ForegroundColor Yellow

Read-Host "`nPressione ENTER para fechar o instalador"
