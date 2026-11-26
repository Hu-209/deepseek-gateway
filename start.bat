@echo off
rem ============================================
rem  DeepSeek 中转站启动脚本
rem  代理 API:   http://0.0.0.0:5000
rem  管理面板:   http://127.0.0.1:8000
rem  临时密码:   首次启动会在控制台打印（重启会变，登录后请立即修改）
rem ============================================
cd /d D:\workbuddy\开发\deepseek-gateway
.venv\Scripts\python -u run.py
pause