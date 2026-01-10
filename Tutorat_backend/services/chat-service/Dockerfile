FROM python:3.11-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY wsgi_server.py ./
COPY app ./app

CMD ["python", "wsgi_server.py"]

