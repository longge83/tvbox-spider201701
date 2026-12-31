@echo off
chcp 65001 >nul
title TVBox Spider · Cloudflare 一键部署
cd /d "%~dp0"

echo ================================================
echo   TVBox Spider  Cloudflare Workers (D1) 一键部署
echo ================================================
echo.

where node >nul 2>nul
if errorlevel 1 (
  echo [缺少] 请先安装 Node.js 22 LTS：https://nodejs.org/
  echo 安装完成后重新双击本文件即可。
  pause
  exit /b 1
)

where bash >nul 2>nul
if errorlevel 0 goto :run_bash

if exist "%ProgramFiles%\Git\bin\bash.exe" (
  set "BASH=%ProgramFiles%\Git\bin\bash.exe"
  goto :run_gitbash
)
if exist "%ProgramFiles(x86)%\Git\bin\bash.exe" (
  set "BASH=%ProgramFiles(x86)%\Git\bin\bash.exe"
  goto :run_gitbash
)

echo [缺少] 未找到 Git Bash，请先安装 Git：https://git-scm.com/download/win
echo 安装完成后重新双击本文件即可。
pause
exit /b 1

:run_bash
bash deploy-cloudflare.sh
goto :done

:run_gitbash
"%BASH%" deploy-cloudflare.sh

:done
echo.
echo ================================================
echo  执行结束：若上方出现 workers.dev 地址，请复制到浏览器打开
echo  默认管理密码：123456
echo ================================================
pause
