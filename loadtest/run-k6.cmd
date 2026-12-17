@echo off
REM Chay kiem thu tai QLSV bang k6 trong Docker Desktop (khong can cai k6).
REM Cach dung:  loadtest\run-k6.cmd http://<IP-hoac-ten-mien>
REM Chay lan luot 1 VU (thu nhanh), 10, 50, 100 VU, moi muc 3 phut, nghi 60 giay giua cac muc.
setlocal
if "%~1"=="" (
  echo Cach dung: loadtest\run-k6.cmd http://IP-hoac-ten-mien
  exit /b 1
)
set BASE_URL=%~1
cd /d "%~dp0"
if not exist results mkdir results

call :run 1 20s
for %%N in (10 50 100) do (
  echo ^>^> Bat dau muc %%N VU
  call :run %%N 3m
  echo ^>^> Xong muc %%N VU, nghi 60 giay
  timeout /t 60 /nobreak >nul
)
echo ^>^> Xong. Ket qua trong loadtest\results\
exit /b 0

:run
docker run --rm -i -v "%cd%:/scripts" -w /scripts -e BASE_URL=%BASE_URL% -e K6_USER=%K6_USER% -e K6_PASS=%K6_PASS% -e VUS=%1 -e DURATION=%2 grafana/k6:latest run --quiet /scripts/k6-students.js
exit /b 0
