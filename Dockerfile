FROM python:3.13-slim

ENV TZ=Asia/Shanghai \
    PYTHONUNBUFFERED=1

WORKDIR /app

# 安装依赖（国内镜像加速；requirements 已补齐隐式依赖）
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt -i https://mirrors.aliyun.com/pypi/simple/

# 拷贝应用代码（.dockerignore 排除了数据文件）
COPY app ./app
COPY run.py ./

EXPOSE 5000 8000

# -u 必须：临时密码输出不能被 stdout 缓冲吞掉
CMD ["python", "-u", "run.py"]
